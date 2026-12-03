//! Unit tests of [`super::ReflowTerm`]: the bytes each call queues.

use std::io::{self, Write};
use std::sync::{Arc, Mutex};

use indicatif::TermLike;

use super::{ReflowTerm, rows_of};

/// Bytes the term flushed, shared with the test.
#[derive(Clone, Default)]
struct Out(Arc<Mutex<Vec<u8>>>);

impl Write for Out {
    fn write(&mut self, buf: &[u8]) -> io::Result<usize> {
        self.0.lock().expect("out").extend_from_slice(buf);
        Ok(buf.len())
    }
    fn flush(&mut self) -> io::Result<()> {
        Ok(())
    }
}

fn term() -> (ReflowTerm, Out) {
    let out = Out::default();
    let t = ReflowTerm::new(Box::new(out.clone()), Arc::new(|| (24, 80)));
    (t, out)
}

fn flushed(t: &ReflowTerm, out: &Out) -> String {
    t.flush().expect("flush");
    String::from_utf8(std::mem::take(&mut *out.0.lock().expect("out"))).expect("utf8")
}

#[test]
fn horizontal_moves_and_whole_lines_pass_through() {
    let (t, out) = term();
    t.move_cursor_right(3).expect("right");
    t.move_cursor_right(0).expect("right 0");
    t.move_cursor_left(2).expect("left");
    t.move_cursor_left(0).expect("left 0");
    t.write_line("hello").expect("line");
    assert_eq!(flushed(&t, &out), "\x1b[3C\x1b[2Dhello\r\n\x1b[?7h");
}

/// One frame as indicatif 0.18 draws it: content and filler per line.
fn draw(t: &ReflowTerm, up: usize, lines: &[&str]) {
    t.move_cursor_up(up).expect("up");
    t.write_str("\r").expect("cr");
    for l in lines {
        t.write_str(l).expect("line");
        t.write_str("  ").expect("filler");
    }
}

#[test]
fn the_cursor_parks_on_the_frame_top_and_steps_over_printed_lines() {
    let (t, out) = term();
    draw(&t, 0, &["printed", "bar"]);
    let first = flushed(&t, &out);
    assert!(
        first.ends_with("bar\r\n\x1b[2A\x1b[?7h"),
        "parked on the top row: {first:?}"
    );
    // indicatif counts one bar row; the printed line above it stays.
    draw(&t, 0, &["bar"]);
    let second = flushed(&t, &out);
    assert!(
        second.starts_with("\x1b[1B\x1b[?7l"),
        "stepped over the printed line: {second:?}"
    );
    drop(t);
    assert_eq!(
        String::from_utf8(out.0.lock().expect("out").clone()).expect("utf8"),
        "\x1b[1B\r",
        "a frame left on screen: the cursor goes below it"
    );
}

#[test]
fn a_flush_with_nothing_drawn_writes_nothing() {
    let (t, out) = term();
    assert_eq!(flushed(&t, &out), "");
}

#[test]
fn it_reports_the_size_and_debugs_without_its_state() {
    let (t, _) = term();
    assert_eq!((t.width(), t.height()), (80, 23));
    assert_eq!(format!("{t:?}"), "ReflowTerm { .. }");
}

#[test]
fn rows_of_counts_wrapped_rows() {
    assert_eq!(rows_of(0, 80), 1, "an empty line still takes a row");
    assert_eq!(rows_of(80, 80), 1);
    assert_eq!(rows_of(81, 80), 2);
    assert_eq!(rows_of(100, 40), 3);
    assert_eq!(rows_of(5, 0), 5, "a zero width counts as one column");
}
