//! The miss → install → use path, against a fake installer seam.

use super::*;
use std::cell::RefCell;
use std::collections::HashSet;

/// A machine where `present` names what the probe finds, and installing a
/// row's command makes that row present (unless the command is in `broken`,
/// or `inert`, which exits 0 and leaves nothing behind).
#[derive(Default)]
struct FakeHost {
    present: RefCell<HashSet<String>>,
    broken: HashSet<String>,
    inert: HashSet<String>,
    installs: RefCell<Vec<String>>,
    probes: RefCell<Vec<String>>,
    said: RefCell<Vec<String>>,
}

impl FakeHost {
    fn with(present: &[&str]) -> Self {
        let host = Self::default();
        for p in present {
            host.present.borrow_mut().insert((*p).to_owned());
        }
        host
    }
}

impl Host for FakeHost {
    fn probe(&self, dep: &Dependency) -> Option<String> {
        self.probes.borrow_mut().push(dep.name.to_owned());
        self.present
            .borrow()
            .contains(dep.name)
            .then(|| format!("/fake/{}", dep.name))
    }

    fn install(&self, argv: &[&str]) -> Result<(), String> {
        let line = argv.join(" ");
        self.installs.borrow_mut().push(line.clone());
        if self.broken.contains(&line) {
            return Err("exit status 1".to_owned());
        }
        if !self.inert.contains(&line) {
            let name = argv.last().copied().unwrap_or_default();
            self.present.borrow_mut().insert(name.to_owned());
        }
        Ok(())
    }

    fn say(&self, line: &str) {
        self.said.borrow_mut().push(line.to_owned());
    }
}

const TABLE: &[Dependency] = &[
    Dependency {
        name: "python3",
        pin: "3.15",
        needed_for: "the installer",
        probe: Probe::Command("python3"),
        install: &[],
        requires: &[],
        manual: "install Python 3 with Homebrew",
    },
    Dependency {
        name: "pkg",
        pin: "1.0",
        needed_for: "the browser fetch",
        probe: Probe::PythonModule("pkg"),
        install: &["pip", "install", "pkg"],
        requires: &["python3"],
        manual: "",
    },
    Dependency {
        name: "browser",
        pin: "2.0",
        needed_for: "the collector",
        probe: Probe::Located("browser"),
        install: &["fetch", "browser"],
        requires: &["pkg"],
        manual: "",
    },
];

#[test]
fn a_present_dependency_is_used_and_nothing_is_installed() {
    let host = FakeHost::with(&["python3", "pkg", "browser"]);
    assert_eq!(
        ensure(TABLE, "browser", &host),
        Health::Present("/fake/browser".to_owned())
    );
    assert_eq!(*host.installs.borrow(), Vec::<String>::new());
    assert_eq!(
        *host.said.borrow(),
        Vec::<String>::new(),
        "a present row says nothing"
    );
}

#[test]
fn a_miss_installs_its_prerequisites_then_itself_and_is_used() {
    let host = FakeHost::with(&["python3"]);
    let health = ensure(TABLE, "browser", &host);
    assert_eq!(health, Health::Installed("/fake/browser".to_owned()));
    assert_eq!(health.location(), Some("/fake/browser"));
    assert_eq!(
        *host.installs.borrow(),
        vec!["pip install pkg".to_owned(), "fetch browser".to_owned()],
        "prerequisite first, then the row"
    );
    let said = host.said.borrow();
    assert!(
        said.iter()
            .any(|l| l.starts_with("→ browser 2.0 is missing")
                && l.contains("needed for the collector")
                && l.contains("fetch browser")),
        "the install is announced with its reason and command: {said:?}"
    );
    assert!(
        said.iter()
            .any(|l| l.starts_with("✓ installed browser 2.0"))
    );
}

#[test]
fn a_failed_install_degrades_with_the_reason() {
    let mut host = FakeHost::with(&["python3", "pkg"]);
    host.broken.insert("fetch browser".to_owned());
    let health = ensure(TABLE, "browser", &host);
    let Health::Unavailable(why) = &health else {
        panic!("expected unavailable, got {health:?}");
    };
    assert!(
        why.contains("could not be installed (exit status 1)"),
        "{why}"
    );
    assert!(why.contains("the collector is degraded"), "{why}");
    assert_eq!(health.location(), None);
    assert!(host.said.borrow().iter().any(|l| l.starts_with("⚠ ")));
}

