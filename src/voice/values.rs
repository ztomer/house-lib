//! Generated from `voice.toml` by `cargo run --example voice_gen`. Change that file, not this one.

use super::{Curve, Line, Rgba, Value};

pub mod motion {
    pub const QUICK_MS: f64 = 100.0;
    pub const SHORT_MS: f64 = 200.0;
    pub const MEDIUM_MS: f64 = 300.0;
    pub const LONG_MS: f64 = 450.0;
    pub const STILL_BY_MS: f64 = 2000.0;
}

pub mod curve {
    use super::Curve;

    pub const ARRIVE: Curve = Curve([0.2, 0.8, 0.2, 1.0]);
    pub const FALL: Curve = Curve([0.5, 0.0, 0.9, 0.4]);
    pub const SETTLE: Curve = Curve([0.3, 1.25, 0.5, 1.0]);
}

pub mod trace {
    pub const TINT: f64 = 0.3;
    pub const FADE_MS: f64 = 900.0;
}

pub mod flip {
    pub const FALL_MS: f64 = 140.0;
    pub const RISE_MS: f64 = 180.0;
    pub const STAGGER_MS: f64 = 40.0;
    pub const SHADE: f64 = 0.15;
    pub const PERSPECTIVE: f64 = 6.0;
    pub const CELL_WIDTH: f64 = 0.7;
    pub const CELL_HEIGHT: f64 = 1.2;
    pub const CELL_GAP: f64 = 0.1;
    pub const CELL_TINT: f64 = 0.14;
    pub const PLATE_TINT: f64 = 0.06;
    pub const HAIRLINE: f64 = 0.05;
    pub const SIGN_TINT: f64 = 0.55;
    pub const SIGN_LEAN: f64 = 0.2;
    pub const SIGN_STROKE: f64 = 0.08;
    pub const SIGN_ROOM: f64 = 0.15;
}

pub mod fill {
    pub const GROW_MS: f64 = 420.0;
    pub const FRESH_MS: f64 = 900.0;
    pub const HEIGHT: f64 = 5.0;
}

pub mod check {
    pub const LEAVE_MS: f64 = 80.0;
    pub const START_MS: f64 = 60.0;
    pub const DRAW_MS: f64 = 240.0;
    pub const STROKE: f64 = 0.16;
}

pub mod ring {
    pub const ARRIVE_MS: f64 = 240.0;
    pub const ARRIVE_SCALE: f64 = 0.85;
    pub const SWING_MS: f64 = 500.0;
    pub const SWINGS: f64 = 12.0;
    pub const SWING_DEGREES: f64 = 5.0;
    pub const SWING_FLOOR: f64 = 0.35;
    pub const PAUSE_MS: f64 = 400.0;
    pub const RINGS: f64 = 2.0;
    pub const REST_LIFT: f64 = 2.0;
    pub const REST_DEGREES: f64 = 4.0;
    pub const ANSWER_MS: f64 = 180.0;
    pub const ANSWER_LIFT: f64 = 9.0;
    pub const ANSWER_DEGREES: f64 = -8.0;
    pub const LEAVE_MS: f64 = 150.0;
    pub const REDUCED_FADE_MS: f64 = 150.0;
    pub const REMIND_AFTER_MS: f64 = 60000.0;
    pub const REMIND_TIMES: f64 = 1.0;
}

pub mod burst {
    pub const SMALL_PIECES: f64 = 12.0;
    pub const SMALL_MS: f64 = 900.0;
    pub const SMALL_MARK_MS: f64 = 1200.0;
    pub const LARGE_PIECES: f64 = 40.0;
    pub const LARGE_MS: f64 = 1400.0;
    pub const LARGE_MARK_MS: f64 = 1800.0;
    pub const MERGE_WITHIN_MS: f64 = 10000.0;
    pub const LARGE_AFTER_MS: f64 = 150.0;
    pub const ORIGIN: f64 = 0.625;
    pub const SPREAD: f64 = 90.0;
    pub const DRIFT: f64 = 90.0;
    pub const RISE_LOW: f64 = 0.385;
    pub const RISE_HIGH: f64 = 0.735;
    pub const PIECE_LOW: f64 = 1.6;
    pub const PIECE_HIGH: f64 = 2.7;
    pub const TURN: f64 = 4.5;
    pub const FADE_FROM: f64 = 0.66;
    pub const SEED: f64 = 7.0;
}

