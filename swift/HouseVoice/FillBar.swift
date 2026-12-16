import SwiftUI

/// A bar that fills. When `value` rises, the bar grows by what was added, and that part stays green
/// for a moment before it turns to ink. When it falls, the bar is simply shorter.
public struct FillBar: View {
    let value: Double
    let total: Double
    let height: Double
    private let around = VoiceSurroundings()

    public init(_ value: Double, of total: Double, height: Double = Voice.Fill.height) {
        (self.value, self.total, self.height) = (value, total, height)
    }

    public var body: some View {
        let drawing = FillDrawing(total: total, palette: around.palette)
        let reduced = around.reduced
        let words = "\(value.formatted()) of \(total.formatted()) done"
        Stage(event: value, surface: drawing) { old, new in
            guard new > old else { return nil }
            return { size, _ in drawing.motion(from: old, to: new, size: size, reduced: reduced) }
        } rest: {
            GeometryReader { StillDrawing(drawing.still(value, size: $0.size)) }
        }
        .frame(height: height)
        .help(words)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words)
    }
}

package struct FillDrawing: Equatable {
    let total: Double
    let palette: VoicePalette

    package init(total: Double, palette: VoicePalette) { (self.total, self.palette) = (total, palette) }

    private func part(_ value: Double) -> Double { total > 0 ? min(1, max(0, value / total)) : 0 }

    private func bar(_ size: CGSize, _ children: [Node]) -> Node {
        let corner = min(size.height / 2, Voice.Radius.bar * size.height / Voice.Fill.height)
        return Node(
            frame: CGRect(origin: .zero, size: size), ground: palette.track, corner: corner, clips: true, children: children)
    }

    private func ink(_ value: Double, _ size: CGSize) -> Node {
        let width = part(value) * size.width
        return Node(
            frame: CGRect(x: 0, y: 0, width: width, height: size.height), ground: palette.ink,
            corner: min(width, size.height) / 2, anchor: .leading)
    }

    package func still(_ value: Double, size: CGSize) -> [Node] { [bar(size, [ink(value, size)])] }

    package func motion(from old: Double, to new: Double, size: CGSize, reduced: Bool) -> Motion {
        let start = part(old) * size.width, end = part(new) * size.width
        let grow = reduced ? 0 : Voice.Fill.growMs, length = grow + Voice.Fill.freshMs
        var ink = ink(new, size)
        var fresh = Node(
            frame: CGRect(x: start, y: 0, width: end - start, height: size.height), ground: palette.done,
            anchor: .leading, opacity: 0,
            tracks: [Track(change: .opacity([1, 1, 0]), lengthMs: length, times: [0, grow / length, 1])])
        if !reduced {
            ink.tracks = [Track(change: .width([start, end]), lengthMs: grow, curves: [Voice.Curve.arrive])]
            fresh.tracks.append(Track(change: .width([0, end - start]), lengthMs: grow, curves: [Voice.Curve.arrive]))
        }
        return Motion([bar(size, [ink, fresh])])
    }
}
