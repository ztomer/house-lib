//! A model terminal for render tests of a live region (HL.LIVEREGION).
//!
//! [`VTerm`] is a screen that REFLOWS soft-wrapped text on a resize the way
//! iTerm2, Terminal.app, Ghostty, kitty and tmux do, carrying the cursor with
//! the text it sits on. It reads the escapes a live region uses (cursor
//! moves, erase line and below, DECAWM, DECSC/DECRC) and models tmux's
//! `scroll-on-clear` and glyphs a terminal draws two cells wide where
//! `unicode-width` says one. A consumer's render test draws its real live
//! table through [`super::ReflowTerm`] into a [`Screen`] and asserts on
//! [`VTerm::text`] at every width it resizes to.

use std::io::{self, Write};
use std::sync::{Arc, Mutex};

/// A terminal screen that reflows soft-wrapped text on a resize. Unbounded
/// ([`VTerm::new`]) it keeps every row on screen; given a height
/// ([`VTerm::with_height`]) it is a pane of that many rows the way tmux 3.8
/// keeps one: a line fed on the last row scrolls the top row into the
/// scrollback, and a reflow that adds rows pushes the excess off the TOP
/// (blank rows below stay), so a cursor on a row pushed off lands at the
/// top-left (measured in tmux 3.8, HL.LIVEREGION).
pub struct VTerm {
    cols: usize,
    /// Rows on screen; `usize::MAX`: unbounded.
    height: usize,
    rows: Vec<Vec<char>>,
    /// `wrapped[r]`: row `r` continues on row `r + 1` (an auto-wrap).
    wrapped: Vec<bool>,
    row: usize,
    col: usize,
    /// The cursor sits past the last column; the next glyph wraps first.
    pending_wrap: bool,
    /// DECAWM: off, a glyph past the edge overwrites the last cell.
    autowrap: bool,
    /// tmux's `scroll-on-clear`: an erase-below at the top-left pushes the
    /// whole screen into the scrollback first.
    scroll_on_clear: bool,
    /// Rows pushed into the scrollback.
    history: Vec<Vec<char>>,
    /// DECSC: the saved cursor.
    saved: (usize, usize),
    /// Glyphs this terminal draws two cells wide where `unicode-width`
    /// says one (tmux on macOS: `…`, `↑`); the second cell is `\0`.
    wide: &'static [char],
}

impl VTerm {
    #[must_use]
    pub fn new(cols: usize, wide: &'static [char]) -> Self {
        Self {
            cols,
            height: usize::MAX,
            rows: vec![Vec::new()],
            wrapped: vec![false],
            row: 0,
            col: 0,
            pending_wrap: false,
            autowrap: true,
            scroll_on_clear: true,
            history: Vec::new(),
            saved: (0, 0),
            wide,
        }
    }

    /// A pane `height` rows tall (see the type's docs).
    #[must_use]
    pub fn with_height(cols: usize, height: usize, wide: &'static [char]) -> Self {
        Self {
            height: height.max(1),
            ..Self::new(cols, wide)
        }
    }

    /// Push rows past the pane's height off its top into the scrollback; a
    /// cursor on a pushed row goes to the top-left, as tmux puts it.
    fn scroll_off(&mut self) {
        while self.rows.len() > self.height {
            self.history.push(self.rows.remove(0));
            self.wrapped.remove(0);
            if self.row == 0 {
                self.col = 0;
                self.pending_wrap = false;
            } else {
                self.row -= 1;
            }
            self.saved.0 = self.saved.0.saturating_sub(1);
        }
    }

    fn wrap(&mut self) {
        self.wrapped[self.row] = true;
        self.row += 1;
        self.ensure_row(self.row);
        self.scroll_off();
        self.col = 0;
        self.pending_wrap = false;
    }

    fn ensure_row(&mut self, r: usize) {
        while self.rows.len() <= r {
            self.rows.push(Vec::new());
            self.wrapped.push(false);
        }
    }

    fn put(&mut self, ch: char) {
        let w = if self.wide.contains(&ch) { 2 } else { 1 };
        if self.pending_wrap {
            self.wrap();
        }
        if self.col + w > self.cols {
            if self.autowrap {
                self.wrap();
            } else {
                self.col = self.cols - w;
            }
        }
        let line = &mut self.rows[self.row];
        let cells = if w == 2 { vec![ch, '\0'] } else { vec![ch] };
        for (k, cell) in cells.into_iter().enumerate() {
            let at = self.col + k;
            while line.len() < at {
                line.push(' ');
            }
            if at < line.len() {
                line[at] = cell;
            } else {
                line.push(cell);
            }
        }
        self.col += w;
        if self.col >= self.cols {
            self.col = self.cols;
            self.pending_wrap = self.autowrap;
        }
    }

