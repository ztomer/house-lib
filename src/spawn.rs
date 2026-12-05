//! The ONE place a child process is built, and what it may do with the
//! terminal.
//!
//! THE DEFECT THIS CLOSES (`sys_updater` U.1, 2026-10-31; `app_updates` 3.5).
//! A child in the tool's own process group and session, on its controlling
//! terminal, that starts an interactive shell (`zsh -i`) moves that shell into
//! a group of its own and makes it the terminal's foreground; the next read of
//! the terminal by ANY member of the tool's group sends SIGTTIN to the whole
//! group, the tool with it ("suspended (tty input)"); the login shell takes
//! the terminal back, the interactive shell's exit hands it to the stopped
//! group, and the login shell's own read fails with EIO and it exits, closing
//! the window. Each consumer reproduces it under a pty in its own
//! `tty_isolation` test.
//!
//! THE RULE. Every child names, here, what it may do with the terminal:
//!
//! - [`Terminal::Detached`]: a new SESSION with no controlling terminal, and
//!   the null device as stdin until the caller gives it something else. It
//!   cannot read the terminal, be stopped by it, or take its foreground.
//! - [`Terminal::OwnGroup`]: the tool's session (sudo keys its ticket on the
//!   terminal AND the session, `timestamp_type=tty`) in a process group of its
//!   own: a read of the terminal stops THAT group, never the tool's.
//! - [`Terminal::Handover`]: the tool's own group -- the terminal is handed
//!   over on purpose (a `sudo -v` prompt, `tmux attach`, a self-update re-exec).
//!
//! HOW A DETACHED CHILD GETS ITS SESSION. `setsid` must run in the child
//! between fork and exec, which std offers only behind `unsafe` (`pre_exec`)
//! or an unstable API, and this crate forbids `unsafe`. So the binary is its
//! own trampoline: the child is `<exe> __detach <program> <argv0> <args...>`,
//! which calls `setsid` (safe in rustix: the trampoline is a fresh process,
//! never a group leader) and execs the program in place -- same pid, pipes,
//! environment and working directory. A binary's `main` calls [`enter`]
//! first; a caller that never installs a trampoline (a unit test) gets
//! [`Terminal::OwnGroup`]'s isolation for a detached child instead.
//!
//! WHERE THE PROGRAM IS (HL.SPAWNBARE, GOH.SPAWNRULES SP1). A bare name
//! handed to `Command::new` is searched by macOS `posix_spawnp`, which pays a
//! failed spawn for every PATH entry before the one holding it (eslogger, a
//! 12-entry PATH: 12 forks for one `true`). So every arrangement resolves the
//! name first, by stat (which forks nothing), against the PATH and working
//! directory the child will have, uncached, and spawns the absolute path;
//! where that cannot be known for sure (no PATH, a relative entry under an
//! unknown directory, no such program) the name stays bare and the spawn
//! answers exactly as it always did. [`command`] resolves on the process's
//! PATH when it builds; [`Spawn`] when it spawns, on the child's own.
//!
//! WHICH PORT THIS IS. Two ports of the rule existed: `sys_updater`'s
//! `spawn.rs` (10cbd86) and `app_updates`' `core::spawn` (d5caf15). This is
//! `sys_updater`'s, because its three named modes are the SUPERSET: its
//! sudo-ticket and handover steps cannot be expressed in `app_updates`'
//! detached-only port, while `app_updates`' one mode is [`Terminal::Detached`]
//! here. From `app_updates`' port it takes the two things `sys_updater`'s
//! lacked: [`enter`] (the trampoline-or-install decision every `main` makes,
//! testable as [`enter_with`]) and the null stdin for a detached child -- a
//! child that has left the terminal's session but still holds the terminal
//! as fd 0 can read keystrokes meant for the tool, with no SIGTTIN to stop it.

use std::ffi::{OsStr, OsString};
use std::os::unix::process::CommandExt as _;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::OnceLock;

/// The argument that turns the binary into the detaching trampoline.
pub const DETACH_ARG: &str = "__detach";

