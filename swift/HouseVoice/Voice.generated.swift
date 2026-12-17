// Generated from voice.toml by `cargo run --example voice_gen`. Change that file, not this one.

/// The design voice's values, by section.
public enum Voice {
    public enum Motion {
        public static let quickMs: Double = 100.0
        public static let shortMs: Double = 200.0
        public static let mediumMs: Double = 300.0
        public static let longMs: Double = 450.0
        public static let stillByMs: Double = 2000.0
    }

    public enum Curve {
        public static let arrive: VoiceCurve = VoiceCurve(0.2, 0.8, 0.2, 1.0)
        public static let fall: VoiceCurve = VoiceCurve(0.5, 0.0, 0.9, 0.4)
        public static let settle: VoiceCurve = VoiceCurve(0.3, 1.25, 0.5, 1.0)
    }

    public enum Trace {
        public static let tint: Double = 0.3
        public static let fadeMs: Double = 900.0
    }

    public enum Flip {
        public static let fallMs: Double = 140.0
        public static let riseMs: Double = 180.0
        public static let staggerMs: Double = 40.0
        public static let shade: Double = 0.15
        public static let perspective: Double = 6.0
        public static let cellWidth: Double = 0.7
        public static let cellHeight: Double = 1.2
        public static let cellGap: Double = 0.1
        public static let cellTint: Double = 0.14
        public static let plateTint: Double = 0.06
        public static let hairline: Double = 0.05
        public static let signTint: Double = 0.55
        public static let signLean: Double = 0.2
        public static let signStroke: Double = 0.08
        public static let signRoom: Double = 0.15
    }

    public enum Fill {
        public static let growMs: Double = 420.0
        public static let freshMs: Double = 900.0
        public static let height: Double = 5.0
    }

    public enum Check {
        public static let leaveMs: Double = 80.0
        public static let startMs: Double = 60.0
        public static let drawMs: Double = 240.0
        public static let stroke: Double = 0.16
    }

    public enum Ring {
        public static let arriveMs: Double = 240.0
        public static let arriveScale: Double = 0.85
        public static let swingMs: Double = 500.0
        public static let swings: Double = 12.0
        public static let swingDegrees: Double = 5.0
        public static let swingFloor: Double = 0.35
        public static let pauseMs: Double = 400.0
        public static let rings: Double = 2.0
        public static let restLift: Double = 2.0
        public static let restDegrees: Double = 4.0
        public static let answerMs: Double = 180.0
        public static let answerLift: Double = 9.0
        public static let answerDegrees: Double = -8.0
        public static let leaveMs: Double = 150.0
        public static let reducedFadeMs: Double = 150.0
        public static let remindAfterMs: Double = 60000.0
        public static let remindTimes: Double = 1.0
    }

    public enum Burst {
        public static let smallPieces: Double = 12.0
        public static let smallMs: Double = 900.0
        public static let smallMarkMs: Double = 1200.0
        public static let largePieces: Double = 40.0
        public static let largeMs: Double = 1400.0
        public static let largeMarkMs: Double = 1800.0
        public static let mergeWithinMs: Double = 10000.0
        public static let largeAfterMs: Double = 150.0
        public static let origin: Double = 0.625
        public static let spread: Double = 90.0
        public static let drift: Double = 90.0
        public static let riseLow: Double = 0.385
        public static let riseHigh: Double = 0.735
        public static let pieceLow: Double = 1.6
        public static let pieceHigh: Double = 2.7
        public static let turn: Double = 4.5
        public static let fadeFrom: Double = 0.66
        public static let seed: Double = 7.0
    }

    public enum Words {
        public static let leaveMs: Double = 120.0
        public static let arriveMs: Double = 200.0
    }

    public enum Radius {
        public static let tile: Double = 12.0
        public static let row: Double = 5.0
        public static let count: Double = 3.0
        public static let bar: Double = 2.5
        public static let cell: Double = 1.5
    }

    public enum ColourLight {
        public static let ground: VoiceColor = VoiceColor(0xF6F6F8FF)
        public static let ink: VoiceColor = VoiceColor(0x242527FF)
        public static let inkSoft: VoiceColor = VoiceColor(0x62656BFF)
        public static let edge: VoiceColor = VoiceColor(0xCFD1D5FF)
        public static let band: VoiceColor = VoiceColor(0x005AC817)
        public static let track: VoiceColor = VoiceColor(0x00000029)
        public static let done: VoiceColor = VoiceColor(0x1B7F36FF)
        public static let wait: VoiceColor = VoiceColor(0x0060D0FF)
        public static let failed: VoiceColor = VoiceColor(0xC8001AFF)
        public static let warm: VoiceColor = VoiceColor(0xB0522FFF)
        public static let cool: VoiceColor = VoiceColor(0x3A55CFFF)
    }

