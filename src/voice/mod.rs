//! The design voice: how long things move, on which curve, in which colour, and which words may
//! have character. The values live in `voice.toml` and nowhere else; the constants are generated from
//! it, and the same file gives the Swift package `HouseVoice` its values.
//!
//! ```
//! use house_lib::voice::{self, Place};
//!
//! assert!(voice::motion::QUICK_MS < voice::motion::LONG_MS);
//! let line = voice::line(Place::Done, 0, false).map_or("done", |line| line.text);
//! assert_eq!(line, "all baked");
//! assert!(voice::line(Place::Failure, 0, false).is_none());
//! ```

mod values;
pub use values::*;

#[cfg(test)]
mod tests;

/// A colour as `0xRRGGBBAA`, sRGB.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Rgba(pub u32);

impl Rgba {
    /// Red, green, blue, alpha.
    #[must_use]
    pub const fn channels(self) -> [u8; 4] {
        self.0.to_be_bytes()
    }

    /// The colour as CSS writes it.
    #[must_use]
    pub fn css(self) -> String {
        format!("#{:08X}", self.0)
    }
}

/// A cubic Bezier timing curve: x1, y1, x2, y2.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Curve(pub [f64; 4]);

impl Curve {
    /// The curve as CSS writes it.
    #[must_use]
    pub fn css(self) -> String {
        let [x1, y1, x2, y2] = self.0;
        format!("cubic-bezier({x1}, {y1}, {x2}, {y2})")
    }
}

/// A value of the voice, whatever its kind.
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Value {
    Number(f64),
    Colour(Rgba),
    Curve(Curve),
}

/// One thing the voice may say.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Line {
    /// The words. `{n}` is a count: see [`Line::counted`].
    pub text: &'static str,
    /// The same fact without the character.
    pub plain: &'static str,
    /// The only places it may appear.
    pub places: &'static [Place],
}

impl Line {
    /// Whether the line needs a count to be true.
    #[must_use]
    pub fn counted(&self) -> bool {
        self.text.contains("{n}")
    }

    /// The words with their count in place.
    #[must_use]
    pub fn with(&self, count: u64) -> String {
        self.text.replace("{n}", &count.to_string())
    }
}

/// Every line that may appear at `place`: none, always, for a failure, money or a permission.
pub fn lines(place: Place) -> impl Iterator<Item = &'static Line> {
    LINES
        .iter()
        .filter(move |line| line.places.contains(&place))
}

/// One line for `place`, or `None` where words stay plain. `pick` chooses among them and wraps;
/// keep it the same for the same event, so a redraw never changes the words. `counted` asks for a
/// line that carries a count.
#[must_use]
pub fn line(place: Place, pick: usize, counted: bool) -> Option<&'static Line> {
    let offered: Vec<_> = lines(place)
        .filter(|line| line.counted() == counted)
        .collect();
    offered.get(pick.checked_rem(offered.len())?).copied()
}
