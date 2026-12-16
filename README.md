# house-lib

The shared Rust library of the house tools (queue item LIB.1; owner rulings
OW.20/OW.22/OW.22b: "new private library for common tasks. keep GOH QA only"). The repo is
PUBLIC (owner ruling OW.93, "Make house-lib public"), so every consumer, its CI and the
Homebrew build of ztools fetch it as a plain git dependency with no credential.
It holds the code ztools, sys_updater and app_updates each carried as a tracked copy.
Gates, checkers and the TUI are QA and stay in `gates_of_heck` (OW.85: goh-tui stays there).

| module | what | came from |
|---|---|---|
| `selfheal` | probe, install with a stated reason, re-probe, degrade | all three, byte-identical |
| `rows` | brew, python3, Camoufox package + browser rows, pins, fetch script | ztools + app_updates `deps.rs` |
| `platform` | the house platform policy (+ `build.rs`, `platform.sh`) | ztools `install.sh`, sys_updater `platform.rs` + `scripts/build.sh`, app_updates `build.sh` |
| `expand` | the one reader of a leading `~` | sys_updater + app_updates, byte-identical |
| `spawn` | the one place a child process is built; terminal modes; a bare name spawned by its resolved absolute path (`command` on the process PATH, `Spawn` lazily on the child's own PATH and directory) | sys_updater `spawn.rs` (10cbd86) + app_updates `core::spawn` (d5caf15) |
| `which` | executable lookup with the search path as a seam; `resolve_in`, the stat walk a spawn uses | sys_updater `deps.rs` |
| `live` | the inline live table redrawn cleanly on a terminal resize: indicatif's `TermLike` draw target `ReflowTerm`, and the reflowing model terminal `VTerm` for render tests; until indicatif#871 ships | app_updates `board/reflow_term.rs` (AU.TUIRESIZE) |
| `voice` | the house's design voice: times, curves, colours and words from `voice.toml`, and the Swift package HouseVoice that draws them | new (EST.DESIGNVOICE) |

## Use

```toml
[dependencies]
house-lib = { git = "https://github.com/ztomer/house-lib", tag = "v0.4.3" }
```

A tag, never a branch or a path: a path dependency on a sibling checkout makes a clean
clone unbuildable (the release kit builds from `git archive HEAD`). The repo is public, so
cargo fetches it anonymously over HTTPS: no deploy key, no Actions secret, no credential
helper, in CI or in Homebrew's build environment.

## The voice: one file, two languages

`voice.toml` is the only place a time, a curve, a colour or a line of the house voice is
written. `cargo run --example voice_gen` writes both faces from it, and a test in each
language goes red when its face and the file disagree: `src/voice/values.rs` and
`swift/HouseVoice/Voice.generated.swift`. The faces are committed. So a cargo consumer gets no
new dependency and no build step, and a Swift app gets plain constants: a resource bundle
would stop an app that was put together by hand without it.

From Rust (words are for people, never for logs or JSON):

```rust
use house_lib::voice::{self, Place, colour_dark, flip};

let fall = flip::FALL_MS;
let green = colour_dark::DONE;
let words = voice::line(Place::Idle, 0, true).map(|line| line.with(13)); // All quiet. 13 closed today.
```

From Swift, macOS 14 or later, the same tag:

```swift
.package(url: "https://github.com/ztomer/house-lib", from: "0.4.3")  // product: HouseVoice

FlipNumber(done, of: total)         // 19/21 on one plate: the digits that changed turn, in either number
FillBar(done, of: total)            // the added part is green, then ink
DrawnCheck(done: isDone)            // half-filled circle, then a check
RingingPhone(needed: asks, reminders: reminders)
Confetti(small: closed, large: shipped)   // laid over the tile; clicks pass through
VoicedWords(Voice.line(for: .idle, counted: true)?.with(closed) ?? "idle")
row.voiceTrace(on: state)           // a tint that fades: what changed while you looked away
```

- A view takes a value and plays when that value changes; never when it first appears, and
  never again by itself. The next event cuts a motion short. Core Animation draws it, so
  the app does no work per frame, and 2 s after an event there are no layers left.
- `.environment(\.voiceMotion, .reduced)` or `.full` is the app's own setting; the default
  follows the system's. Reduced motion changes opacity only.
- `.environment(\.voicePalette, ...)` draws on a ground the app chose; the default follows
  the colour scheme.
- Keep one timer out of the views: the app raises `reminders` once, after
  `Voice.Ring.remindAfterMs`, while the request still waits.
- Spend words carefully: a word that repeats the picture or the number beside it goes. A count
  is `19/21`, its two numbers alike, never "19 of 21 done"; VoiceOver still hears the whole of it.
- Failures, money and permission requests stay plain: they have no voiced line, and
  `Voice.line(for:)` answers nil. A voiced line goes with `line.plain` as its tooltip and
  accessibility text where the plain words say more.
- `swift run VoiceProof pictures DIR` draws every view at rest, in motion and reduced, light,
  dark and grey, with no window; `swift run -c release VoiceProof cost` measures an event.

## Drift found when the copies were diffed (2026-11-07)

- `selfheal.rs`: identical in all three (217 lines). `selfheal_tests.rs`: identical in
  ztools and sys_updater; app_updates' differs only in rustfmt's `assert!` layout.
- `expand.rs`: byte-identical in sys_updater and app_updates.
- Camoufox rows: the pins agreed (0.5.9 / 158.0.1-beta.41) but the fetch script did NOT:
  ztools' still piped `printf 'y\n'` into the installer, which app_updates removed in
  `de40622` (the pinned build is a stable release and asks nothing; a typed `y` would wave
  through a prerelease pin nobody chose). The library takes app_updates' form, and adds a
  probe: the script exits non-zero, naming the change, when camoufox's PRIVATE
  `pkgman.webdl` stops taking `bar`/`progress_callback` (the private-API debt app_updates'
  ROADMAP 8.1 named).
- Platform policy: the accept set agreed in substance, the spellings did not.
  app_updates' `build.sh` accepted `arm64|aarch64|x86_64` and refused `amd64`;
  sys_updater accepted `amd64` and (in `platform.rs`) `macOS`; ztools' `install.sh`
  accepted `amd64` but not `macOS`. The library accepts every spelling of the three pairs
  (`Darwin|macOS`, `arm64|aarch64`, `x86_64|amd64`) and refuses everything else by the rule
  it hits.
- Spawn: two ports of one rule. **sys_updater's won** as the base: its three named modes
  (`Detached`, `OwnGroup`, `Handover`) are the superset -- sys_updater's sudo-ticket and
  handover steps cannot be expressed in app_updates' detached-only port, while that one
  mode is `Detached` here. From app_updates' port the library takes `enter()` (the
  trampoline-or-install decision every `main` makes, testable as `enter_with`) and the null
  stdin for a detached child, which sys_updater's lacked: a child that has left the
  terminal's session but still holds the terminal as fd 0 can read keystrokes meant for
  the tool, with no SIGTTIN to stop it.

