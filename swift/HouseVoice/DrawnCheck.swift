import SwiftUI

/// The mark of one thing that runs and then is done: a half-filled circle that never moves, and a
/// check that draws itself once when `done` turns true.
public struct DrawnCheck: View {
    let done: Bool
    let size: Double
    private let around = VoiceSurroundings()

    public init(done: Bool, size: Double = 10) { (self.done, self.size) = (done, size) }

    public var body: some View {
        let drawing = CheckDrawing(size: size, palette: around.palette)
        let reduced = around.reduced
        Stage(event: done, surface: drawing) { _, new in
            guard new, !reduced else { return nil }
            return { _, _ in drawing.motion() }
        } rest: {
            StillDrawing(drawing.still(done: done)).frame(width: size, height: size)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(done ? "done" : "running")
    }
}

package struct CheckDrawing: Equatable {
    let size: Double
    let palette: VoicePalette

    package init(size: Double, palette: VoicePalette) { (self.size, self.palette) = (size, palette) }

    private var frame: CGRect { CGRect(x: 0, y: 0, width: size, height: size) }

    private func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * size, y: y * size) }

    private var check: Node {
        let path = CGMutablePath()
        path.addLines(between: [at(0.15, 0.55), at(0.4, 0.82), at(0.87, 0.2)])
        return .path(path, stroke: palette.done, width: Voice.Check.stroke * size, in: frame)
    }

    private var running: Node {
        let half = CGMutablePath()
        half.addArc(center: at(0.5, 0.5), radius: 0.4 * size, startAngle: .pi / 2, endAngle: .pi * 1.5, clockwise: false)
        half.closeSubpath()
        let ring = CGPath(ellipseIn: frame.insetBy(dx: 0.1 * size, dy: 0.1 * size), transform: nil)
        return Node(
            frame: frame,
            children: [.path(ring, stroke: palette.ink, width: 0.1 * size, in: frame), .path(half, fill: palette.ink, in: frame)])
    }

    package func still(done: Bool) -> [Node] { [done ? check : running] }

    package func motion() -> Motion {
        var leaving = running, drawn = check
        leaving.opacity = 0
        leaving.tracks = [Track(change: .opacity([1, 0]), lengthMs: Voice.Check.leaveMs)]
        drawn.tracks = [
            Track(change: .stroke([0, 1]), startMs: Voice.Check.startMs, lengthMs: Voice.Check.drawMs, curves: [Voice.Curve.arrive]),
            // a round cap draws a dot at length zero, so the check is not there before it starts
            Track(change: .opacity([0, 1, 1]), lengthMs: Voice.Check.startMs + Voice.Check.drawMs, times: [0, 0.25, 1]),
        ]
        return Motion([leaving, drawn])
    }
}
