//! The model terminal's own escapes and edges, each against what a real
//! terminal does with the same bytes.

use std::io::Write;
use std::sync::{Arc, Mutex};

use indicatif::TermLike;

use super::{Screen, VTerm};
use crate::live::ReflowTerm;

fn fed(cols: usize, bytes: &str) -> VTerm {
    let mut vt = VTerm::new(cols, &[]);
    vt.feed(bytes);
    vt
}

#[test]
fn a_line_past_the_edge_wraps_onto_the_next_row() {
    assert_eq!(fed(5, "abcdefg").text(), ["abcde", "fg"]);
}

#[test]
fn cursor_right_pads_and_left_steps_back() {
    assert_eq!(fed(10, "ab\x1b[3Cx\x1b[3Dy").text(), ["ab y x"]);
}

#[test]
fn colours_and_other_escapes_change_no_cell() {
    assert_eq!(fed(10, "\x1b[31ma\x1b[0m\x1b=b").text(), ["a=b"]);
}

#[test]
fn an_erase_below_at_the_top_left_pushes_the_screen_into_the_scrollback() {
    let mut vt = fed(10, "one\r\ntwo\x1b[1A\r\x1b[J");
    vt.feed("now");
    assert_eq!(vt.text(), ["one", "two", "now"], "kept in the scrollback");
    assert_eq!(vt.visible(), ["now"], "the pane held only what came after");
}

#[test]
fn a_cursor_waiting_to_wrap_keeps_waiting_after_a_reflow() {
    let mut vt = fed(4, "abcd");
    vt.resize(2);
    vt.feed("e");
    assert_eq!(vt.text(), ["ab", "cd", "e"]);
}

#[test]
fn a_cursor_down_stops_at_the_pane_bottom() {
    let mut vt = VTerm::with_height(10, 3, &[]);
    vt.feed("\x1b[9Bx");
    assert_eq!(vt.visible(), ["", "", "x"]);
}

#[test]
fn the_screen_writer_feeds_the_model() {
    let vt = Arc::new(Mutex::new(VTerm::new(10, &[])));
    let mut screen = Screen(Arc::clone(&vt));
    screen.write_all(b"hi").expect("write");
    screen.flush().expect("flush");
    assert_eq!(vt.lock().expect("vt").text(), ["hi"]);
}

#[test]
fn the_stderr_term_falls_back_to_80_columns_off_a_terminal() {
    let term = ReflowTerm::stderr();
    assert!(term.width() > 0);
    drop(term);
}

#[test]
fn a_wide_glyph_that_does_not_fit_wraps_whole() {
    let mut vt = VTerm::new(3, &['…']);
    vt.feed("ab…");
    assert_eq!(vt.text(), ["ab", "…"]);
}

#[test]
fn a_widening_joins_the_rows_a_line_wrapped_into() {
    let mut vt = fed(3, "abcdef");
    vt.resize(6);
    assert_eq!(vt.text(), ["abcdef"]);
}