    fn csi(&mut self, params: &str, fin: char) {
        let n: usize = params.parse().unwrap_or(0);
        let step = n.max(1);
        match fin {
            'A' => {
                self.row = self.row.saturating_sub(step);
                self.pending_wrap = false;
                self.col = self.col.min(self.cols - 1);
            }
            'B' => {
                self.row = (self.row + step).min(self.height - 1);
                self.ensure_row(self.row);
                self.pending_wrap = false;
            }
            'C' => self.col = (self.col + step).min(self.cols - 1),
            'D' => self.col = self.col.saturating_sub(step),
            'J' if self.scroll_on_clear && self.row == 0 && self.col == 0 => {
                self.history.append(&mut self.rows);
                self.rows.push(Vec::new());
                self.wrapped = vec![false];
            }
            'J' => {
                self.rows[self.row].truncate(self.col);
                self.wrapped[self.row] = false;
                self.rows.truncate(self.row + 1);
                self.wrapped.truncate(self.row + 1);
            }
            'l' | 'h' if params == "?7" => self.autowrap = fin == 'h',
            'K' if n == 2 => self.rows[self.row].clear(),
            'K' => {
                self.rows[self.row].truncate(self.col);
                self.wrapped[self.row] = false;
            }
            _ => {} // SGR colours and the rest change no cell
        }
    }

    pub fn feed(&mut self, s: &str) {
        let mut chars = s.chars().peekable();
        while let Some(ch) = chars.next() {
            match ch {
                '\r' => {
                    self.col = 0;
                    self.pending_wrap = false;
                }
                '\n' => {
                    self.row += 1;
                    self.ensure_row(self.row);
                    self.scroll_off();
                    self.pending_wrap = false;
                }
                '\x1b' if chars.peek() == Some(&'7') => {
                    chars.next();
                    self.saved = (self.row, self.col);
                }
                '\x1b' if chars.peek() == Some(&'8') => {
                    chars.next();
                    (self.row, self.col) = self.saved;
                    self.pending_wrap = false;
                }
                '\x1b' => {
                    if chars.peek() == Some(&'[') {
                        chars.next();
                        let mut params = String::new();
                        while let Some(&c) = chars.peek() {
                            chars.next();
                            if c.is_ascii_alphabetic() {
                                self.csi(&params, c);
                                break;
                            }
                            params.push(c);
                        }
                    }
                }
                c if c.is_control() => {}
                c => self.put(c),
            }
        }
    }

    /// Re-wrap every logical line at `cols`, carrying the cursor with it.
    pub fn resize(&mut self, cols: usize) {
        if self.height != usize::MAX {
            // The pane's blank rows below the text are rows too: a reflow
            // keeps them and pushes the rows it adds off the top.
            self.ensure_row(self.height - 1);
        }
        let mut logical: Vec<Vec<char>> = Vec::new();
        let mut cursor = (0, 0);
        let mut current: Vec<char> = Vec::new();
        for (r, row) in self.rows.iter().enumerate() {
            if r == self.row {
                cursor = (logical.len(), current.len() + self.col);
            }
            current.extend(row);
            if !self.wrapped[r] {
                logical.push(std::mem::take(&mut current));
            }
        }
        if !current.is_empty() {
            logical.push(current);
        }
        self.cols = cols;
        self.rows.clear();
        self.wrapped.clear();
        for (i, line) in logical.iter().enumerate() {
            let start = self.rows.len();
            let chunks: Vec<Vec<char>> = if line.is_empty() {
                vec![Vec::new()]
            } else {
                line.chunks(cols).map(<[char]>::to_vec).collect()
            };
            let count = chunks.len();
            for (k, chunk) in chunks.into_iter().enumerate() {
                self.rows.push(chunk);
                self.wrapped.push(k + 1 < count);
            }
            if i == cursor.0 {
                let off = cursor.1;
                if off > 0 && off % cols == 0 && off >= line.len() {
                    self.row = start + off / cols - 1;
                    self.col = cols;
                    self.pending_wrap = true;
                } else {
                    self.row = start + off / cols;
                    self.col = off % cols;
                    self.pending_wrap = false;
                    self.ensure_row(self.row);
                }
            }
        }
        if self.rows.is_empty() {
            self.rows.push(Vec::new());
            self.wrapped.push(false);
        }
        self.scroll_off();
    }

    /// The pane alone, without the scrollback, trimmed as [`Self::text`].
    #[must_use]
    pub fn visible(&self) -> Vec<String> {
        Self::trimmed(self.rows.iter())
    }

    /// The scrollback then the screen, one string per row, trailing blanks
    /// and rows trimmed.
    #[must_use]
    pub fn text(&self) -> Vec<String> {
        Self::trimmed(self.history.iter().chain(&self.rows))
    }

    fn trimmed<'a>(rows: impl Iterator<Item = &'a Vec<char>>) -> Vec<String> {
        let mut out: Vec<String> = rows
            .map(|r| {
                r.iter()
                    .filter(|&&c| c != '\0')
                    .collect::<String>()
                    .trim_end()
                    .to_owned()
            })
            .collect();
        while out.last().is_some_and(String::is_empty) {
            out.pop();
        }
        out
    }
}

/// A writer into a shared [`VTerm`]: what a [`super::ReflowTerm`] under test
/// flushes into.
pub struct Screen(pub Arc<Mutex<VTerm>>);

impl Write for Screen {
    fn write(&mut self, buf: &[u8]) -> io::Result<usize> {
        let s = String::from_utf8_lossy(buf).into_owned();
        self.0
            .lock()
            .map_err(|_| io::Error::other("poisoned"))?
            .feed(&s);
        Ok(buf.len())
    }

    fn flush(&mut self) -> io::Result<()> {
        Ok(())
    }
}
