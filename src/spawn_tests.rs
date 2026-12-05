use super::*;

use rustix::process::{Pid, getpgid, getpgrp, getsid};
use std::ffi::OsStr;
use std::path::Path;

/// The variable that tells a re-run of this test binary which role it plays.
const ROLE: &str = "HOUSE_LIB_SPAWN_ROLE";

#[test]
fn only_the_detach_argument_makes_a_process_the_trampoline() {
    let os = |s: &str| OsString::from(s);
    let raw = [os("__detach"), os("/bin/echo"), os("echo"), os("hi")];
    assert_eq!(
        trampoline_args(&raw),
        Some(&[os("/bin/echo"), os("echo"), os("hi")][..])
    );
    assert_eq!(trampoline_args(&[os("--deps")]), None);
    assert_eq!(trampoline_args(&[]), None);
}

#[test]
fn the_trampoline_refuses_a_short_argv_with_its_usage() {
    assert!(detach_exec(&[]).starts_with("usage: __detach"));
    assert!(detach_exec(&[OsString::from("/bin/true")]).starts_with("usage:"));
}

/// The process group of a child built under `terminal`.
fn group_of(terminal: Terminal) -> Pid {
    let mut child = command("sleep", terminal)
        .unwrap()
        .arg("5")
        .stdin(Stdio::null())
        .spawn()
        .unwrap();
    let group = getpgid(Some(Pid::from_child(&child))).unwrap();
    child.kill().unwrap();
    child.wait().unwrap();
    group
}

#[test]
fn a_ticket_holder_runs_in_a_group_of_its_own() {
    assert_ne!(group_of(Terminal::OwnGroup), getpgrp());
}

#[test]
fn a_handover_shares_our_group() {
    assert_eq!(group_of(Terminal::Handover), getpgrp());
}

#[test]
fn detached_without_a_trampoline_still_leaves_our_group() {
    // This suite never installs one in-process: a caller without the
    // trampoline gets the own-group isolation.
    assert!(detacher().is_none());
    assert_ne!(group_of(Terminal::Detached), getpgrp());
}

#[test]
fn a_ticket_holder_and_a_handover_keep_our_session() {
    // sudo keys its ticket on the terminal AND the session: a ticket holder
    // in a new session would find no ticket.
    for terminal in [Terminal::OwnGroup, Terminal::Handover] {
        let mut child = command("sleep", terminal)
            .unwrap()
            .arg("5")
            .stdin(Stdio::null())
            .spawn()
            .unwrap();
        let theirs = getsid(Some(Pid::from_child(&child))).unwrap();
        child.kill().unwrap();
        child.wait().unwrap();
        assert_eq!(theirs, getsid(None).unwrap(), "{terminal:?}");
    }
}

/// A detached child's stdin is the null device even when the tool's own stdin
/// carries input: run in a fresh process whose stdin is a pipe holding a
/// line, the child must not read it. (`Command::output` would null stdin by
/// itself, so the role spawns and waits instead.)
#[test]
fn a_detached_child_reads_the_null_device_unless_told_otherwise() {
    let text = run_role("stdin", b"leaked\n");
    assert!(
        text.contains("role stdin done"),
        "the role returned early: {text}"
    );
}

#[test]
fn stdin_role() {
    if std::env::var(ROLE).as_deref() != Ok("stdin") {
        return;
    }
    let out = command("cat", Terminal::Detached)
        .unwrap()
        .arg("-")
        .stdout(Stdio::piped())
        .spawn()
        .unwrap()
        .wait_with_output()
        .unwrap();
    assert!(out.status.success(), "{out:?}");
    assert_eq!(String::from_utf8_lossy(&out.stdout), "");
    println!("role stdin done");
}

/// This test binary re-run for the one test `<role>_role`, with `input` on
/// its stdin; its stdout, after asserting it ran and passed.
fn run_role(role: &str, input: &[u8]) -> String {
    run_role_with(role, input, &[])
}

