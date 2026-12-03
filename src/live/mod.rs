//! A resize-safe live region for indicatif (HL.LIVEREGION, from `app_updates`'
//! AU.TUIRESIZE): the one place a house tool's inline live table is redrawn.
//! A tool draws through indicatif and hands it a [`ReflowTerm`] as its
//! draw target (`ProgressDrawTarget::term_like_with_hz`); it never moves the
//! cursor itself. Carried here until an indicatif release redraws cleanly on
//! a resize (console-rs/indicatif#871 proposes this same design upstream).
//!
//! indicatif draws a frame by moving the cursor up by the row count of the
//! LAST frame, then writing every line padded with spaces to the full width
//! so the terminal's auto-wrap carries the cursor to the next row. Both halves
//! break on a resize: the terminal reflows what is already on screen, so every
//! padded row of the old width becomes two or more rows of the new one, the
//! upward move lands in the middle of the old frame, and the new frame is
//! drawn over the debris of the old one ("the text warps all around").
//!
//! This wrapper keeps the frame geometry knowable instead:
//! - a line is never padded; it ends where its text ends and the next line
//!   starts after an explicit `\r\n`, so a reflow only re-wraps real text;
//! - between frames the cursor is parked on the frame's TOP row: a reflow
//!   carries the cursor with the text it sits on, so the next frame starts
//!   at the right row however the terminal re-wrapped the rows below it (a
//!   row count computed from our own widths is short by one wherever the
//!   terminal draws a glyph wider than `unicode-width` says, as tmux does
//!   `…` and `↑`); only println lines leading a frame are stepped over, by
//!   the widths recorded for them; when the term is dropped the cursor goes
//!   to the row below a frame still on screen;
//! - auto-wrap is off while a frame is drawn (DECAWM, `ESC[?7l`, back on at
//!   the flush), so a line the terminal measures wider than we do (tmux
//!   draws `…` and `↑` two cells wide) is clipped at the edge instead of
//!   taking a second row the row count never saw;
//! - every frame erases from its top to the end of the screen before it is
//!   drawn, so a shorter frame or a narrower line leaves nothing behind; a
//!   clear (`MultiProgress::clear`, `suspend`) is that same erase.
//!
//! The parity of `write_str` calls (content, filler, content, filler, after a
//! `\r`) is indicatif 0.18's `DrawState::draw_to_term`; the render tests
//! (`render_tests.rs`) drive the real `MultiProgress` and `ProgressBar`
//! through it into [`vterm::VTerm`], the model terminal consumers test with.

use std::fmt::{self, Write as _};
use std::io::{self, Write};
use std::sync::{Arc, Mutex, PoisonError};

use indicatif::TermLike;

pub mod vterm;

#[cfg(test)]
mod render_tests;
#[cfg(test)]
mod tests;

const AUTOWRAP_OFF: &str = "\x1b[?7l";
const AUTOWRAP_ON: &str = "\x1b[?7h";
/// Erase from the cursor (column 0 of the frame's top row) to the end of
/// the screen WITHOUT an erase-below issued at that spot: when the frame's
/// top is the screen's top-left, tmux (`scroll-on-clear`, on by default)
/// takes that for a clear-screen and pushes the whole screen into the
/// scrollback, a copy of the board per redraw. So: erase this row, then
/// erase below from the next row, cursor saved and restored around it.
const ERASE_FRAME: &str = "\r\x1b[K\x1b7\x1b[B\x1b[J\x1b8";

/// `(rows, cols)` of the terminal right now.
pub type SizeFn = Arc<dyn Fn() -> (u16, u16) + Send + Sync>;

/// The terminal a live table draws to. See the module docs.
pub struct ReflowTerm {
    size: SizeFn,
    state: Mutex<State>,
}

struct State {
    out: Box<dyn Write + Send>,
    buf: String,
    /// Visible width of every line written in the current frame.
    frame: Vec<usize>,
    /// The width the current frame was drawn at.
    frame_cols: usize,
    /// A line was written; the next line (or the end of the frame) needs `\r\n`.
    pending_nl: bool,
    /// The next `write_str` is indicatif's padding for the line just written.
    expect_filler: bool,
    /// A frame was drawn since the last flush; the flush parks the cursor
    /// at its top.
    drawing: bool,
}

impl fmt::Debug for ReflowTerm {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("ReflowTerm").finish_non_exhaustive()
    }
}

/// Rows a line of `width` visible columns occupies on a `cols`-wide terminal.
#[must_use]
pub fn rows_of(width: usize, cols: usize) -> usize {
    width.div_ceil(cols.max(1)).max(1)
}

impl ReflowTerm {
    /// Draw to `out`, sizing by `size` (the seam the render test drives).
    #[must_use]
    pub fn new(out: Box<dyn Write + Send>, size: SizeFn) -> Self {
        Self {
            size,
            state: Mutex::new(State {
                out,
                buf: String::new(),
                frame: Vec::new(),
                frame_cols: 0,
                pending_nl: false,
                expect_filler: false,
                drawing: false,
            }),
        }
    }

    /// The real terminal: stderr, sized by stderr (80x24 when it cannot say).
    #[must_use]
    pub fn stderr() -> Self {
        Self::new(
            Box::new(io::stderr()),
            Arc::new(|| console::Term::stderr().size_checked().unwrap_or((24, 80))),
        )
    }

    fn cols(&self) -> usize {
        usize::from((self.size)().1).max(1)
    }

    fn state(&self) -> std::sync::MutexGuard<'_, State> {
        self.state.lock().unwrap_or_else(PoisonError::into_inner)
    }
}

impl State {
    fn emit_pending_newline(&mut self) {
        if self.pending_nl {
            self.buf.push_str("\r\n");
            self.pending_nl = false;
        }
    }