pub mod words {
    pub const LEAVE_MS: f64 = 120.0;
    pub const ARRIVE_MS: f64 = 200.0;
}

pub mod radius {
    pub const TILE: f64 = 12.0;
    pub const ROW: f64 = 5.0;
    pub const COUNT: f64 = 3.0;
    pub const BAR: f64 = 2.5;
    pub const CELL: f64 = 1.5;
}

pub mod colour_light {
    use super::Rgba;

    pub const GROUND: Rgba = Rgba(0xF6F6_F8FF);
    pub const INK: Rgba = Rgba(0x2425_27FF);
    pub const INK_SOFT: Rgba = Rgba(0x6265_6BFF);
    pub const EDGE: Rgba = Rgba(0xCFD1_D5FF);
    pub const BAND: Rgba = Rgba(0x005A_C817);
    pub const TRACK: Rgba = Rgba(0x0000_0029);
    pub const DONE: Rgba = Rgba(0x1B7F_36FF);
    pub const WAIT: Rgba = Rgba(0x0060_D0FF);
    pub const FAILED: Rgba = Rgba(0xC800_1AFF);
    pub const WARM: Rgba = Rgba(0xB052_2FFF);
    pub const COOL: Rgba = Rgba(0x3A55_CFFF);
}

pub mod colour_dark {
    use super::Rgba;

    pub const GROUND: Rgba = Rgba(0x2626_28FF);
    pub const INK: Rgba = Rgba(0xDBDD_DEFF);
    pub const INK_SOFT: Rgba = Rgba(0xA0A4_AAFF);
    pub const EDGE: Rgba = Rgba(0x4747_4BFF);
    pub const BAND: Rgba = Rgba(0x5096_FF26);
    pub const TRACK: Rgba = Rgba(0xFFFF_FF2E);
    pub const DONE: Rgba = Rgba(0x3AD3_5AFF);
    pub const WAIT: Rgba = Rgba(0x4AA3_FFFF);
    pub const FAILED: Rgba = Rgba(0xFF8A_83FF);
    pub const WARM: Rgba = Rgba(0xE897_7AFF);
    pub const COOL: Rgba = Rgba(0x95A3_FFFF);
}