/// [`run_role`] with `envs` added to the re-run's environment.
fn run_role_with(role: &str, input: &[u8], envs: &[(&str, &OsStr)]) -> String {
    use std::io::Write as _;
    let mut child = Command::new(std::env::current_exe().unwrap())
        .args([
            "--exact",
            &format!("spawn::tests::{role}_role"),
            "--nocapture",
        ])
        .env(ROLE, role)
        .envs(envs.iter().copied())
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .unwrap();
    child.stdin.take().unwrap().write_all(input).unwrap();
    let out = child.wait_with_output().unwrap();
    let text = String::from_utf8_lossy(&out.stdout).into_owned();
    assert!(
        out.status.success(),
        "{text}{}",
        String::from_utf8_lossy(&out.stderr)
    );
    assert!(text.contains("1 passed"), "the role did not run: {text}");
    text
}

#[test]
fn a_missing_program_without_a_trampoline_fails_at_spawn_as_std_would() {
    let err = command("definitely-not-a-real-binary-xyz", Terminal::Detached)
        .unwrap()
        .spawn()
        .unwrap_err();
    assert_eq!(err.kind(), std::io::ErrorKind::NotFound);
}

/// The trampoline in a process of its own: `setsid` takes the process out of
/// its session, and the installed trampoline is process-wide.
#[test]
fn the_trampoline_and_the_detached_command_hold_in_a_fresh_process() {
    let text = run_role("trampoline", b"");
    assert!(
        text.contains("role trampoline done"),
        "the role returned early: {text}"
    );
}

#[test]
fn trampoline_role() {
    if std::env::var(ROLE).as_deref() != Ok("trampoline") {
        return;
    }
    install_detacher(PathBuf::from("/the/trampoline"));
    install_detacher(PathBuf::from("/another"));
    assert_eq!(
        detacher(),
        Some(&PathBuf::from("/the/trampoline")),
        "first wins"
    );
    // A program that is not there is refused before anything runs.
    let err = command("definitely-not-a-real-binary-xyz", Terminal::Detached).unwrap_err();
    assert_eq!(err.kind(), std::io::ErrorKind::NotFound);
    // A real one runs THROUGH the trampoline: `<exe> __detach <path> <name>`.
    let built = command("sh", Terminal::Detached).unwrap();
    assert_eq!(built.get_program(), "/the/trampoline");
    let args: Vec<_> = built.get_args().collect();
    assert_eq!(args[0], DETACH_ARG);
    assert!(Path::new(args[1]).is_absolute() && args[1].to_string_lossy().ends_with("/sh"));
    assert_eq!(args[2], "sh");
    // The other modes never go through it: they start the program itself.
    for terminal in [Terminal::OwnGroup, Terminal::Handover] {
        let program = command("sh", terminal).unwrap().get_program().to_owned();
        assert!(
            Path::new(&program).is_absolute() && program.to_string_lossy().ends_with("/sh"),
            "{terminal:?}: {program:?}"
        );
    }
    // setsid succeeds in a fresh process and the program it cannot exec is
    // named; a session leader's second setsid is refused, and named too.
    let missing = [
        OsString::from("/definitely/not/a/program"),
        OsString::from("argv0-name"),
    ];
    let first = detach_exec(&missing);
    assert!(first.starts_with("cannot run argv0-name:"), "{first}");
    let second = detach_exec(&missing);
    assert!(
        second.starts_with("cannot leave the terminal's session for argv0-name:"),
        "{second}"
    );
    // `enter`: a trampoline request is answered as one...
    let request = [
        OsString::from(DETACH_ARG),
        OsString::from("/definitely/not/a/program"),
        OsString::from("asked-for"),
    ];
    let reason = enter_with(&request, None).expect("a trampoline request is answered");
    assert!(reason.contains("asked-for"), "{reason}");
    // ...anything else starts a run, installing nothing without an exe...
    assert_eq!(enter_with(&[OsString::from("--deps")], None), None);
    // ...and the real entry leaves the installed trampoline standing.
    assert_eq!(enter(), None);
    assert_eq!(detacher(), Some(&PathBuf::from("/the/trampoline")));
    println!("role trampoline done");
}