    public enum ColourDark {
        public static let ground: VoiceColor = VoiceColor(0x262628FF)
        public static let ink: VoiceColor = VoiceColor(0xDBDDDEFF)
        public static let inkSoft: VoiceColor = VoiceColor(0xA0A4AAFF)
        public static let edge: VoiceColor = VoiceColor(0x47474BFF)
        public static let band: VoiceColor = VoiceColor(0x5096FF26)
        public static let track: VoiceColor = VoiceColor(0xFFFFFF2E)
        public static let done: VoiceColor = VoiceColor(0x3AD35AFF)
        public static let wait: VoiceColor = VoiceColor(0x4AA3FFFF)
        public static let failed: VoiceColor = VoiceColor(0xFF8A83FF)
        public static let warm: VoiceColor = VoiceColor(0xE8977AFF)
        public static let cool: VoiceColor = VoiceColor(0x95A3FFFF)
    }

    /// Every value above under its path in the file.
    public static let every: [(path: String, value: VoiceValue)] = [
        ("motion.quick_ms", .number(Motion.quickMs)),
        ("motion.short_ms", .number(Motion.shortMs)),
        ("motion.medium_ms", .number(Motion.mediumMs)),
        ("motion.long_ms", .number(Motion.longMs)),
        ("motion.still_by_ms", .number(Motion.stillByMs)),
        ("curve.arrive", .curve(Curve.arrive)),
        ("curve.fall", .curve(Curve.fall)),
        ("curve.settle", .curve(Curve.settle)),
        ("trace.tint", .number(Trace.tint)),
        ("trace.fade_ms", .number(Trace.fadeMs)),
        ("flip.fall_ms", .number(Flip.fallMs)),
        ("flip.rise_ms", .number(Flip.riseMs)),
        ("flip.stagger_ms", .number(Flip.staggerMs)),
        ("flip.shade", .number(Flip.shade)),
        ("flip.perspective", .number(Flip.perspective)),
        ("flip.cell_width", .number(Flip.cellWidth)),
        ("flip.cell_height", .number(Flip.cellHeight)),
        ("flip.cell_gap", .number(Flip.cellGap)),
        ("flip.cell_tint", .number(Flip.cellTint)),
        ("flip.plate_tint", .number(Flip.plateTint)),
        ("flip.hairline", .number(Flip.hairline)),
        ("flip.sign_tint", .number(Flip.signTint)),
        ("flip.sign_lean", .number(Flip.signLean)),
        ("flip.sign_stroke", .number(Flip.signStroke)),
        ("flip.sign_room", .number(Flip.signRoom)),
        ("fill.grow_ms", .number(Fill.growMs)),
        ("fill.fresh_ms", .number(Fill.freshMs)),
        ("fill.height", .number(Fill.height)),
        ("check.leave_ms", .number(Check.leaveMs)),
        ("check.start_ms", .number(Check.startMs)),
        ("check.draw_ms", .number(Check.drawMs)),
        ("check.stroke", .number(Check.stroke)),
        ("ring.arrive_ms", .number(Ring.arriveMs)),
        ("ring.arrive_scale", .number(Ring.arriveScale)),
        ("ring.swing_ms", .number(Ring.swingMs)),
        ("ring.swings", .number(Ring.swings)),
        ("ring.swing_degrees", .number(Ring.swingDegrees)),
        ("ring.swing_floor", .number(Ring.swingFloor)),
        ("ring.pause_ms", .number(Ring.pauseMs)),
        ("ring.rings", .number(Ring.rings)),
        ("ring.rest_lift", .number(Ring.restLift)),
        ("ring.rest_degrees", .number(Ring.restDegrees)),
        ("ring.answer_ms", .number(Ring.answerMs)),
        ("ring.answer_lift", .number(Ring.answerLift)),
        ("ring.answer_degrees", .number(Ring.answerDegrees)),
        ("ring.leave_ms", .number(Ring.leaveMs)),
        ("ring.reduced_fade_ms", .number(Ring.reducedFadeMs)),
        ("ring.remind_after_ms", .number(Ring.remindAfterMs)),
        ("ring.remind_times", .number(Ring.remindTimes)),
        ("burst.small_pieces", .number(Burst.smallPieces)),
        ("burst.small_ms", .number(Burst.smallMs)),
        ("burst.small_mark_ms", .number(Burst.smallMarkMs)),
        ("burst.large_pieces", .number(Burst.largePieces)),
        ("burst.large_ms", .number(Burst.largeMs)),
        ("burst.large_mark_ms", .number(Burst.largeMarkMs)),
        ("burst.merge_within_ms", .number(Burst.mergeWithinMs)),
        ("burst.large_after_ms", .number(Burst.largeAfterMs)),
        ("burst.origin", .number(Burst.origin)),
        ("burst.spread", .number(Burst.spread)),
        ("burst.drift", .number(Burst.drift)),
        ("burst.rise_low", .number(Burst.riseLow)),
        ("burst.rise_high", .number(Burst.riseHigh)),
        ("burst.piece_low", .number(Burst.pieceLow)),
        ("burst.piece_high", .number(Burst.pieceHigh)),
        ("burst.turn", .number(Burst.turn)),
        ("burst.fade_from", .number(Burst.fadeFrom)),
        ("burst.seed", .number(Burst.seed)),
        ("words.leave_ms", .number(Words.leaveMs)),
        ("words.arrive_ms", .number(Words.arriveMs)),
        ("radius.tile", .number(Radius.tile)),
        ("radius.row", .number(Radius.row)),
        ("radius.count", .number(Radius.count)),
        ("radius.bar", .number(Radius.bar)),
        ("radius.cell", .number(Radius.cell)),
        ("colour.light.ground", .color(ColourLight.ground)),
        ("colour.light.ink", .color(ColourLight.ink)),
        ("colour.light.ink_soft", .color(ColourLight.inkSoft)),
        ("colour.light.edge", .color(ColourLight.edge)),
        ("colour.light.band", .color(ColourLight.band)),
        ("colour.light.track", .color(ColourLight.track)),
        ("colour.light.done", .color(ColourLight.done)),
        ("colour.light.wait", .color(ColourLight.wait)),
        ("colour.light.failed", .color(ColourLight.failed)),
        ("colour.light.warm", .color(ColourLight.warm)),
        ("colour.light.cool", .color(ColourLight.cool)),
        ("colour.dark.ground", .color(ColourDark.ground)),
        ("colour.dark.ink", .color(ColourDark.ink)),
        ("colour.dark.ink_soft", .color(ColourDark.inkSoft)),
        ("colour.dark.edge", .color(ColourDark.edge)),
        ("colour.dark.band", .color(ColourDark.band)),
        ("colour.dark.track", .color(ColourDark.track)),
        ("colour.dark.done", .color(ColourDark.done)),
        ("colour.dark.wait", .color(ColourDark.wait)),
        ("colour.dark.failed", .color(ColourDark.failed)),
        ("colour.dark.warm", .color(ColourDark.warm)),
        ("colour.dark.cool", .color(ColourDark.cool)),
    ]