/// Every value above under its path in the file.
pub const EVERY: &[(&str, Value)] = &[
    ("motion.quick_ms", Value::Number(motion::QUICK_MS)),
    ("motion.short_ms", Value::Number(motion::SHORT_MS)),
    ("motion.medium_ms", Value::Number(motion::MEDIUM_MS)),
    ("motion.long_ms", Value::Number(motion::LONG_MS)),
    ("motion.still_by_ms", Value::Number(motion::STILL_BY_MS)),
    ("curve.arrive", Value::Curve(curve::ARRIVE)),
    ("curve.fall", Value::Curve(curve::FALL)),
    ("curve.settle", Value::Curve(curve::SETTLE)),
    ("trace.tint", Value::Number(trace::TINT)),
    ("trace.fade_ms", Value::Number(trace::FADE_MS)),
    ("flip.fall_ms", Value::Number(flip::FALL_MS)),
    ("flip.rise_ms", Value::Number(flip::RISE_MS)),
    ("flip.stagger_ms", Value::Number(flip::STAGGER_MS)),
    ("flip.shade", Value::Number(flip::SHADE)),
    ("flip.perspective", Value::Number(flip::PERSPECTIVE)),
    ("flip.cell_width", Value::Number(flip::CELL_WIDTH)),
    ("flip.cell_height", Value::Number(flip::CELL_HEIGHT)),
    ("flip.cell_gap", Value::Number(flip::CELL_GAP)),
    ("flip.cell_tint", Value::Number(flip::CELL_TINT)),
    ("flip.plate_tint", Value::Number(flip::PLATE_TINT)),
    ("flip.hairline", Value::Number(flip::HAIRLINE)),
    ("flip.sign_tint", Value::Number(flip::SIGN_TINT)),
    ("flip.sign_lean", Value::Number(flip::SIGN_LEAN)),
    ("flip.sign_stroke", Value::Number(flip::SIGN_STROKE)),
    ("flip.sign_room", Value::Number(flip::SIGN_ROOM)),
    ("fill.grow_ms", Value::Number(fill::GROW_MS)),
    ("fill.fresh_ms", Value::Number(fill::FRESH_MS)),
    ("fill.height", Value::Number(fill::HEIGHT)),
    ("check.leave_ms", Value::Number(check::LEAVE_MS)),
    ("check.start_ms", Value::Number(check::START_MS)),
    ("check.draw_ms", Value::Number(check::DRAW_MS)),
    ("check.stroke", Value::Number(check::STROKE)),
    ("ring.arrive_ms", Value::Number(ring::ARRIVE_MS)),
    ("ring.arrive_scale", Value::Number(ring::ARRIVE_SCALE)),
    ("ring.swing_ms", Value::Number(ring::SWING_MS)),
    ("ring.swings", Value::Number(ring::SWINGS)),
    ("ring.swing_degrees", Value::Number(ring::SWING_DEGREES)),
    ("ring.swing_floor", Value::Number(ring::SWING_FLOOR)),
    ("ring.pause_ms", Value::Number(ring::PAUSE_MS)),
    ("ring.rings", Value::Number(ring::RINGS)),
    ("ring.rest_lift", Value::Number(ring::REST_LIFT)),
    ("ring.rest_degrees", Value::Number(ring::REST_DEGREES)),
    ("ring.answer_ms", Value::Number(ring::ANSWER_MS)),
    ("ring.answer_lift", Value::Number(ring::ANSWER_LIFT)),
    ("ring.answer_degrees", Value::Number(ring::ANSWER_DEGREES)),
    ("ring.leave_ms", Value::Number(ring::LEAVE_MS)),
    ("ring.reduced_fade_ms", Value::Number(ring::REDUCED_FADE_MS)),
    ("ring.remind_after_ms", Value::Number(ring::REMIND_AFTER_MS)),
    ("ring.remind_times", Value::Number(ring::REMIND_TIMES)),
    ("burst.small_pieces", Value::Number(burst::SMALL_PIECES)),
    ("burst.small_ms", Value::Number(burst::SMALL_MS)),
    ("burst.small_mark_ms", Value::Number(burst::SMALL_MARK_MS)),
    ("burst.large_pieces", Value::Number(burst::LARGE_PIECES)),
    ("burst.large_ms", Value::Number(burst::LARGE_MS)),
    ("burst.large_mark_ms", Value::Number(burst::LARGE_MARK_MS)),
    (
        "burst.merge_within_ms",
        Value::Number(burst::MERGE_WITHIN_MS),
    ),
    ("burst.large_after_ms", Value::Number(burst::LARGE_AFTER_MS)),
    ("burst.origin", Value::Number(burst::ORIGIN)),
    ("burst.spread", Value::Number(burst::SPREAD)),
    ("burst.drift", Value::Number(burst::DRIFT)),
    ("burst.rise_low", Value::Number(burst::RISE_LOW)),
    ("burst.rise_high", Value::Number(burst::RISE_HIGH)),
    ("burst.piece_low", Value::Number(burst::PIECE_LOW)),
    ("burst.piece_high", Value::Number(burst::PIECE_HIGH)),
    ("burst.turn", Value::Number(burst::TURN)),
    ("burst.fade_from", Value::Number(burst::FADE_FROM)),
    ("burst.seed", Value::Number(burst::SEED)),
    ("words.leave_ms", Value::Number(words::LEAVE_MS)),
    ("words.arrive_ms", Value::Number(words::ARRIVE_MS)),
    ("radius.tile", Value::Number(radius::TILE)),
    ("radius.row", Value::Number(radius::ROW)),
    ("radius.count", Value::Number(radius::COUNT)),
    ("radius.bar", Value::Number(radius::BAR)),
    ("radius.cell", Value::Number(radius::CELL)),
    ("colour.light.ground", Value::Colour(colour_light::GROUND)),
    ("colour.light.ink", Value::Colour(colour_light::INK)),
    (
        "colour.light.ink_soft",
        Value::Colour(colour_light::INK_SOFT),
    ),
    ("colour.light.edge", Value::Colour(colour_light::EDGE)),
    ("colour.light.band", Value::Colour(colour_light::BAND)),
    ("colour.light.track", Value::Colour(colour_light::TRACK)),
    ("colour.light.done", Value::Colour(colour_light::DONE)),
    ("colour.light.wait", Value::Colour(colour_light::WAIT)),
    ("colour.light.failed", Value::Colour(colour_light::FAILED)),
    ("colour.light.warm", Value::Colour(colour_light::WARM)),
    ("colour.light.cool", Value::Colour(colour_light::COOL)),
    ("colour.dark.ground", Value::Colour(colour_dark::GROUND)),
    ("colour.dark.ink", Value::Colour(colour_dark::INK)),
    ("colour.dark.ink_soft", Value::Colour(colour_dark::INK_SOFT)),
    ("colour.dark.edge", Value::Colour(colour_dark::EDGE)),
    ("colour.dark.band", Value::Colour(colour_dark::BAND)),
    ("colour.dark.track", Value::Colour(colour_dark::TRACK)),
    ("colour.dark.done", Value::Colour(colour_dark::DONE)),
    ("colour.dark.wait", Value::Colour(colour_dark::WAIT)),
    ("colour.dark.failed", Value::Colour(colour_dark::FAILED)),
    ("colour.dark.warm", Value::Colour(colour_dark::WARM)),
    ("colour.dark.cool", Value::Colour(colour_dark::COOL)),
];