/// What a child may do with the controlling terminal.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Terminal {
    /// A new session, no controlling terminal, stdin the null device.
    Detached,
    /// The tool's session (the sudo ticket), a process group of its own.
    OwnGroup,
    /// The tool's own group: the terminal is handed over on purpose.
    Handover,
}

static DETACHER: OnceLock<PathBuf> = OnceLock::new();

/// Make `exe` (a binary whose `main` answers [`DETACH_ARG`] through [`enter`])
/// the trampoline for every detached child. The first call wins.
pub fn install_detacher(exe: PathBuf) {
    let _ = DETACHER.set(exe);
}

/// The trampoline in use, if one is installed.
#[must_use]
pub fn detacher() -> Option<&'static PathBuf> {
    DETACHER.get()
}

/// `Some(<program> <argv0> <args...>)` when `raw` (the process's arguments
/// without the program name) asks this process to be the trampoline.
#[must_use]
pub fn trampoline_args(raw: &[OsString]) -> Option<&[OsString]> {
    match raw.split_first() {
        Some((first, rest)) if first == DETACH_ARG => Some(rest),
        _ => None,
    }
}

/// The first thing a binary's `main` does: be the trampoline if asked to,
/// else install itself as the trampoline for every detached child.
///
/// `Some(reason)`: this process was only a trampoline and it failed; the
/// caller prints the reason and exits non-zero without running anything else.
/// `None`: the ordinary start of a run.
#[must_use]
pub fn enter() -> Option<String> {
    let raw: Vec<OsString> = std::env::args_os().skip(1).collect();
    enter_with(&raw, std::env::current_exe().ok())
}

/// [`enter`] for given arguments and executable, so every arm is a test.
#[must_use]
pub fn enter_with(raw: &[OsString], exe: Option<PathBuf>) -> Option<String> {
    if let Some(rest) = trampoline_args(raw) {
        return Some(detach_exec(rest));
    }
    if let Some(exe) = exe {
        install_detacher(exe);
    }
    None
}

/// A [`Command`] for `program` with the terminal arrangement `terminal`
/// names. Callers add arguments, stdio, environment and a working directory
/// exactly as they would to `Command::new(program)`.
///
/// A bare `program` is resolved here, by stat, against the process's `PATH`
/// (the one the child inherits) and spawned by its absolute path: a bare
/// name handed to `posix_spawnp` costs one failed spawn per PATH entry
/// before the one that holds it (HL.SPAWNBARE). A program nothing on `PATH`
/// holds stays bare, so its spawn fails exactly as it always did. A child
/// given ANOTHER `PATH` (or a working directory a relative PATH entry
/// depends on) is built with [`Spawn`], which resolves against them at
/// spawn time.
///
/// # Errors
///
/// With a trampoline installed, a detached `program` that is not an
/// executable on `PATH` (or, with a `/`, at that path) is refused here with
/// the error the spawn itself would have given: past the trampoline a
/// missing program is only an exit code, and callers read "could not start"
/// differently from "ran and failed".
pub fn command(program: &str, terminal: Terminal) -> std::io::Result<Command> {
    arranged(program, terminal, std::env::var_os("PATH").as_deref(), None)
}

/// [`command`] against a given search path and (absolute) working directory.
fn arranged(
    program: &str,
    terminal: Terminal,
    search_path: Option<&OsStr>,
    cwd: Option<&Path>,
) -> std::io::Result<Command> {
    let resolved = crate::which::resolve_in(program, search_path, cwd);
    match terminal {
        Terminal::Handover => Ok(named(program, resolved.as_deref())),
        Terminal::OwnGroup => Ok(own_group(named(program, resolved.as_deref()))),
        Terminal::Detached => {
            let mut command = match DETACHER.get() {
                None => own_group(named(program, resolved.as_deref())),
                Some(exe) => {
                    let path = resolved
                        .or_else(|| crate::which::find_in(program, search_path))
                        .ok_or_else(|| {
                            std::io::Error::new(
                                std::io::ErrorKind::NotFound,
                                format!("{program}: not an executable on PATH"),
                            )
                        })?;
                    let mut through = Command::new(exe);
                    through.arg(DETACH_ARG).arg(path).arg(program);
                    through
                }
            };
            command.stdin(Stdio::null());
            Ok(command)
        }
    }
}