#[test]
fn an_install_that_leaves_nothing_behind_is_not_a_success() {
    let mut host = FakeHost::with(&["python3", "pkg"]);
    host.inert.insert("fetch browser".to_owned());
    let health = ensure(TABLE, "browser", &host);
    assert!(
        matches!(&health, Health::Unavailable(w) if w.contains("probe still cannot find it")),
        "{health:?}"
    );
}

#[test]
fn an_uninstallable_prerequisite_stops_the_chain_with_its_reason() {
    let host = FakeHost::with(&[]);
    let health = ensure(TABLE, "browser", &host);
    let Health::Unavailable(why) = &health else {
        panic!("{health:?}");
    };
    assert!(why.contains("it needs pkg"), "{why}");
    assert!(why.contains("install Python 3 with Homebrew"), "{why}");
    assert_eq!(
        *host.installs.borrow(),
        Vec::<String>::new(),
        "nothing runs past a dead prerequisite"
    );
}

#[test]
fn an_unknown_name_and_a_cycle_are_reasons_not_panics() {
    const CYCLE: &[Dependency] = &[
        Dependency {
            name: "a",
            pin: "1",
            needed_for: "x",
            probe: Probe::Command("a"),
            install: &["i", "a"],
            requires: &["b"],
            manual: "",
        },
        Dependency {
            name: "b",
            pin: "1",
            needed_for: "x",
            probe: Probe::Command("b"),
            install: &["i", "b"],
            requires: &["a"],
            manual: "",
        },
    ];
    let host = FakeHost::with(&[]);
    assert!(matches!(ensure(TABLE, "nope", &host), Health::Unavailable(w) if w.contains("not in")));
    assert!(matches!(ensure(CYCLE, "a", &host), Health::Unavailable(w) if w.contains("cycle")));
}

#[test]
fn ensure_all_reports_every_row_and_render_shows_state_and_pin() {
    let host = FakeHost::with(&["python3"]);
    let rows = ensure_all(TABLE, &host);
    assert_eq!(rows.len(), TABLE.len());
    let text = render(&rows);
    assert!(text.contains("python3"), "{text}");
    assert!(text.contains("✓ present"), "{text}");
    assert!(text.contains("✓ installed"), "{text}");
    assert!(text.contains("pin 2.0"), "{text}");
    let none = FakeHost::with(&[]);
    assert!(render(&ensure_all(TABLE, &none)).contains("⚠ unavailable"));
}

#[test]
fn the_switch_is_off_only_when_said_so() {
    assert!(!switched_off(None));
    assert!(!switched_off(Some("1")));
    assert!(!switched_off(Some("")));
    for off in ["0", "off", "OFF", " no ", "false"] {
        assert!(switched_off(Some(off)), "{off}");
    }
}

/// A row is settled once per run: `ensure_all` asks for `pkg` as a row and
/// again as `browser`'s prerequisite, and its failing installer runs ONCE,
/// its warning said once. The verdict is final within the run.
#[test]
fn ensure_all_settles_each_row_once() {
    let mut host = FakeHost::with(&["python3"]);
    host.broken.insert("pip install pkg".to_owned());
    let rows = ensure_all(TABLE, &host);
    assert_eq!(
        *host.installs.borrow(),
        vec!["pip install pkg".to_owned()],
        "a settled row is never installed again"
    );
    let said = host.said.borrow();
    let pkg_warnings = said.iter().filter(|l| l.starts_with("⚠ pkg ")).count();
    assert_eq!(pkg_warnings, 1, "{said:?}");
    assert!(matches!(&rows[1].1, Health::Unavailable(w) if w.contains("could not be installed")));
    assert!(matches!(&rows[2].1, Health::Unavailable(w) if w.contains("it needs pkg")));
}