/// Where words appear.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum Place {
    Done,
    Idle,
    Shipped,
    Empty,
    About,
    Failure,
    Money,
    Permission,
}

impl Place {
    /// Where words may have character.
    pub const VOICED: &[Self] = &[
        Self::Done,
        Self::Idle,
        Self::Shipped,
        Self::Empty,
        Self::About,
    ];
    /// Where words stay plain, always.
    pub const PLAIN: &[Self] = &[Self::Failure, Self::Money, Self::Permission];
}

pub const LINES: &[Line] = &[
    Line {
        text: "all baked",
        plain: "done",
        places: &[Place::Done],
    },
    Line {
        text: "baked",
        plain: "done",
        places: &[Place::Done],
    },
    Line {
        text: "out of the oven",
        plain: "done",
        places: &[Place::Done],
    },
    Line {
        text: "All quiet. {n} closed today.",
        plain: "idle, {n} closed today",
        places: &[Place::Idle],
    },
    Line {
        text: "All quiet.",
        plain: "idle",
        places: &[Place::Idle],
    },
    Line {
        text: "Nothing on the stove.",
        plain: "idle",
        places: &[Place::Idle],
    },
    Line {
        text: "shipped, all of it",
        plain: "shipped",
        places: &[Place::Shipped],
    },
    Line {
        text: "out the door",
        plain: "shipped",
        places: &[Place::Shipped],
    },
    Line {
        text: "Nothing here yet. Plenty of room.",
        plain: "Nothing here yet.",
        places: &[Place::Empty],
    },
    Line {
        text: "You found the quiet corner.",
        plain: "About",
        places: &[Place::About],
    },
];
