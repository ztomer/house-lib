//! `voice.toml` in, the Rust and the Swift face out. Pure: text to text.

use std::fmt::Write as _;
use toml::{Table, Value};

pub const SOURCE: &str = "voice.toml";
pub const RUST: &str = "src/voice/values.rs";
pub const SWIFT: &str = "swift/HouseVoice/Voice.generated.swift";

type Outcome<T> = Result<T, String>;

/// One section: its path in the file (`colour.light`) and its values, in the file's order.
struct Section {
    path: String,
    entries: Vec<(String, Entry)>,
}

enum Entry {
    Number(f64),
    Colour(u32),
    Curve([f64; 4]),
}

struct Line {
    text: String,
    plain: String,
    places: Vec<String>,
}

struct Voice {
    sections: Vec<Section>,
    voiced: Vec<String>,
    plain: Vec<String>,
    lines: Vec<Line>,
}

/// Both generated files, as (path, text).
pub fn faces(source: &str) -> Outcome<[(&'static str, String); 2]> {
    let voice = read(source)?;
    Ok([(RUST, rust(&voice)), (SWIFT, swift(&voice))])
}

fn read(source: &str) -> Outcome<Voice> {
    let file: Table = source.parse().map_err(|e| format!("{SOURCE}: {e}"))?;
    let mut voice = Voice {
        sections: vec![],
        voiced: vec![],
        plain: vec![],
        lines: vec![],
    };
    for (name, value) in &file {
        match (name.as_str(), value) {
            ("place", Value::Table(places)) => {
                voice.voiced = strings(places.get("voiced"), "place.voiced")?;
                voice.plain = strings(places.get("plain"), "place.plain")?;
            }
            ("line", Value::Array(lines)) => {
                voice.lines = lines.iter().map(line).collect::<Outcome<_>>()?;
            }
            (_, Value::Table(table)) => sections(name, table, &mut voice.sections)?,
            _ => return Err(format!("{name}: a value outside any section")),
        }
    }
    if let Some(both) = voice.plain.iter().find(|p| voice.voiced.contains(p)) {
        return Err(format!("{both} is both a voiced and a plain place"));
    }
    for line in &voice.lines {
        if let Some(wrong) = line.places.iter().find(|p| !voice.voiced.contains(p)) {
            return Err(format!(
                "\"{}\" is offered for {wrong}, not a voiced place",
                line.text
            ));
        }
    }
    Ok(voice)
}

fn sections(path: &str, table: &Table, out: &mut Vec<Section>) -> Outcome<()> {
    let mut entries = vec![];
    for (key, value) in table {
        let at = format!("{path}.{key}");
        if let Value::Table(inner) = value {
            sections(&at, inner, out)?;
        } else {
            entries.push((
                key.clone(),
                entry(value).ok_or(format!("{at}: not a voice value"))?,
            ));
        }
    }
    if !entries.is_empty() {
        out.push(Section {
            path: path.to_owned(),
            entries,
        });
    }
    Ok(())
}

fn entry(value: &Value) -> Option<Entry> {
    match value {
        Value::String(hex) => colour(hex).map(Entry::Colour),
        Value::Array(points) => {
            let points: Option<Vec<f64>> = points.iter().map(number).collect();
            points?.try_into().ok().map(Entry::Curve)
        }
        other => number(other).map(Entry::Number),
    }
}

fn number(value: &Value) -> Option<f64> {
    match value {
        Value::Float(f) => Some(*f),
        Value::Integer(i) => i32::try_from(*i).ok().map(f64::from),
        _ => None,
    }
}

/// "#RRGGBB" or "#RRGGBBAA" as 0xRRGGBBAA.
fn colour(hex: &str) -> Option<u32> {
    let digits = hex.strip_prefix('#')?;
    match digits.len() {
        6 => u32::from_str_radix(digits, 16)
            .ok()
            .map(|rgb| (rgb << 8) | 0xFF),
        8 => u32::from_str_radix(digits, 16).ok(),
        _ => None,
    }
}

fn strings(value: Option<&Value>, at: &str) -> Outcome<Vec<String>> {
    let texts = value.and_then(Value::as_array).and_then(|list| {
        list.iter()
            .map(|v| v.as_str().map(str::to_owned))
            .collect::<Option<Vec<_>>>()
    });
    texts.ok_or(format!("{at}: want a list of strings"))
}

fn line(value: &Value) -> Outcome<Line> {
    let text = |key: &str| {
        value
            .get(key)
            .and_then(Value::as_str)
            .map(str::to_owned)
            .ok_or(format!("line: no {key}"))
    };
    Ok(Line {
        text: text("text")?,
        plain: text("plain")?,
        places: strings(value.get("places"), "line.places")?,
    })
}

fn rust(voice: &Voice) -> String {
    let mut out = String::from(
        "//! Generated from `voice.toml` by `cargo run --example voice_gen`. Change that file, not this one.\n\n\
         use super::{Curve, Line, Rgba, Value};\n",
    );
    for section in &voice.sections {
        let _ = write!(out, "\npub mod {} {{\n", section.path.replace('.', "_"));
        let kind = match section.entries.first() {
            Some((_, Entry::Colour(_))) => "    use super::Rgba;\n\n",
            Some((_, Entry::Curve(_))) => "    use super::Curve;\n\n",
            _ => "",
        };
        out.push_str(kind);
        for (key, value) in &section.entries {
            let (kind, value) = match value {
                Entry::Number(n) => ("f64", format!("{n:?}")),
                Entry::Colour(c) => (
                    "Rgba",
                    format!("Rgba(0x{:04X}_{:04X})", c >> 16, c & 0xFFFF),
                ),
                Entry::Curve(p) => ("Curve", format!("Curve({p:?})")),
            };
            let _ = writeln!(
                out,
                "    pub const {}: {kind} = {value};",
                key.to_uppercase()
            );
        }
        out.push_str("}\n");
    }
    out.push_str("\n/// Every value above under its path in the file.\n");
    out.push_str("pub const EVERY: &[(&str, Value)] = &[\n");
    for (path, key, value) in every(voice) {
        let kind = match value {
            Entry::Number(_) => "Number",
            Entry::Colour(_) => "Colour",
            Entry::Curve(_) => "Curve",
        };
        let name = format!("{}::{}", path.replace('.', "_"), key.to_uppercase());
        let pair = [
            format!("\"{path}.{key}\""),
            format!("Value::{kind}({name})"),
        ];
        let _ = writeln!(out, "    {},", fitted("(", &pair, ")", 4));
    }
    out.push_str(
        "];\n\n/// Where words appear.\n#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]\n",
    );
    out.push_str("pub enum Place {\n");
    for place in voice.voiced.iter().chain(&voice.plain) {
        let _ = writeln!(out, "    {},", pascal(place));
    }
    out.push_str("}\n\nimpl Place {\n");
    for (name, about, places) in [
        ("VOICED", "Where words may have character.", &voice.voiced),
        ("PLAIN", "Where words stay plain, always.", &voice.plain),
    ] {
        let places: Vec<_> = places
            .iter()
            .map(|p| format!("Self::{}", pascal(p)))
            .collect();
        let list = fitted("&[", &places, "]", 4);
        let _ = write!(
            out,
            "    /// {about}\n    pub const {name}: &[Self] = {list};\n"
        );
    }
    out.push_str("}\n\npub const LINES: &[Line] = &[\n");
    for line in &voice.lines {
        let places: Vec<_> = line
            .places
            .iter()
            .map(|p| format!("Place::{}", pascal(p)))
            .collect();
        let places = fitted("&[", &places, "]", 8);
        let _ = write!(
            out,
            "    Line {{\n        text: {:?},\n        plain: {:?},\n        places: {places},\n    }},\n",
            line.text, line.plain
        );
    }
    out.push_str("];\n");
    out
}

/// `items` on one line, or one a line past 60 columns: rustfmt's rule, so the file needs no skip.
fn fitted(open: &str, items: &[String], close: &str, indent: usize) -> String {
    let line = items.join(", ");
    if line.len() <= 60 {
        return format!("{open}{line}{close}");
    }
    let (inner, outer) = (" ".repeat(indent + 4), " ".repeat(indent));
    let lines = items.join(&format!(",\n{inner}"));
    format!("{open}\n{inner}{lines},\n{outer}{close}")
}

fn swift(voice: &Voice) -> String {
    let mut out = String::from(
        "// Generated from voice.toml by `cargo run --example voice_gen`. Change that file, not this one.\n\n\
         /// The design voice's values, by section.\npublic enum Voice {\n",
    );
    for section in &voice.sections {
        let _ = writeln!(out, "    public enum {} {{", pascal(&section.path));
        for (key, value) in &section.entries {
            let (kind, value) = match value {
                Entry::Number(n) => ("Double", format!("{n:?}")),
                Entry::Colour(c) => ("VoiceColor", format!("VoiceColor(0x{c:08X})")),
                Entry::Curve([a, b, c, d]) => (
                    "VoiceCurve",
                    format!("VoiceCurve({a:?}, {b:?}, {c:?}, {d:?})"),
                ),
            };
            let _ = writeln!(
                out,
                "        public static let {}: {kind} = {value}",
                camel(key)
            );
        }
        out.push_str("    }\n\n");
    }
    out.push_str("    /// Every value above under its path in the file.\n");
    out.push_str("    public static let every: [(path: String, value: VoiceValue)] = [\n");
    for (path, key, value) in every(voice) {
        let kind = match value {
            Entry::Number(_) => "number",
            Entry::Colour(_) => "color",
            Entry::Curve(_) => "curve",
        };
        let _ = writeln!(
            out,
            "        (\"{path}.{key}\", .{kind}({}.{})),",
            pascal(path),
            camel(key)
        );
    }
    out.push_str("    ]\n\n    public static let lines: [VoiceLine] = [\n");
    for line in &voice.lines {
        let places: Vec<_> = line
            .places
            .iter()
            .map(|p| format!(".{}", camel(p)))
            .collect();
        let _ = writeln!(
            out,
            "        VoiceLine(text: {:?}, plain: {:?}, places: [{}]),",
            line.text,
            line.plain,
            places.join(", ")
        );
    }
    out.push_str("    ]\n}\n\n/// Where words appear.\npublic enum VoicePlace: String, CaseIterable, Sendable {\n");
    for place in voice.voiced.iter().chain(&voice.plain) {
        let _ = writeln!(out, "    case {}", camel(place));
    }
    for (name, about, places) in [
        ("voiced", "Where words may have character.", &voice.voiced),
        ("plain", "Where words stay plain, always.", &voice.plain),
    ] {
        let places: Vec<_> = places.iter().map(|p| format!(".{}", camel(p))).collect();
        let _ = write!(
            out,
            "\n    /// {about}\n    public static let {name}: [VoicePlace] = [{}]\n",
            places.join(", ")
        );
    }
    out.push_str("}\n");
    out
}

fn every(voice: &Voice) -> impl Iterator<Item = (&str, &str, &Entry)> {
    voice.sections.iter().flat_map(|s| {
        s.entries
            .iter()
            .map(|(key, value)| (s.path.as_str(), key.as_str(), value))
    })
}

/// `colour.light` as `ColourLight`.
fn pascal(name: &str) -> String {
    name.split(['.', '_'])
        .map(|part| part[..1].to_uppercase() + &part[1..])
        .collect()
}

fn camel(name: &str) -> String {
    let pascal = pascal(name);
    pascal[..1].to_lowercase() + &pascal[1..]
}