/// The verdict table's moves: absent -> settling -> settled, nothing else.
#[test]
fn a_verdict_moves_only_from_asked_to_settled_once() {
    let mut run = Verdicts::default();
    let ok = Health::Present("/x".to_owned());
    let other = Health::Unavailable("later".to_owned());
    assert_eq!(
        run.settle("never-asked", ok.clone()),
        Err(None),
        "a row nobody asked for cannot be settled"
    );
    assert_eq!(
        run.ask("never-asked"),
        Asked::Fresh,
        "and the refusal left it absent"
    );
    assert_eq!(run.ask("a"), Asked::Fresh);
    assert_eq!(run.ask("a"), Asked::Cycle, "asked again while settling");
    assert_eq!(run.settle("a", ok.clone()), Ok(ok.clone()));
    assert_eq!(
        run.settle("a", other),
        Err(Some(ok.clone())),
        "a settled verdict is final"
    );
    assert_eq!(run.ask("a"), Asked::Settled(ok.clone()));
    assert_eq!(
        run.found("a", "/y".to_owned()),
        Err(Some(ok)),
        "a usable verdict is not revised"
    );
    assert_eq!(run.found("gone", "/y".to_owned()), Err(None));
    assert_eq!(run.ask("b"), Asked::Fresh);
    assert_eq!(
        run.found("b", "/y".to_owned()),
        Err(None),
        "a settling row is not found"
    );
    let missing = Health::Unavailable("no".to_owned());
    assert_eq!(
        run.settle("b", missing),
        Ok(Health::Unavailable("no".to_owned()))
    );
    assert_eq!(
        run.found("b", "/y".to_owned()),
        Ok(Health::Present("/y".to_owned())),
        "unavailable -> present, by the probe"
    );
    assert_eq!(
        run.ask("b"),
        Asked::Settled(Health::Present("/y".to_owned()))
    );
}

const fn row(
    name: &'static str,
    install: &'static [&'static str],
    requires: &'static [&'static str],
) -> Dependency {
    Dependency {
        name,
        pin: "1",
        needed_for: "x",
        probe: Probe::Command(name),
        install,
        requires,
        manual: if install.is_empty() { "by hand" } else { "" },
    }
}

/// A diamond (`top` needs `b` and `c`, both need `d`) settles `d` once: one
/// probe, and no false cycle on the second path to it.
#[test]
fn a_shared_prerequisite_is_settled_once_and_is_no_cycle() {
    const DIAMOND: &[Dependency] = &[
        row("top", &["i", "top"], &["b", "c"]),
        row("b", &["i", "b"], &["d"]),
        row("c", &["i", "c"], &["d"]),
        row("d", &[], &[]),
    ];
    let host = FakeHost::with(&["d"]);
    assert_eq!(
        ensure(DIAMOND, "top", &host),
        Health::Installed("/fake/top".to_owned())
    );
    let d_probes = host.probes.borrow().iter().filter(|p| *p == "d").count();
    assert_eq!(d_probes, 1, "{:?}", host.probes.borrow());
    assert_eq!(*host.installs.borrow(), ["i b", "i c", "i top"]);
}

/// A cycle is warned about once, by the row it stops, with the cycle named.
#[test]
fn a_cycle_is_warned_about_once() {
    const SELF: &[Dependency] = &[row("a", &["i", "a"], &["a"])];
    let host = FakeHost::with(&[]);
    let health = ensure(SELF, "a", &host);
    assert!(
        matches!(&health, Health::Unavailable(w) if w.contains("cycle")),
        "{health:?}"
    );
    let said = host.said.borrow();
    assert_eq!(
        said.iter().filter(|l| l.starts_with('⚠')).count(),
        1,
        "{said:?}"
    );
    assert_eq!(*host.installs.borrow(), Vec::<String>::new());
}

/// A row settled unavailable that a LATER row's installer provides as a side
/// effect is found by a fresh probe when a third row needs it: unavailable is
/// the one verdict a run may revise, and only to present, only by the probe.
#[test]
fn an_unavailable_row_another_install_provided_is_found_again() {
    const TABLE_SIDE: &[Dependency] = &[
        row("a", &[], &[]),
        // Its installer leaves `a` behind (the fake marks the last word present).
        row("b", &["i", "a"], &[]),
        row("c", &["i", "c"], &["a"]),
    ];
    let host = FakeHost::with(&[]);
    let rows = ensure_all(TABLE_SIDE, &host);
    assert!(matches!(&rows[0].1, Health::Unavailable(_)), "{rows:?}");
    assert_eq!(
        rows[2].1,
        Health::Installed("/fake/c".to_owned()),
        "{rows:?}"
    );
    assert_eq!(
        *host.installs.borrow(),
        ["i a", "i c"],
        "a is never installed by c"
    );
}

/// `install` and `manual` are one fact in two fields: a row says how it is
/// installed, or why it cannot be. A row that says neither is refused by name,
/// never reported with an empty reason.
#[test]
fn a_row_with_no_install_and_no_manual_step_is_named_as_such() {
    const NEITHER: &[Dependency] = &[Dependency {
        manual: "",
        ..row("x", &[], &[])
    }];
    let health = ensure(NEITHER, "x", &FakeHost::with(&[]));
    assert!(
        matches!(&health, Health::Unavailable(w) if w.contains("declares neither an install command nor a manual step")),
        "{health:?}"
    );
}
