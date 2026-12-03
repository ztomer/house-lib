//! Render tests: the real indicatif, drawn through [`ReflowTerm`] into the
//! model terminal [`VTerm`], must show every row of the live table exactly
//! once, under the shell prompt, at every width the terminal is resized to.
//! Two shapes: one bar per row (`MultiProgress`, `app_updates`' board) and one
//! bar whose message is the whole multi-line table (`sys_updater`'s).

use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::{Arc, Mutex};

use indicatif::{MultiProgress, ProgressBar, ProgressDrawTarget, ProgressStyle};

use super::ReflowTerm;
use super::vterm::{Screen, VTerm};

const PROMPT: &str = "$ tool";
const ROWS: usize = 6;
const WIDTHS: [usize; 8] = [72, 45, 100, 50, 160, 60, 41, 70];

/// Row `i` of the table, fitted to `cols` (one column spare, as the tools do).
fn row(i: usize, cols: usize) -> String {
    format!("{i:02}  ApplicationWithAVeryLongName{i}  1.2.3.4  1.2.3.5  ↑ yes  queued")
        .chars()
        .take(cols - 1)
        .collect()
}

fn table(cols: usize) -> String {
    let mut lines = vec!["Task  Status  Result".to_owned()];
    lines.extend((0..ROWS).map(|i| row(i, cols)));
    lines.push("Status: 2/6 done".to_owned());
    lines.join("\n")
}

struct Rig {
    vt: Arc<Mutex<VTerm>>,
    cols: Arc<AtomicUsize>,
    lead: usize,
}

impl Rig {
    fn new(cols: usize, wide: &'static [char], prompt: bool) -> (Self, ProgressDrawTarget) {
        let mut screen = VTerm::new(cols, wide);
        if prompt {
            screen.feed(&format!("{PROMPT}\r\n"));
        }
        let vt = Arc::new(Mutex::new(screen));
        let width = Arc::new(AtomicUsize::new(cols));
        let size_w = Arc::clone(&width);
        let term = ReflowTerm::new(
            Box::new(Screen(Arc::clone(&vt))),
            Arc::new(move || {
                (
                    200,
                    u16::try_from(size_w.load(Ordering::SeqCst)).unwrap_or(80),
                )
            }),
        );
        // No rate limit: every update is drawn, so every assertion sees it.
        let target = ProgressDrawTarget::term_like(Box::new(term));
        let rig = Self {
            vt,
            cols: width,
            lead: usize::from(prompt),
        };
        (rig, target)
    }

    fn resize(&self, cols: usize) {
        self.vt.lock().expect("vt").resize(cols);
        self.cols.store(cols, Ordering::SeqCst);
    }

    fn screen(&self) -> Vec<String> {
        self.vt.lock().expect("vt").text()
    }

    /// The prompt, then the header, every row and the status line exactly
    /// once, in order, and nothing else.
    fn assert_rows_once(&self, cols: usize) {
        let screen = self.screen();
        let shown = screen.join("\n");
        let lead = self.lead;
        assert_eq!(screen.len(), lead + ROWS + 2, "{cols} cols: rows\n{shown}");
        if lead > 0 {
            assert_eq!(screen[0], PROMPT, "{cols} cols: the prompt\n{shown}");
        }
        assert!(screen[lead].starts_with("Task"), "{cols}: header\n{shown}");
        for i in 0..ROWS {
            assert!(
                screen[lead + i + 1].starts_with(&format!("{i:02}  Appl")),
                "{cols} cols: row {i}\n{shown}"
            );
        }
        assert!(
            screen[lead + ROWS + 1].starts_with("Status:"),
            "{cols} cols: status\n{shown}"
        );
    }
}

/// One bar holding the whole table, redrawn at 120 columns, then at every
/// width of a run of resizes, three redraws each.
fn one_bar_through(wide: &'static [char], prompt: bool) {
    let (rig, target) = Rig::new(120, wide, prompt);
    let bar = ProgressBar::with_draw_target(None, target);
    bar.set_style(ProgressStyle::with_template("{msg}").expect("template"));
    bar.set_message(table(120));
    rig.assert_rows_once(120);
    for cols in WIDTHS {
        rig.resize(cols);
        for _ in 0..3 {
            bar.set_message(table(cols));
            rig.assert_rows_once(cols);
        }
    }
    bar.finish_and_clear();
    let left = rig.screen();
    assert_eq!(
        left.len(),
        rig.lead,
        "a clear leaves only the prompt: {left:?}"
    );
}

#[test]
fn one_multi_line_bar_redraws_cleanly_at_every_size() {
    one_bar_through(&[], true);
}

#[test]
fn a_table_at_the_top_of_the_screen_leaves_no_copies_in_the_scrollback() {
    one_bar_through(&[], false);
}

#[test]
fn rows_a_terminal_measures_wider_never_take_a_second_row() {
    one_bar_through(&['…', '↑'], true);
}

#[test]
fn a_multi_progress_board_redraws_cleanly_at_every_size() {
    let (rig, target) = Rig::new(120, &[], true);
    let multi = MultiProgress::with_draw_target(target);
    let style = ProgressStyle::with_template("{msg}").expect("template");
    let add = |msg: String| {
        let bar = multi.add(ProgressBar::hidden());
        bar.set_style(style.clone());
        bar.set_message(msg);
        bar
    };
    let header = add("Task  Status  Result".to_owned());
    let bars: Vec<ProgressBar> = (0..ROWS).map(|i| add(row(i, 120))).collect();
    let status = add("Status: 2/6 done".to_owned());
    rig.assert_rows_once(120);
    for cols in WIDTHS {
        rig.resize(cols);
        for (i, bar) in bars.iter().enumerate() {
            bar.set_message(row(i, cols));
        }
        status.set_message("Status: 3/6 done");
        rig.assert_rows_once(cols);
    }
    header.finish();
}

