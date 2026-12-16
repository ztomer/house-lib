import AppKit
import SwiftUI

/// A count on split flaps. When `value` changes, the digits that changed flip, the units first.
///
/// For a count that someone's work moves. Never for a clock, an age or a live level: those change by
/// themselves all day.
public struct FlipNumber: View {
    let value: Int
    let total: Int?
    let size: Double
    private let around = VoiceSurroundings()

    /// - Parameters:
    ///   - total: draws a still "/N" after the number.
    ///   - size: the type size; the flaps scale with it.
    public init(_ value: Int, of total: Int? = nil, size: Double = 10) {
        (self.value, self.total, self.size) = (value, total, size)
    }

    public var body: some View {
        let drawing = FlipDrawing(total: total, size: size, palette: around.palette)
        let reduced = around.reduced
        Stage(event: value, surface: drawing) { old, new in
            return { _, _ in drawing.motion(from: old, to: new, reduced: reduced) }
        } rest: {
            StillDrawing(drawing.still(value)).frame(width: drawing.width(value), height: drawing.cell.height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(total.map { "\(value) of \($0)" } ?? String(value))
    }
}

/// The flaps of a count, still and turning.
package struct FlipDrawing: Equatable {
    let total: Int?
    let size: Double
    let palette: VoicePalette

    package init(total: Int?, size: Double, palette: VoicePalette) {
        (self.total, self.size, self.palette) = (total, size, palette)
    }

    package var cell: CGSize { CGSize(width: Voice.Flip.cellWidth * size, height: Voice.Flip.cellHeight * size) }
    private var step: Double { cell.width + Voice.Flip.cellGap * size }
    private var corner: Double { Voice.Radius.cell * size / 10 }
    private var flap: VoiceColor { palette.ink.mixed(Voice.Flip.cellTint, over: palette.ground) }

    package func width(_ value: Int) -> Double { width(places: String(value).count) }

    private func width(places: Int) -> Double {
        Double(places) * step + (tail.map { $0.boundingBoxOfPath.maxX + (Self.tailGap + 0.1) * size } ?? 0)
    }

    /// Between the last flap's own gap and the total, in type sizes.
    private static let tailGap = 0.05

    /// "/21", which never moves: a sign, where "of" would be a word beside two numbers.
    private var tail: CGPath? {
        total.map { GlyphPath.text("/\($0)", size: size, weight: .regular) }
    }

    package func still(_ value: Int) -> [Node] {
        let digits = Array(String(value))
        return digits.indices.map { cellNode(digits[$0], at: $0) } + tailNode(after: digits.count)
    }

    package func motion(from old: Int, to new: Int, reduced: Bool) -> Motion {
        let after = Array(String(new))
        let before = Array(String(repeating: " ", count: max(0, after.count - String(old).count)) + String(old)).suffix(after.count)
        let trace = Node.trace(
            palette.done, corner: Voice.Radius.count,
            in: CGRect(x: 0, y: 0, width: width(places: after.count), height: cell.height).insetBy(dx: -1, dy: -1))
        guard !reduced else { return Motion([trace] + still(new)) }
        let cells = zip(before, after).enumerated().map { index, pair in
            pair.0 == pair.1
                ? cellNode(pair.1, at: index)
                : turning(from: pair.0, to: pair.1, at: index, startMs: Double(after.count - 1 - index) * Voice.Flip.staggerMs)
        }
        return Motion([trace] + cells + tailNode(after: after.count))
    }

    private func tailNode(after places: Int) -> [Node] {
        guard let tail else { return [] }
        let frame = CGRect(x: Double(places) * step + Self.tailGap * size, y: 0, width: tail.boundingBoxOfPath.maxX, height: cell.height)
        return [.path(baseline(tail), fill: palette.inkSoft, in: frame)]
    }

    /// Moves a path drawn on the baseline so that a digit stands in the middle of the cell.
    private func baseline(_ path: CGPath) -> CGPath {
        var down = CGAffineTransform(translationX: 0, y: (cell.height + GlyphPath.digitHeight(size: size)) / 2)
        return path.copy(using: &down) ?? path
    }

    private func glyph(_ digit: Character, in frame: CGRect) -> Node {
        let path = baseline(GlyphPath.text(String(digit), size: size, weight: .semibold))
        let ink = path.boundingBoxOfPath
        var centre = CGAffineTransform(translationX: ink.isNull ? 0 : cell.width / 2 - ink.midX, y: 0)
        return .path(path.copy(using: &centre) ?? path, fill: palette.ink, in: frame)
    }

    private var hairline: Node {
        let height = Voice.Flip.hairline * size
        return Node(frame: CGRect(x: 0, y: (cell.height - height) / 2, width: cell.width, height: height), ground: palette.ground)
    }

    private func frame(at index: Int) -> CGRect { CGRect(origin: CGPoint(x: Double(index) * step, y: 0), size: cell) }

    private func cellNode(_ digit: Character, at index: Int) -> Node {
        let whole = CGRect(origin: .zero, size: cell)
        return Node(frame: frame(at: index), ground: flap, corner: corner, children: [glyph(digit, in: whole), hairline])
    }

    /// The new digit is already there. The old top half falls over it, then the new lower half rises
    /// over the old one.
    private func turning(from old: Character, to new: Character, at index: Int, startMs: Double) -> Node {
        let fall = Voice.Flip.fallMs, rise = Voice.Flip.riseMs
        var out = cellNode(new, at: index)
        var oldLower = half(old, .bottom)
        oldLower.opacity = 0
        oldLower.tracks = [Track(change: .opacity([1, 1]), lengthMs: startMs + fall + rise)]
        let falling = turningHalf(
            half(old, .top), from: 0, to: -90, shade: [0, Voice.Flip.shade],
            Track(change: .opacity([]), startMs: startMs, lengthMs: fall, curves: [Voice.Curve.fall]))
        let rising = turningHalf(
            half(new, .bottom), from: 90, to: 0, shade: [Voice.Flip.shade, 0],
            Track(change: .opacity([]), startMs: startMs + fall, lengthMs: rise, curves: [Voice.Curve.arrive]))
        out.children.insert(contentsOf: [oldLower, falling, rising], at: 1)
        return out
    }

    private func half(_ digit: Character, _ edge: Edge.Set) -> Node {
        let middle = cell.height / 2, top = edge == .top
        return Node(
            frame: CGRect(x: 0, y: top ? 0 : middle, width: cell.width, height: middle),
            ground: flap, corner: corner, corners: edge, clips: true, anchor: top ? .bottom : .top,
            children: [glyph(digit, in: CGRect(x: 0, y: top ? 0 : -middle, width: cell.width, height: cell.height))])
    }

    /// A flap in its own space, so the perspective is the cell's and the flap never cuts its neighbours.
    private func turningHalf(_ half: Node, from: Double, to: Double, shade: [Double], _ timing: Track) -> Node {
        var flap = half, turn = timing, dim = timing
        turn.change = .pose([Pose(tilt: from), Pose(tilt: to)])
        dim.change = .opacity(shade)
        flap.pose = Pose(tilt: to)
        flap.tracks = [turn]
        flap.children.append(
            Node(
                frame: CGRect(origin: .zero, size: half.frame.size), ground: VoiceColor(0x0000_00FF), opacity: shade[1],
                tracks: [dim]))
        return Node(frame: CGRect(origin: .zero, size: cell), depth: Voice.Flip.perspective * size, children: [flap])
    }
}

/// Text as paths, so that SwiftUI and Core Animation draw the very same digits.
enum GlyphPath {
    static func font(size: Double, weight: NSFont.Weight) -> NSFont {
        .monospacedDigitSystemFont(ofSize: size, weight: weight)
    }

    static func digitHeight(size: Double) -> Double { font(size: size, weight: .semibold).capHeight }

    /// `text` on a baseline at y 0, y down.
    static func text(_ text: String, size: Double, weight: NSFont.Weight) -> CGPath {
        let out = CGMutablePath()
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: text, attributes: [.font: font(size: size, weight: weight)]))
        for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var places = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            CTRunGetPositions(run, CFRange(), &places)
            let attributes = CTRunGetAttributes(run) as NSDictionary
            let drawn = attributes[kCTFontAttributeName as String] as? NSFont ?? font(size: size, weight: weight)
            for (glyph, place) in zip(glyphs, places) {
                let flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: place.x, ty: 0)
                if let path = CTFontCreatePathForGlyph(drawn, glyph, nil) { out.addPath(path, transform: flip) }
            }
        }
        return out
    }
}