## The platform policy, three forms of one decision

- `src/platform_policy.rs` -- `check(os, arch)`, pure. Tested in both directions over every
  spelling (`src/platform_tests.rs`).
- `build.rs` -- the same file, compiled into the build script: the library refuses to build
  for a target outside the set, so no consumer can either. Measured: `cargo check --target
  wasm32-unknown-unknown` fails with "house-lib refuses this target"; the two Linux musl
  targets build.
- `platform.sh` -- the shell form for a consumer's build/install script
  (`house_platform_check OS ARCH`). `platform_tests.rs` runs it in bash over the whole matrix
  and requires the Rust verdict AND the same reason text, so the two cannot drift. A
  consumer's script finds the file through cargo, never a sibling path:
  `cargo metadata --format-version 1 | jq -r '.packages[] | select(.name=="house-lib") |
  .manifest_path'`, then sources `platform.sh` beside it. The seam (its own `*_OS`/`*_ARCH`
  overrides) stays the consumer's.

## Gates

`tools/gate.sh --full` (the pre-push hook and CI): goh's `rust_gate.sh` (fmt, clippy
`-D warnings` with pedantic + nursery, both Linux targets, machete, no `#[allow]`/`#[expect]`,
coverage floor 95), goh's `swift_gate.sh` (swiftlint strict, a cold build without warnings,
the tests, coverage floor 95), `cargo audit` denying warnings/unmaintained/unsound/yanked (also in
`.cargo/audit.toml`; calibrated by adding `atty` and watching it go red), goh structural,
`cargo test`. `unsafe_code` is forbidden.

## Part 2 (what the next agent must do)

Status after part 1: the library is tagged `v0.1.0`. ztools' migration of `selfheal` and
the Camoufox rows is on ztools branch `lib1-house-lib` (commit `0187a6e`); ztools'
`install.sh` platform gate is still its own copy. Merge that branch, then for EACH of
ztools (only what the branch left), sys_updater, app_updates:

1. Add `house-lib = { git = "https://github.com/ztomer/house-lib", tag = "v0.4.3" }`.
2. Delete the copies and import the library's:
   - `selfheal.rs` + `selfheal_tests.rs` -> `house_lib::selfheal` (all three).
   - `expand.rs` (sys_updater `crates/sys_updater_lib/src/expand.rs`, app_updates
     `crates/core/src/config/expand.rs`) -> `house_lib::expand::{expand_home, OtherUsersHome}`.
   - `platform.rs` (sys_updater) -> `house_lib::platform::{check, current_from, current}`;
     its seam names stay `SYS_UPDATER_BUILD_OS`/`_ARCH`, passed to `current(os_var, arch_var)`.
   - shell gates (`ztools/install.sh`, `sys_updater/scripts/build.sh` +
     `scripts/install.sh`, `app_updates/build.sh`) -> source the library's `platform.sh` as
     above and call `house_platform_check`; keep each repo's seam variables and its
     `test_*_platform_gate.py`, whose expected messages change to the library's text.
   - spawn: sys_updater `spawn.rs` -> `house_lib::spawn` (same API, `Terminal` modes; its
     `__detach` usage text is now generic). app_updates `core::spawn::command(p)` ->
     `house_lib::spawn::command(p, Terminal::Detached)`, `enter()` unchanged;
     `core::spawn::find_on_path` -> `house_lib::which::find_on_path`. Each repo KEEPS its own
     class gate (`spawn_gate_tests.rs` / the scan in `spawn_tests.rs`), now naming
     `house_lib::spawn` as the one place, and its pty `tty_isolation` test.
   - `deps.rs` Camoufox rows (ztools, app_updates) -> `house_lib::rows::{BREW, PYTHON3,
     CAMOUFOX_PACKAGE, CAMOUFOX_BROWSER}` with `..row` struct update for `needed_for`;
     delete the local `CAMOUFOX_FETCH_PREFIX`/pins. app_updates' `deps_tests.rs` fetch tests
     move out (the library carries them). sys_updater has no Camoufox rows.
3. `tools/gate.sh --full` green, push through the hooks, release with the repo's own
   release script, install, and check the installed version.
4. Bump the tag here (`vX.Y.Z`) for any library change, and move each consumer's tag
   deliberately in its own commit.
