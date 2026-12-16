//! The Rust face says what `voice.toml` says, and the words keep their places.

use super::{EVERY, LINES, Line, Place, Rgba, Value, line, lines};
use std::{collections::BTreeMap, fs, path::Path};
use toml::{Table, Value as Toml};

#[path = "../../examples/voice_gen/render.rs"]
mod render;

const SOURCE: &str = include_str!("../../voice.toml");

/// The file's values by path, read here without the generator.
fn file_values() -> BTreeMap<String, Toml> {
    let mut out = BTreeMap::new();
    let mut open: Vec<(String, Toml)> =
        vec![(String::new(), SOURCE.parse::<Table>().unwrap().into())];
    while let Some((path, value)) = open.pop() {
        match value {
            Toml::Table(table) => open.extend(table.into_iter().map(|(key, value)| {
                (
                    if path.is_empty() {
                        key
                    } else {
                        format!("{path}.{key}")
                    },
                    value,
                )
            })),
            value if path.starts_with("place.") || path == "line" => drop(value),
            value => drop(out.insert(path, value)),
        }
    }
    out
}

fn same(ours: Value, file: &Toml) -> bool {
    let number = |v: &Toml| {
        v.as_float()
            .or_else(|| v.as_integer()?.to_string().parse().ok())
    };
    match ours {
        Value::Number(n) => number(file).is_some_and(|f| f.to_bits() == n.to_bits()),
        Value::Colour(c) => file.as_str().is_some_and(|hex| {
            let css = c.css();
            css == hex || css.strip_suffix("FF") == Some(hex)
        }),
        Value::Curve(curve) => file.as_array().is_some_and(|points| {
            let points: Vec<_> = points.iter().filter_map(number).collect();
            points == curve.0
        }),
    }
}

#[test]
fn every_rust_value_is_the_files() {
    let file = file_values();
    let wrong: Vec<_> = EVERY
        .iter()
        .filter(|(path, ours)| !file.get(*path).is_some_and(|theirs| same(*ours, theirs)))
        .collect();
    assert!(wrong.is_empty(), "differ from voice.toml: {wrong:?}");
    assert_eq!(
        EVERY.len(),
        file.len(),
        "a value of voice.toml has no Rust constant"
    );
}

#[test]
fn both_committed_faces_are_what_the_file_renders() {
    for (path, want) in render::faces(SOURCE).unwrap() {
        let have = fs::read_to_string(Path::new(env!("CARGO_MANIFEST_DIR")).join(path)).unwrap();
        assert!(
            have == want,
            "{path} is stale: run `cargo run --example voice_gen`"
        );
    }
}

#[test]
fn no_words_are_offered_for_a_failure_money_or_a_permission() {
    let refused = [Place::Failure, Place::Money, Place::Permission];
    assert_eq!(Place::PLAIN, refused);
    for place in refused {
        assert_eq!(lines(place).count(), 0, "{place:?}");
        assert_eq!(line(place, 0, false), None, "{place:?}");
        assert_eq!(line(place, 0, true), None, "{place:?}");
    }
    for place in Place::VOICED {
        assert!(lines(*place).count() > 0, "{place:?} has no words");
    }
}

#[test]
fn the_generator_refuses_words_at_a_plain_place() {
    let joke = format!(
        "{SOURCE}\n[[line]]\ntext = \"oops\"\nplain = \"failed\"\nplaces = [\"failure\"]\n"
    );
    let refusal = render::faces(&joke).unwrap_err();
    assert!(refusal.contains("offered for failure"), "{refusal}");
    let both = SOURCE.replace("plain = [\"failure\"", "plain = [\"done\", \"failure\"");
    assert!(
        render::faces(&both)
            .unwrap_err()
            .contains("both a voiced and a plain place")
    );
}