/// Eleven PATH entries that miss, then the directory holding `true`: the
/// shape of a login PATH whose user directories come before the system's.
/// A bare name searched by `posix_spawnp` pays one failed spawn per miss.
fn twelve_entry_path(dir: &Path) -> OsString {
    let truth = crate::which::find_on_path("true").expect("`true` on PATH");
    let mut entries: Vec<PathBuf> = (0..11).map(|i| dir.join(format!("miss{i}"))).collect();
    entries.push(truth.parent().unwrap().to_path_buf());
    std::env::join_paths(entries).unwrap()
}

/// HL.SPAWNBARE: a bare name is resolved once, by stat, against the PATH the
/// child gets, and the child is spawned by its absolute path -- in every
/// terminal arrangement. (A process of its own: the PATH is the process's.)
#[test]
fn a_bare_name_is_spawned_by_its_absolute_path_in_every_arrangement() {
    let dir = tempfile::tempdir().unwrap();
    let path = twelve_entry_path(dir.path());
    let text = run_role_with("bare", b"", &[("PATH", &path)]);
    assert!(
        text.contains("role bare done"),
        "the role returned early: {text}"
    );
}

#[test]
fn bare_role() {
    if std::env::var(ROLE).as_deref() != Ok("bare") {
        return;
    }
    assert_eq!(
        std::env::split_paths(&std::env::var_os("PATH").unwrap()).count(),
        12
    );
    for terminal in [Terminal::Handover, Terminal::OwnGroup, Terminal::Detached] {
        let mut built = command("true", terminal).unwrap();
        let program = built.get_program().to_owned();
        assert!(
            Path::new(&program).is_absolute() && program.to_string_lossy().ends_with("/true"),
            "{terminal:?} spawns {program:?}"
        );
        assert!(built.status().unwrap().success(), "{terminal:?}");
    }
    // Through the trampoline the resolved path is its argument.
    install_detacher(PathBuf::from("/the/trampoline"));
    let built = command("true", Terminal::Detached).unwrap();
    let args: Vec<_> = built.get_args().collect();
    assert!(Path::new(args[1]).is_absolute(), "{args:?}");
    println!("role bare done");
}

/// An executable stub script at `dir/<name>`.
fn stub(dir: &Path, name: &str) -> PathBuf {
    use std::os::unix::fs::PermissionsExt as _;
    std::fs::create_dir_all(dir).unwrap();
    let path = dir.join(name);
    std::fs::write(&path, "#!/bin/sh\nexit 0\n").unwrap();
    std::fs::set_permissions(&path, std::fs::Permissions::from_mode(0o755)).unwrap();
    path
}

#[test]
fn a_lazy_child_resolves_on_its_own_path_in_every_arrangement() {
    let dir = tempfile::tempdir().unwrap();
    let path = twelve_entry_path(dir.path());
    for terminal in [Terminal::Handover, Terminal::OwnGroup, Terminal::Detached] {
        let mut child = Spawn::new("true", terminal);
        child.env("PATH", &path);
        let program = child.build().unwrap().get_program().to_owned();
        assert!(
            Path::new(&program).is_absolute() && program.to_string_lossy().ends_with("/true"),
            "{terminal:?} spawns {program:?}"
        );
        let mut child = Spawn::new("true", terminal);
        assert!(child.env("PATH", &path).status().unwrap().success());
    }
}

#[test]
fn a_stub_directory_put_first_on_the_childs_path_wins() {
    let dir = tempfile::tempdir().unwrap();
    let fake = stub(&dir.path().join("stubs"), "true");
    let mut path = std::env::split_paths(&twelve_entry_path(dir.path())).collect::<Vec<_>>();
    path.insert(0, dir.path().join("stubs"));
    let mut child = Spawn::new("true", Terminal::OwnGroup);
    child.env("PATH", std::env::join_paths(path).unwrap());
    assert_eq!(child.build().unwrap().get_program(), fake.as_os_str());
}

