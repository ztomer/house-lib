import SwiftUI

/// An sRGB colour as 0xRRGGBBAA.
public struct VoiceColor: Equatable, Hashable, Sendable {
    public let rgba: UInt32

    public init(_ rgba: UInt32) { self.rgba = rgba }

    /// Red, green, blue and alpha, 0 to 1.
    public var channels: [Double] {
        [24, 16, 8, 0].map { Double((rgba >> $0) & 0xFF) / 255 }
    }

    public var color: Color {
        Color(.sRGB, red: channels[0], green: channels[1], blue: channels[2], opacity: channels[3])
    }

    public var cgColor: CGColor {
        CGColor(srgbRed: channels[0], green: channels[1], blue: channels[2], alpha: channels[3])
    }

    /// This colour at `part` strength over `ground`, as one opaque colour.
    public func mixed(_ part: Double, over ground: VoiceColor) -> VoiceColor {
        let mix = zip(channels, ground.channels).prefix(3).map { UInt32((($0 * part + $1 * (1 - part)) * 255).rounded()) }
        return VoiceColor(mix[0] << 24 | mix[1] << 16 | mix[2] << 8 | 0xFF)
    }
}

/// A cubic Bezier timing curve.
public struct VoiceCurve: Equatable, Sendable {
    public let x1, y1, x2, y2: Double

    public init(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) {
        (self.x1, self.y1, self.x2, self.y2) = (x1, y1, x2, y2)
    }

    /// The curve for a SwiftUI animation of `ms` milliseconds.
    public func animation(ms: Double) -> Animation { .timingCurve(x1, y1, x2, y2, duration: ms / 1000) }
}

/// A value of the voice, whatever its kind.
public enum VoiceValue: Equatable, Sendable {
    case number(Double)
    case color(VoiceColor)
    case curve(VoiceCurve)
}

/// One thing the voice may say.
public struct VoiceLine: Equatable, Sendable {
    /// The words. `{n}` is a count.
    public let text: String
    /// The same fact without the character.
    public let plain: String
    /// The only places it may appear.
    public let places: [VoicePlace]

    /// Whether the line needs a count to be true.
    public var counted: Bool { text.contains("{n}") }

    /// The words with their count in place.
    public func with(_ count: Int) -> String { text.replacingOccurrences(of: "{n}", with: String(count)) }
}

extension Voice {
    /// Every line that may appear at `place`: none, always, for a failure, money or a permission.
    public static func lines(for place: VoicePlace) -> [VoiceLine] {
        lines.filter { $0.places.contains(place) }
    }

    /// One line for `place`, or nil where words stay plain. `pick` chooses among them and wraps; keep
    /// it the same for the same event, so a redraw never changes the words. `counted` asks for a line
    /// that carries a count.
    public static func line(for place: VoicePlace, pick: Int = 0, counted: Bool = false) -> VoiceLine? {
        let offered = lines(for: place).filter { $0.counted == counted }
        return offered.isEmpty ? nil : offered[Int(pick.magnitude % UInt(offered.count))]
    }
}

/// The colour roles on one ground.
public struct VoicePalette: Equatable, Sendable {
    public var ground, ink, inkSoft, edge, band, track, done, wait, failed, warm, cool: VoiceColor

    public static let light = VoicePalette(
        ground: Voice.ColourLight.ground, ink: Voice.ColourLight.ink, inkSoft: Voice.ColourLight.inkSoft,
        edge: Voice.ColourLight.edge, band: Voice.ColourLight.band, track: Voice.ColourLight.track,
        done: Voice.ColourLight.done, wait: Voice.ColourLight.wait, failed: Voice.ColourLight.failed,
        warm: Voice.ColourLight.warm, cool: Voice.ColourLight.cool)

    public static let dark = VoicePalette(
        ground: Voice.ColourDark.ground, ink: Voice.ColourDark.ink, inkSoft: Voice.ColourDark.inkSoft,
        edge: Voice.ColourDark.edge, band: Voice.ColourDark.band, track: Voice.ColourDark.track,
        done: Voice.ColourDark.done, wait: Voice.ColourDark.wait, failed: Voice.ColourDark.failed,
        warm: Voice.ColourDark.warm, cool: Voice.ColourDark.cool)

    public static func of(_ scheme: ColorScheme) -> VoicePalette { scheme == .dark ? dark : light }
}

/// How much may move.
public enum VoiceMotion: Equatable, Sendable {
    /// What the system's Reduce Motion setting says.
    case system
    case full
    /// Nothing moves or scales; the still marks and short fades remain.
    case reduced

    func isReduced(_ system: Bool) -> Bool { self == .reduced || (self == .system && system) }
}

extension EnvironmentValues {
    /// The colours the voice draws in. Nil takes the light or dark palette of the colour scheme; an app
    /// whose surface has another ground sets its own.
    @Entry public var voicePalette: VoicePalette?
    /// An app's own motion setting, over the system's.
    @Entry public var voiceMotion: VoiceMotion = .system
}

/// What every view of the voice reads from its surroundings.
struct VoiceSurroundings: DynamicProperty {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.voicePalette) private var own
    @Environment(\.voiceMotion) private var motion
    @Environment(\.accessibilityReduceMotion) private var system

    var palette: VoicePalette { own ?? .of(scheme) }
    var reduced: Bool { motion.isReduced(system) }
}