    public static let lines: [VoiceLine] = [
        VoiceLine(text: "all baked", plain: "done", places: [.done]),
        VoiceLine(text: "baked", plain: "done", places: [.done]),
        VoiceLine(text: "out of the oven", plain: "done", places: [.done]),
        VoiceLine(text: "All quiet. {n} closed today.", plain: "idle, {n} closed today", places: [.idle]),
        VoiceLine(text: "All quiet.", plain: "idle", places: [.idle]),
        VoiceLine(text: "Nothing on the stove.", plain: "idle", places: [.idle]),
        VoiceLine(text: "shipped, all of it", plain: "shipped", places: [.shipped]),
        VoiceLine(text: "out the door", plain: "shipped", places: [.shipped]),
        VoiceLine(text: "Nothing here yet. Plenty of room.", plain: "Nothing here yet.", places: [.empty]),
        VoiceLine(text: "You found the quiet corner.", plain: "About", places: [.about]),
    ]
}

/// Where words appear.
public enum VoicePlace: String, CaseIterable, Sendable {
    case done
    case idle
    case shipped
    case empty
    case about
    case failure
    case money
    case permission

    /// Where words may have character.
    public static let voiced: [VoicePlace] = [.done, .idle, .shipped, .empty, .about]

    /// Where words stay plain, always.
    public static let plain: [VoicePlace] = [.failure, .money, .permission]
}