    /// Rows from the parked cursor (the top of the last frame) down to its
    /// first bar line, measured at `cols`. indicatif counts `bar_rows` rows
    /// at the width it drew, wrapping over-wide lines, and only bar lines:
    /// the println lines that lead a frame stay printed above the bars, so
    /// the cursor steps past them. On screen, auto-wrap was off: an
    /// over-wide line was clipped to one row of `frame_cols` cells, and
    /// those cells are what a reflow re-wraps at `cols`.
    fn rows_before_bars(&self, bar_rows: usize, cols: usize) -> usize {
        let mut counted = 0;
        let mut bars = 0;
        for &w in self.frame.iter().rev() {
            if counted >= bar_rows {
                break;
            }
            counted += rows_of(w, self.frame_cols);
            bars += 1;
        }
        self.frame[..self.frame.len() - bars]
            .iter()
            .map(|&w| rows_of(w.min(self.frame_cols), cols))
            .sum()
    }

    /// Rows the last frame takes now, from its top, measured at `cols`.
    fn frame_rows(&self, cols: usize) -> usize {
        self.frame
            .iter()
            .map(|&w| rows_of(w.min(self.frame_cols), cols))
            .sum()
    }
}

impl TermLike for ReflowTerm {
    fn width(&self) -> u16 {
        (self.size)().1
    }

    /// One row is kept for the cursor below the frame, so a frame as tall as
    /// the screen never scrolls its first row into the scrollback.
    fn height(&self) -> u16 {
        (self.size)().0.saturating_sub(1).max(1)
    }

    /// The start of a frame: `n` is indicatif's row count of the last frame
    /// minus one. Between frames the cursor is parked on the frame's top row
    /// (see [`Self::flush`]), and a terminal's reflow carries the cursor with
    /// the text it sits on, so the frame's top is found whatever the reflow
    /// did to the rows below it; only println lines leading the last frame
    /// are stepped over, down to its first bar.
    fn move_cursor_up(&self, n: usize) -> io::Result<()> {
        let cols = self.cols();
        let mut st = self.state();
        st.emit_pending_newline();
        let down = if st.frame.is_empty() {
            0
        } else {
            st.rows_before_bars(n + 1, cols)
        };
        if down > 0 {
            let _ = write!(st.buf, "\x1b[{down}B");
        }
        st.drawing = true;
        st.buf.push_str(AUTOWRAP_OFF);
        st.frame.clear();
        st.frame_cols = cols;
        st.expect_filler = false;
        Ok(())
    }

    /// indicatif moves down only to step through the rows of a frame it is
    /// clearing; the first [`Self::clear_line`] already erased all of them,
    /// and the old row count no longer matches the screen after a reflow, so
    /// the cursor stays at the top of the frame.
    fn move_cursor_down(&self, _n: usize) -> io::Result<()> {
        Ok(())
    }

    fn move_cursor_right(&self, n: usize) -> io::Result<()> {
        if n > 0 {
            let _ = write!(self.state().buf, "\x1b[{n}C");
        }
        Ok(())
    }

    fn move_cursor_left(&self, n: usize) -> io::Result<()> {
        if n > 0 {
            let _ = write!(self.state().buf, "\x1b[{n}D");
        }
        Ok(())
    }

    fn write_line(&self, s: &str) -> io::Result<()> {
        let mut st = self.state();
        st.emit_pending_newline();
        st.buf.push_str(s);
        st.buf.push_str("\r\n");
        st.expect_filler = false;
        Ok(())
    }

    fn write_str(&self, s: &str) -> io::Result<()> {
        let mut st = self.state();
        if s == "\r" {
            // Top of the frame: erase the old frame (and anything a reflow
            // pushed below it) before drawing the new one.
            st.buf.push_str(ERASE_FRAME);
            st.expect_filler = false;
        } else if st.expect_filler {
            st.pending_nl = true;
            st.expect_filler = false;
        } else {
            st.emit_pending_newline();
            st.buf.push_str(s);
            st.frame.push(console::measure_text_width(s));
            st.expect_filler = true;
        }
        Ok(())
    }

    /// indicatif clears a frame from its top row down; erasing to the end of
    /// the screen there clears the whole frame however it has reflowed.
    fn clear_line(&self) -> io::Result<()> {
        let mut st = self.state();
        st.emit_pending_newline();
        st.buf.push_str(ERASE_FRAME);
        st.frame.clear();
        Ok(())
    }

    /// End of a frame: the cursor goes back up to the frame's top row, one
    /// row per line (auto-wrap is still off, so no line took two), and
    /// waits there for the next frame.
    fn flush(&self) -> io::Result<()> {
        let mut st = self.state();
        st.emit_pending_newline();
        if std::mem::take(&mut st.drawing) && !st.frame.is_empty() {
            let up = st.frame.len();
            let _ = write!(st.buf, "\x1b[{up}A");
        }
        if !st.buf.is_empty() {
            st.buf.push_str(AUTOWRAP_ON);
        }
        let buf = std::mem::take(&mut st.buf);
        st.out.write_all(buf.as_bytes())?;
        st.out.flush()
    }
}

impl Drop for ReflowTerm {
    /// A frame left on screen keeps its rows: the cursor leaves its parking
    /// spot for the row below it, where later output starts.
    fn drop(&mut self) {
        let cols = self.cols();
        let mut st = self.state();
        let rows = st.frame_rows(cols);
        if rows > 0 {
            let _ = write!(st.buf, "\x1b[{rows}B\r");
            let buf = std::mem::take(&mut st.buf);
            let _ = st.out.write_all(buf.as_bytes());
            let _ = st.out.flush();
        }
    }
}
