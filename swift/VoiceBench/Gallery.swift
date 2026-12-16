import HouseVoice
import SwiftUI

/// One event of the voice as the proof shows it and the tests judge it: what stood before, the motion,
/// its reduced form, and what is left.
@MainActor
package struct VoiceScene {
    package let name: String
    package let size: CGSize
    package let before: AnyView
    package let after: AnyView
    package let full: Motion
    /// Nil: in reduced motion the new state is simply there.
    package let reduced: Motion?
    /// Moments worth a picture, in milliseconds.
    package let moments: [Double]

    private init(
        _ name: String, _ width: Double, _ height: Double, before: some View, after: some View, full: Motion, reduced: Motion?,
        moments: [Double]
    ) {
        (self.name, self.full, self.reduced, self.moments) = (name, full, reduced, moments)
        size = CGSize(width: width, height: height)
        self.before = AnyView(before)
        self.after = AnyView(after)
    }

    /// Nodes moved away from the edge, so a flap that leans out is seen.
    private static func inset(_ motion: Motion, _ margin: Double) -> Motion {
        Motion([Node(frame: CGRect(x: margin, y: margin, width: 0, height: 0), children: motion.nodes)])
    }

    private static func inset(_ nodes: [Node], _ margin: Double) -> StillDrawing { StillDrawing(inset(Motion(nodes), margin).nodes) }

    private static func none() -> Color { .clear }

    package static func all(_ palette: VoicePalette, scale: CGFloat = 4) -> [VoiceScene] {
        marks(palette) + room(palette, scale: scale)
    }

    private static func marks(_ palette: VoicePalette) -> [VoiceScene] {
        let flip = FlipDrawing(total: 21, size: 10, palette: palette)
        let check = CheckDrawing(size: 10, palette: palette)
        let fill = FillDrawing(total: 21, palette: palette), bar = CGSize(width: 74, height: 5)
        let phone = PhoneDrawing(palette: palette), side = PhoneDrawing.side
        let waiting = PhoneCall(needed: true), quiet = PhoneCall(needed: false), reminded = PhoneCall(needed: true, reminders: 1)
        func call(_ old: PhoneCall, _ new: PhoneCall, _ reduced: Bool) -> Motion? { phone.motion(from: old, to: new, reduced: reduced) }
        return [
            VoiceScene(
                "flip one digit", 48, 16, before: inset(flip.still(20), 2), after: inset(flip.still(21), 2),
                full: inset(flip.motion(from: 20, to: 21, reduced: false), 2),
                reduced: inset(flip.motion(from: 20, to: 21, reduced: true), 2), moments: [70, 130, 200, 500]),
            VoiceScene(
                "flip two digits", 48, 16, before: inset(flip.still(19), 2), after: inset(flip.still(20), 2),
                full: inset(flip.motion(from: 19, to: 20, reduced: false), 2),
                reduced: inset(flip.motion(from: 19, to: 20, reduced: true), 2), moments: [70, 130, 200, 500]),
            VoiceScene(
                "fill", bar.width, bar.height, before: StillDrawing(fill.still(16, size: bar)), after: StillDrawing(fill.still(19, size: bar)),
                full: fill.motion(from: 16, to: 19, size: bar, reduced: false),
                reduced: fill.motion(from: 16, to: 19, size: bar, reduced: true), moments: [60, 200, 420, 900]),
            VoiceScene(
                "check", 10, 10, before: StillDrawing(check.still(done: false)), after: StillDrawing(check.still(done: true)),
                full: check.motion(), reduced: nil, moments: [40, 90, 120, 200]),
            VoiceScene(
                "phone rings", side, side, before: none(), after: StillDrawing(phone.still),
                full: call(quiet, waiting, false) ?? Motion([]), reduced: call(quiet, waiting, true), moments: [60, 322, 365, 900]),
            VoiceScene(
                "phone reminds", side, side, before: StillDrawing(phone.still), after: StillDrawing(phone.still),
                full: call(waiting, reminded, false) ?? Motion([]), reduced: nil, moments: [83, 125, 300, 450]),
            VoiceScene(
                "phone answered", side, side, before: StillDrawing(phone.still), after: none(),
                full: call(waiting, quiet, false) ?? Motion([]), reduced: nil, moments: [40, 100, 180, 260]),
        ]
    }

    private static func room(_ palette: VoicePalette, scale: CGFloat) -> [VoiceScene] {
        let burst = BurstDrawing(palette: palette), tile = CGSize(width: 240, height: 60)
        let words = WordsDrawing(font: .system(size: 10), color: palette.inkSoft), line = CGSize(width: 150, height: 14)
        let row = CGSize(width: 120, height: 15)
        let quietLine = Voice.line(for: .idle, counted: true)?.with(14) ?? ""
        return [
            VoiceScene(
                "confetti small", tile.width, tile.height, before: none(), after: none(),
                full: burst.motion(.small, area: tile, reduced: false), reduced: burst.motion(.small, area: tile, reduced: true),
                moments: [100, 300, 450, 750]),
            VoiceScene(
                "confetti large", tile.width, tile.height, before: none(), after: none(),
                full: burst.motion(.large, area: tile, reduced: false), reduced: burst.motion(.large, area: tile, reduced: true),
                moments: [150, 450, 700, 1200]),
            VoiceScene(
                "words", line.width, line.height, before: words.words("idle").frame(width: line.width, height: line.height, alignment: .leading),
                after: words.words(quietLine).frame(width: line.width, height: line.height, alignment: .leading),
                full: words.motion(from: "idle", to: quietLine, size: line, scale: scale), reduced: nil, moments: [40, 100, 180, 260]),
            VoiceScene(
                "trace", row.width, row.height, before: none(), after: none(),
                full: TraceDrawing.motion(palette.done, corner: Voice.Radius.row, size: row),
                reduced: TraceDrawing.motion(palette.done, corner: Voice.Radius.row, size: row), moments: [10, 300, 600, 850]),
        ]
    }
}