/// A table left on screen when its term is dropped after the terminal
/// narrowed: later output starts below every row it now takes, not inside it.
#[test]
fn a_dropped_term_leaves_the_cursor_below_the_reflowed_table() {
    let (rig, target) = Rig::new(120, &[], true);
    let bar = ProgressBar::with_draw_target(None, target);
    bar.set_style(ProgressStyle::with_template("{msg}").expect("template"));
    bar.set_message(table(120));
    bar.finish();
    rig.resize(40);
    drop(bar);
    rig.vt.lock().expect("vt").feed("$ next\r\n");
    let screen = rig.screen();
    assert_eq!(
        screen.last().map(String::as_str),
        Some("$ next"),
        "{screen:?}"
    );
    let rows = screen.iter().filter(|l| l.starts_with("00  Appl")).count();
    assert_eq!(rows, 1, "the first row once: {screen:?}");
}

/// The model pane against tmux 3.8, measured: a 40-row pane at 120 columns,
/// a prompt and six 106-column lines, the cursor on the first of them;
/// narrowed to 70, each line takes two rows, tmux pushes the six rows it
/// added off the top, and the cursor, its row gone, is at the top-left with
/// the tail of the third line on the top row.
#[test]
fn the_model_pane_narrows_as_tmux_does() {
    let lines: Vec<String> = (0..6)
        .map(|i| format!("line{i} {}", "x".repeat(100)))
        .collect();
    let feed = |pre: usize| {
        let mut vt = VTerm::with_height(120, 40, &[]);
        for i in 0..pre {
            vt.feed(&format!("pre{i}\r\n"));
        }
        vt.feed("$ prompt\r\n\x1b[?7l");
        for l in &lines {
            vt.feed(&format!("{l}\r\n"));
        }
        vt.feed("\x1b[6A\x1b[?7h");
        vt.resize(70);
        vt
    };
    let mut fresh = feed(0);
    assert_eq!(fresh.visible()[0], "x".repeat(36), "the top row");
    assert_eq!(fresh.text()[0], "$ prompt", "the rows pushed off are kept");
    fresh.feed("@");
    assert!(
        fresh.visible()[0].starts_with('@'),
        "the cursor at the top-left"
    );
    // Thirty lines above: the cursor's row survives, six rows higher (tmux:
    // row 31 before, 25 after).
    let mut deep = feed(30);
    deep.feed("@");
    assert_eq!(deep.visible()[25], format!("@{}", &lines[0][1..70]));
}

/// A table under earlier output in a 40-row pane: narrowed, the pane scrolls
/// as tmux does, and the table is still on screen once, with no copy of it
/// left in the scrollback either.
#[test]
fn a_table_under_output_leaves_no_debris_in_a_tmux_pane() {
    let mut screen = VTerm::with_height(120, 40, &[]);
    for i in 0..25 {
        screen.feed(&format!("output {i}\r\n"));
    }
    let vt = Arc::new(Mutex::new(screen));
    let width = Arc::new(AtomicUsize::new(120));
    let size_w = Arc::clone(&width);
    let term = ReflowTerm::new(
        Box::new(Screen(Arc::clone(&vt))),
        Arc::new(move || {
            (
                40,
                u16::try_from(size_w.load(Ordering::SeqCst)).unwrap_or(80),
            )
        }),
    );
    let bar = ProgressBar::with_draw_target(None, ProgressDrawTarget::term_like(Box::new(term)));
    bar.set_style(ProgressStyle::with_template("{msg}").expect("template"));
    bar.set_message(table(120));
    for cols in [72, 45, 100, 50] {
        vt.lock().expect("vt").resize(cols);
        width.store(cols, Ordering::SeqCst);
        bar.set_message(table(cols));
        let all = vt.lock().expect("vt").text();
        let headers = all.iter().filter(|l| l.starts_with("Task")).count();
        let first = all.iter().filter(|l| l.starts_with("00  Appl")).count();
        assert_eq!((headers, first), (1, 1), "{cols} cols:\n{}", all.join("\n"));
        assert_eq!(all[0], "output 0", "{cols} cols: the output above survives");
    }
}

/// The same table at the very top of a fresh pane: tmux itself pushes the
/// rows a narrowing adds off the top, part of the old frame with them, where
/// no program can reach them; the pane still shows the table once.
#[test]
fn a_table_at_the_top_of_a_tmux_pane_shows_once_on_screen() {
    let vt = Arc::new(Mutex::new(VTerm::with_height(120, 40, &[])));
    let width = Arc::new(AtomicUsize::new(120));
    let size_w = Arc::clone(&width);
    let term = ReflowTerm::new(
        Box::new(Screen(Arc::clone(&vt))),
        Arc::new(move || {
            (
                40,
                u16::try_from(size_w.load(Ordering::SeqCst)).unwrap_or(80),
            )
        }),
    );
    let bar = ProgressBar::with_draw_target(None, ProgressDrawTarget::term_like(Box::new(term)));
    bar.set_style(ProgressStyle::with_template("{msg}").expect("template"));
    bar.set_message(table(120));
    for cols in [45, 41] {
        vt.lock().expect("vt").resize(cols);
        width.store(cols, Ordering::SeqCst);
        bar.set_message(table(cols));
        let mut want = vec!["Task  Status  Result".to_owned()];
        want.extend((0..ROWS).map(|i| row(i, cols).trim_end().to_owned()));
        want.push("Status: 2/6 done".to_owned());
        assert_eq!(vt.lock().expect("vt").visible(), want, "{cols} cols");
    }
}