#[test]
fn the_generator_names_what_it_cannot_read() {
    for (bad, names) in [
        ("loose = 1", "loose: a value outside any section"),
        ("[a]\nb = true", "a.b: not a voice value"),
        ("[a]\nb = \"#12\"", "a.b: not a voice value"),
        (
            "[place]\nvoiced = [1]",
            "place.voiced: want a list of strings",
        ),
        ("[[line]]\nplain = \"x\"", "line: no text"),
        ("[a", "voice.toml: "),
    ] {
        let refusal = render::faces(bad).unwrap_err();
        assert!(refusal.contains(names), "{bad:?} gave {refusal:?}");
    }
}

#[test]
fn a_line_is_picked_by_the_event_and_wraps() {
    let first = line(Place::Done, 0, false).map(|l| l.text);
    assert_eq!(first, Some("all baked"));
    let count = lines(Place::Done).count();
    assert_eq!(line(Place::Done, count, false).map(|l| l.text), first);
    let counted = line(Place::Idle, 0, true).unwrap();
    assert_eq!(counted.with(13), "All quiet. 13 closed today.");
    assert!(
        LINES
            .iter()
            .all(|l: &Line| l.counted() == l.plain.contains("{n}"))
    );
}

#[test]
fn values_read_as_css() {
    assert_eq!(super::curve::ARRIVE.css(), "cubic-bezier(0.2, 0.8, 0.2, 1)");
    assert_eq!(Rgba(0x0102_03FF).channels(), [1, 2, 3, 255]);
    assert_eq!(super::colour_light::DONE.css(), "#1B7F36FF");
}

/// The longest chain of each motion, from the values alone: no motion outlives the voice's limit.
#[test]
fn no_motion_outlives_the_limit() {
    use super::{burst, check, fill, flip, motion, ring, trace, words};
    let rings = ring::RINGS * ring::SWING_MS + (ring::RINGS - 1.0) * ring::PAUSE_MS;
    for (name, ms) in [
        ("trace", trace::FADE_MS),
        (
            "flip",
            flip::FALL_MS + flip::RISE_MS + 9.0 * flip::STAGGER_MS,
        ),
        ("fill", fill::GROW_MS + fill::FRESH_MS),
        (
            "check",
            check::LEAVE_MS.max(check::START_MS + check::DRAW_MS),
        ),
        ("ring", ring::ARRIVE_MS + rings),
        ("answer", ring::ANSWER_MS + ring::LEAVE_MS),
        ("small burst", burst::SMALL_MS.max(burst::SMALL_MARK_MS)),
        ("large burst", burst::LARGE_MS.max(burst::LARGE_MARK_MS)),
        ("words", words::LEAVE_MS + words::ARRIVE_MS),
    ] {
        assert!(ms <= motion::STILL_BY_MS, "{name} plays for {ms} ms");
    }
}

/// WCAG 2 relative luminance.
fn luminance(colour: Rgba) -> f64 {
    let [r, g, b, _] = colour.channels().map(|c| {
        let c = f64::from(c) / 255.0;
        if c <= 0.04045 {
            c / 12.92
        } else {
            ((c + 0.055) / 1.055).powf(2.4)
        }
    });
    0.2126 * r + 0.7152 * g + 0.0722 * b
}

#[test]
fn every_text_colour_reads_on_its_ground() {
    for scheme in ["light", "dark"] {
        let role = |name: &str| {
            let path = format!("colour.{scheme}.{name}");
            match EVERY.iter().find(|(p, _)| *p == path) {
                Some((_, Value::Colour(c))) => luminance(*c),
                other => panic!("{path}: {other:?}"),
            }
        };
        let ground = role("ground") + 0.05;
        for name in ["ink", "ink_soft", "done", "wait", "failed", "warm", "cool"] {
            let ink = role(name) + 0.05;
            let ratio = ink.max(ground) / ink.min(ground);
            assert!(
                ratio >= 4.5,
                "{scheme} {name} on its ground is {ratio:.2}:1"
            );
        }
    }
}