#[test]
fn a_relative_path_entry_resolves_under_the_childs_working_directory() {
    let dir = tempfile::tempdir().unwrap();
    let tool = stub(&dir.path().join("rel/bin"), "house-lib-tool");
    let mut child = Spawn::new("house-lib-tool", Terminal::OwnGroup);
    child.env("PATH", "rel/bin").current_dir(dir.path());
    let built = child.build().unwrap();
    assert_eq!(built.get_program(), tool.as_os_str());
    assert_eq!(built.get_current_dir(), Some(dir.path()));
    // Without the child's directory known, `command` leaves the search to
    // the spawn rather than guess it from ours.
    assert_eq!(
        crate::which::resolve_in("house-lib-tool", Some(OsStr::new("rel/bin")), None),
        None
    );
}

#[test]
fn a_child_with_no_path_or_no_such_program_is_left_to_the_spawn() {
    let mut cleared = Spawn::new("true", Terminal::Handover);
    cleared.env("PATH", "/usr/bin").env_clear();
    assert_eq!(cleared.build().unwrap().get_program(), "true");
    let mut removed = Spawn::new("true", Terminal::Handover);
    removed.env_remove("PATH");
    assert_eq!(removed.build().unwrap().get_program(), "true");
    let mut missing = Spawn::new("definitely-not-a-real-binary-xyz", Terminal::Detached);
    assert_eq!(
        missing.spawn().unwrap_err().kind(),
        std::io::ErrorKind::NotFound
    );
    let mut path = Spawn::new("/definitely/not/a/program", Terminal::OwnGroup);
    assert_eq!(
        path.build().unwrap().get_program(),
        "/definitely/not/a/program"
    );
}

#[test]
fn a_lazy_child_carries_its_arguments_environment_and_stdio() {
    let out = Spawn::new("sh", Terminal::Detached)
        .args(["-c", "printf '%s' \"$HOUSE_LIB_X\"; cat"])
        .envs([("HOUSE_LIB_X", "carried")])
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .output()
        .unwrap();
    assert!(out.status.success(), "{out:?}");
    assert_eq!(String::from_utf8_lossy(&out.stdout), "carried");
    let mut env = Spawn::new("sh", Terminal::Handover);
    env.arg("-c").arg("true").env("HOUSE_LIB_Y", "1");
    let built = env.build().unwrap();
    assert!(Path::new(built.get_program()).is_absolute());
    assert!(
        built
            .get_envs()
            .any(|(k, v)| k == "HOUSE_LIB_Y" && v == Some(OsStr::new("1")))
    );
}

#[test]
fn a_resolved_child_still_sees_the_name_it_was_asked_for_as_argv0() {
    for terminal in [Terminal::Handover, Terminal::OwnGroup, Terminal::Detached] {
        let out = command("sh", terminal)
            .unwrap()
            .args(["-c", "printf '%s' \"$0\""])
            .output()
            .unwrap();
        assert_eq!(String::from_utf8_lossy(&out.stdout), "sh", "{terminal:?}");
        let out = Spawn::new("sh", terminal)
            .args(["-c", "printf '%s' \"$0\""])
            .output()
            .unwrap();
        assert_eq!(String::from_utf8_lossy(&out.stdout), "sh", "{terminal:?}");
    }
}

#[test]
fn a_spawn_builds_one_child_and_refuses_a_second() {
    let mut once = Spawn::new("true", Terminal::OwnGroup);
    once.stdout(Stdio::null());
    assert!(once.status().unwrap().success());
    let err = once.status().unwrap_err();
    assert_eq!(err.kind(), std::io::ErrorKind::InvalidInput, "{err}");
}

#[test]
fn removing_another_variable_keeps_the_inherited_path() {
    let mut child = Spawn::new("true", Terminal::Handover);
    child.env_remove("HOUSE_LIB_GONE");
    let built = child.build().unwrap();
    assert!(Path::new(built.get_program()).is_absolute());
    assert!(
        built
            .get_envs()
            .any(|(k, v)| k == "HOUSE_LIB_GONE" && v.is_none())
    );
}