/// The child that runs `program`: by its `resolved` path when there is one,
/// with `program` still its argv[0] -- the name it was asked for, as the
/// bare search gave it (a usage line, `$0`, a multi-call binary read it).
fn named(program: &str, resolved: Option<&Path>) -> Command {
    match resolved {
        Some(path) => {
            let mut command = Command::new(path);
            command.arg0(program);
            command
        }
        None => Command::new(program),
    }
}

fn own_group(mut command: Command) -> Command {
    command.process_group(0);
    command
}

/// What the child's `PATH` will be.
enum ChildPath {
    Inherited,
    Set(OsString),
    Unset,
}

type Step = Box<dyn FnOnce(&mut Command) + Send>;

/// [`command`] built lazily: the bare name is resolved when the child is
/// spawned, against the `PATH` and working directory the CHILD will have
/// (after [`Spawn::env`], [`Spawn::env_remove`], [`Spawn::env_clear`] and
/// [`Spawn::current_dir`]), by an uncached stat per spawn, so a test that
/// prepends a stub directory still wins (GOH.SPAWNRULES SP1, Neon finding 8).
pub struct Spawn {
    program: String,
    terminal: Terminal,
    path: ChildPath,
    cwd: Option<PathBuf>,
    steps: Vec<Step>,
    built: bool,
}

impl Spawn {
    /// A child running `program` with the terminal arrangement `terminal`.
    #[must_use]
    pub fn new(program: &str, terminal: Terminal) -> Self {
        Self {
            program: program.to_owned(),
            terminal,
            path: ChildPath::Inherited,
            cwd: None,
            steps: Vec::new(),
            built: false,
        }
    }

    fn step(&mut self, step: impl FnOnce(&mut Command) + Send + 'static) -> &mut Self {
        self.steps.push(Box::new(step));
        self
    }

    /// As [`Command::arg`].
    pub fn arg(&mut self, arg: impl AsRef<OsStr>) -> &mut Self {
        let arg = arg.as_ref().to_owned();
        self.step(move |c| {
            c.arg(arg);
        })
    }

    /// As [`Command::args`].
    pub fn args<I, S>(&mut self, args: I) -> &mut Self
    where
        I: IntoIterator<Item = S>,
        S: AsRef<OsStr>,
    {
        for arg in args {
            self.arg(arg);
        }
        self
    }

    /// As [`Command::env`]; a `PATH` set here is the one the name resolves on.
    pub fn env(&mut self, key: impl AsRef<OsStr>, value: impl AsRef<OsStr>) -> &mut Self {
        let (key, value) = (key.as_ref().to_owned(), value.as_ref().to_owned());
        if key == "PATH" {
            self.path = ChildPath::Set(value.clone());
        }
        self.step(move |c| {
            c.env(key, value);
        })
    }

    /// As [`Command::envs`].
    pub fn envs<I, K, V>(&mut self, vars: I) -> &mut Self
    where
        I: IntoIterator<Item = (K, V)>,
        K: AsRef<OsStr>,
        V: AsRef<OsStr>,
    {
        for (key, value) in vars {
            self.env(key, value);
        }
        self
    }

    /// As [`Command::env_remove`].
    pub fn env_remove(&mut self, key: impl AsRef<OsStr>) -> &mut Self {
        let key = key.as_ref().to_owned();
        if key == "PATH" {
            self.path = ChildPath::Unset;
        }
        self.step(move |c| {
            c.env_remove(key);
        })
    }

    /// As [`Command::env_clear`].
    pub fn env_clear(&mut self) -> &mut Self {
        self.path = ChildPath::Unset;
        self.step(|c| {
            c.env_clear();
        })
    }

