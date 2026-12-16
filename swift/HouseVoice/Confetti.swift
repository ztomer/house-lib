import SwiftUI

/// A burst from the lower edge, in two sizes. Lay it over the surface it celebrates: it clips to that,
/// takes no clicks and draws nothing at rest.
///
/// `small` and `large` are counts of what was finished; a burst plays when one rises. Small bursts
/// closer together than `Voice.Burst.mergeWithinMs` share the first one. Only for something the user
/// finished, and never to cover a failure.
public struct Confetti: View {
    let finished: Finished
    private let clock: @MainActor () -> TimeInterval
    private let around = VoiceSurroundings()
    @State private var gate = BurstGate()
    @State private var burst = Burst()

    struct Finished: Equatable { let small, large: Int }

    /// The newest burst let through. One that shares it changes nothing, so it goes on.
    private struct Burst: Equatable {
        var number = 0
        var size = BurstDrawing.Size.small
    }

    public init(small: Int, large: Int = 0) {
        self.init(small: small, large: large) { ProcessInfo.processInfo.systemUptime }
    }

    init(small: Int, large: Int, clock: @escaping @MainActor () -> TimeInterval) {
        (finished, self.clock) = (Finished(small: small, large: large), clock)
    }

    public var body: some View {
        let drawing = BurstDrawing(palette: around.palette)
        let reduced = around.reduced
        Stage(event: burst, surface: drawing) { _, new in
            return { area, _ in drawing.motion(new.size, area: area, reduced: reduced) }
        } rest: {
            Color.clear
        }
        .onChange(of: finished) { old, new in
            let size: BurstDrawing.Size? = new.large > old.large ? .large : new.small > old.small ? .small : nil
            guard let size, gate.admits(size, at: clock()) else { return }
            burst = Burst(number: burst.number + 1, size: size)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Lets a small burst through only when none played a moment ago.
package final class BurstGate {
    private var last: TimeInterval?

    package init() {}

    package func admits(_ size: BurstDrawing.Size, at now: TimeInterval) -> Bool {
        if size == .small, let last, now - last < Voice.Burst.mergeWithinMs / 1000 { return false }
        last = now
        return true
    }
}

package struct BurstDrawing: Equatable {
    package enum Size: CaseIterable { case small, large }

    let palette: VoicePalette

    package init(palette: VoicePalette) { self.palette = palette }

    package func motion(_ size: Size, area: CGSize, reduced: Bool) -> Motion {
        let large = size == .large
        guard !reduced else {
            return Motion([mark(area: area, forMs: large ? Voice.Burst.largeMarkMs : Voice.Burst.smallMarkMs)])
        }
        let count = Int(large ? Voice.Burst.largePieces : Voice.Burst.smallPieces)
        let length = large ? Voice.Burst.largeMs : Voice.Burst.smallMs
        var dice = Dice(seed: Int(Voice.Burst.seed))
        let pieces = (0..<count).map { piece($0, area: area, lengthMs: length, &dice) }
        return Motion([Node(frame: CGRect(origin: .zero, size: area), clips: true, children: pieces)])
    }

    /// One piece: a straight drift, a parabola up and down, a slow turn, gone over the last third.
    private func piece(_ index: Int, area: CGSize, lengthMs: Double, _ dice: inout Dice) -> Node {
        let colors = [palette.done, palette.wait, palette.warm, palette.cool]
        let start = Voice.Burst.origin * area.width + (dice.roll() - 0.5) * Voice.Burst.spread
        let drift = (dice.roll() - 0.5) * Voice.Burst.drift
        let rise = (Voice.Burst.riseLow + dice.roll() * (Voice.Burst.riseHigh - Voice.Burst.riseLow)) * area.height
        let radius = Voice.Burst.pieceLow + dice.roll() * (Voice.Burst.pieceHigh - Voice.Burst.pieceLow)
        let angle = dice.roll() * 360, spin = (dice.roll() - 0.5) * 2 * Voice.Burst.turn * 180 / .pi
        let floor = area.height + 2
        // Exact halves of a parabola, so two steps draw what a frame by frame loop would.
        let up = VoiceCurve(1 / 3, 2 / 3, 2 / 3, 1), down = VoiceCurve(1 / 3, 0, 2 / 3, 1 / 3)
        var out = Node.path(
            Self.shape(index % 4, radius: radius), fill: colors[index % 4], in: CGRect(x: start + drift, y: floor, width: 0, height: 0))
        out.opacity = 0
        // A turn of more than 180 degrees would take the short way round between two poses.
        let steps = 4
        let poses = (0...steps).map { Pose(turn: angle + spin * Double($0) / Double(steps)) }
        out.tracks = [
            Track(change: .across([start, start + drift]), lengthMs: lengthMs),
            Track(change: .down([floor, floor - rise, floor]), lengthMs: lengthMs, curves: [up, down]),
            Track(change: .pose(poses), lengthMs: lengthMs),
            Track(change: .opacity([1, 1, 0]), lengthMs: lengthMs, times: [0, Voice.Burst.fadeFrom, 1]),
        ]
        return out
    }

    private static func shape(_ kind: Int, radius: Double) -> CGPath {
        switch kind {
        case 0: return CGPath(rect: CGRect(x: -radius, y: -radius, width: 2 * radius, height: 2 * radius), transform: nil)
        case 1: return CGPath(ellipseIn: CGRect(x: -radius, y: -radius, width: 2 * radius, height: 2 * radius), transform: nil)
        case 2:
            let path = CGMutablePath()
            path.addLines(between: [CGPoint(x: 0, y: -radius), CGPoint(x: radius, y: radius), CGPoint(x: -radius, y: radius)])
            path.closeSubpath()
            return path
        default:
            return CGPath(rect: CGRect(x: -1.6 * radius, y: -0.4 * radius, width: 3.2 * radius, height: 0.8 * radius), transform: nil)
        }
    }

    /// The reduced form: a party mark that stands in the lower right corner, then is gone.
    private func mark(area: CGSize, forMs: Double) -> Node {
        let box = CGRect(x: 0, y: 0, width: 12, height: 12)
        let cone = CGMutablePath(), streamers = CGMutablePath()
        cone.addLines(between: [CGPoint(x: 1, y: 11), CGPoint(x: 4, y: 4), CGPoint(x: 8, y: 8)])
        cone.closeSubpath()
        streamers.addLines(between: [CGPoint(x: 10, y: 6.5), CGPoint(x: 11.5, y: 7)])
        streamers.addLines(between: [CGPoint(x: 6, y: 2), CGPoint(x: 6.5, y: 0.5)])
        let dot = CGPath(ellipseIn: CGRect(x: 7.8, y: 1.3, width: 2.4, height: 2.4), transform: nil)
        return Node(
            frame: box.offsetBy(dx: area.width - 17, dy: area.height - 16), opacity: 0,
            tracks: [Track(change: .opacity([1, 1]), lengthMs: forMs)],
            children: [
                .path(cone, fill: palette.warm, in: box), .path(dot, fill: palette.wait, in: box),
                .path(streamers, stroke: palette.done, width: 1.3, in: box),
            ])
    }
}

/// A small fixed-seed generator (Park and Miller), so every burst looks the same.
struct Dice {
    private var state: Int

    init(seed: Int) { state = seed }

    mutating func roll() -> Double {
        state = state * 16807 % 2_147_483_647
        return Double(state) / 2_147_483_647
    }
}