    /// As [`Command::current_dir`]; a relative PATH entry resolves under it.
    pub fn current_dir(&mut self, dir: impl AsRef<Path>) -> &mut Self {
        let dir = dir.as_ref().to_owned();
        self.cwd = Some(dir.clone());
        self.step(move |c| {
            c.current_dir(dir);
        })
    }

    /// As [`Command::stdin`].
    pub fn stdin(&mut self, cfg: impl Into<Stdio>) -> &mut Self {
        let cfg = cfg.into();
        self.step(move |c| {
            c.stdin(cfg);
        })
    }

    /// As [`Command::stdout`].
    pub fn stdout(&mut self, cfg: impl Into<Stdio>) -> &mut Self {
        let cfg = cfg.into();
        self.step(move |c| {
            c.stdout(cfg);
        })
    }

    /// As [`Command::stderr`].
    pub fn stderr(&mut self, cfg: impl Into<Stdio>) -> &mut Self {
        let cfg = cfg.into();
        self.step(move |c| {
            c.stderr(cfg);
        })
    }

    /// The [`Command`] this child is, its program resolved now. A `Spawn`
    /// builds ONE child: its configuration moves into the `Command`.
    ///
    /// # Errors
    ///
    /// As [`command`]: a detached program that is not there, refused before
    /// the trampoline runs; and `InvalidInput` when it already built one.
    pub fn build(&mut self) -> std::io::Result<Command> {
        let search_path = match &self.path {
            ChildPath::Inherited => std::env::var_os("PATH"),
            ChildPath::Set(path) => Some(path.clone()),
            ChildPath::Unset => None,
        };
        if self.built {
            return Err(std::io::Error::new(
                std::io::ErrorKind::InvalidInput,
                format!("{}: a Spawn builds one child; build another", self.program),
            ));
        }
        self.built = true;
        let cwd = match &self.cwd {
            Some(dir) if dir.is_absolute() => Some(dir.clone()),
            dir => std::env::current_dir().ok().map(|here| {
                dir.as_ref()
                    .map_or_else(|| here.clone(), |dir| here.join(dir))
            }),
        };
        let mut command = arranged(
            &self.program,
            self.terminal,
            search_path.as_deref(),
            cwd.as_deref(),
        )?;
        for step in std::mem::take(&mut self.steps) {
            step(&mut command);
        }
        Ok(command)
    }

    /// As [`Command::spawn`].
    ///
    /// # Errors
    ///
    /// As [`Spawn::build`], then as [`Command::spawn`].
    pub fn spawn(&mut self) -> std::io::Result<std::process::Child> {
        self.build()?.spawn()
    }

    /// As [`Command::output`].
    ///
    /// # Errors
    ///
    /// As [`Spawn::build`], then as [`Command::output`].
    pub fn output(&mut self) -> std::io::Result<std::process::Output> {
        self.build()?.output()
    }

    /// As [`Command::status`].
    ///
    /// # Errors
    ///
    /// As [`Spawn::build`], then as [`Command::status`].
    pub fn status(&mut self) -> std::io::Result<std::process::ExitStatus> {
        self.build()?.status()
    }
}

/// The trampoline: `args` is `<program> <argv0> <args...>` (what follows
/// [`DETACH_ARG`]). Leave the terminal's session, then become `program`.
///
/// Returns only on failure, with the reason; the caller prints it and exits
/// non-zero. It never runs the program on the terminal it was asked to leave.
#[must_use]
pub fn detach_exec(args: &[OsString]) -> String {
    let [program, argv0, rest @ ..] = args else {
        return format!("usage: {DETACH_ARG} <program> <argv0> [args...]");
    };
    if let Err(e) = rustix::process::setsid() {
        return format!(
            "cannot leave the terminal's session for {}: {e}",
            argv0.to_string_lossy()
        );
    }
    let error = Command::new(program).arg0(argv0).args(rest).exec();
    format!("cannot run {}: {error}", argv0.to_string_lossy())
}

#[cfg(test)]
#[path = "spawn_tests.rs"]
mod tests;
