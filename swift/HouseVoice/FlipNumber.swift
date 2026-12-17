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
    ///   - total: draws "/N" after the number, on flaps of its own, which flip when it changes too.
    ///   - size: the type size; the flaps scale with it.
    public init(_ value: Int, of total: Int? = nil, size: Double = 10) {
        (self.value, self.total, self.size) = (value, total, size)
    }

    /// How wide it stands, for a row that chooses what fits before it draws.
    public nonisolated static func width(_ value: Int, of total: Int? = nil, size: Double = 10) -> Double {
        FlipDrawing(size: size, palette: .light).width(FlipCount(value, of: total))
    }

    public var body: some View {
        let drawing = FlipDrawing(size: size, palette: around.palette), count = FlipCount(value, of: total)
        let reduced = around.reduced
        Stage(event: count, surface: drawing) { old, new in
            return { _, _ in drawing.motion(from: old, to: new, reduced: reduced) }
        } rest: {
            StillDrawing(drawing.still(count)).frame(width: drawing.width(count), height: drawing.cell.height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(total.map { "\(value) of \($0)" } ?? String(value))
    }
}

/// A number, and what it counts up to.
package struct FlipCount: Equatable {
    package let value: Int
    package let total: Int?

    package init(_ value: Int, of total: Int? = nil) { (self.value, self.total) = (value, total) }
}

/// The flaps of a count, still and turning.
package struct FlipDrawing: Equatable {
    let size: Double
    let palette: VoicePalette

    package init(size: Double, palette: VoicePalette) { (self.size, self.palette) = (size, palette) }

    package var cell: CGSize { CGSize(width: Voice.Flip.cellWidth * size, height: Voice.Flip.cellHeight * size) }
    private var step: Double { cell.width + Voice.Flip.cellGap * size }
    private var corner: Double { Voice.Radius.cell * size / 10 }
    private var plate: VoiceColor { palette.ink.mixed(Voice.Flip.plateTint, over: palette.ground) }
    private var flap: VoiceColor { palette.ink.mixed(Voice.Flip.cellTint, over: palette.ground) }

    package func width(_ count: FlipCount) -> Double {
        (count.total.map { totalStart(count) + room($0) }) ?? room(count.value)
    }

    private func room(_ number: Int) -> Double { Double(String(number).count) * step }

    /// Between the two numbers, and never moving: a sign, where "of" would be a word beside them. It is drawn
    /// rather than typed: a typed slash hangs below the digits.
    private var slash: CGPath {
        let (foot, top) = (Voice.Flip.signRoom * size, -GlyphPath.digitHeight(size: size))
        let (lean, stroke) = (Voice.Flip.signLean * size, Voice.Flip.signStroke * size)
        let out = CGMutablePath()
        out.addLines(between: [
            CGPoint(x: foot, y: 0), CGPoint(x: foot + lean, y: top), CGPoint(x: foot + lean + stroke, y: top),
            CGPoint(x: foot + stroke, y: 0),
        ])
        out.closeSubpath()
        return out
    }
    /// Its own softness, not the palette's soft ink, which an app may set to its ink.
    private var signInk: VoiceColor { palette.ink.mixed(Voice.Flip.signTint, over: palette.ground) }
    private var signWidth: Double { (2 * Voice.Flip.signRoom + Voice.Flip.signLean + Voice.Flip.signStroke) * size }
    /// Before the first flap of a pair and after its sign, as the last flap's own gap is after it.
    private var gap: Double { Voice.Flip.cellGap * size }

    private func signStart(_ count: FlipCount) -> Double { gap + room(count.value) }
    private func totalStart(_ count: FlipCount) -> Double { signStart(count) + signWidth + gap }

    /// What the plate and the green fill: a point more than the flaps on each side.
    private func ground(_ count: FlipCount) -> CGRect {
        CGRect(x: 0, y: 0, width: width(count), height: cell.height).insetBy(dx: -1, dy: -1)
    }

    package func still(_ count: FlipCount) -> [Node] { housing(count) + nodes(from: count, to: count) }

    /// Both numbers flip. The green is for what was done: a total that moves alone leaves a grey trace.
    package func motion(from old: FlipCount, to new: FlipCount, reduced: Bool) -> Motion {
        let trace = Node.trace(old.value == new.value ? palette.inkSoft : palette.done, corner: Voice.Radius.count, in: ground(new))
        return Motion(housing(new) + [trace] + nodes(from: reduced ? new : old, to: new))
    }

    /// One plate behind a number and its total, so that the two read as one thing.
    private func housing(_ count: FlipCount) -> [Node] {
        count.total == nil ? [] : [Node(frame: ground(count), ground: plate, corner: Voice.Radius.count)]
    }

    /// "19/21", the digits that differ from `old`'s turning.
    private func nodes(from old: FlipCount, to new: FlipCount) -> [Node] {
        guard let total = new.total else { return flaps(from: String(old.value), to: String(new.value), at: 0) }
        let sign = CGRect(x: signStart(new), y: 0, width: signWidth, height: cell.height)
        return flaps(from: String(old.value), to: String(new.value), at: gap)
            + [.path(baseline(slash), fill: signInk, in: sign)]
            + flaps(from: old.total.map { String($0) } ?? "", to: String(total), at: totalStart(new))
    }

    private func flaps(from old: String, to new: String, at x: Double) -> [Node] {
        let after = Array(new)
        let before = Array(String(repeating: " ", count: max(0, after.count - old.count)) + old).suffix(after.count)
        return zip(before, after).enumerated().map { index, pair in
            let frame = CGRect(origin: CGPoint(x: x + Double(index) * step, y: 0), size: cell)
            return pair.0 == pair.1
                ? cellNode(pair.1, in: frame)
                : turning(from: pair.0, to: pair.1, in: frame, startMs: Double(after.count - 1 - index) * Voice.Flip.staggerMs)
        }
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

    private func cellNode(_ digit: Character, in frame: CGRect) -> Node {
        let whole = CGRect(origin: .zero, size: cell)
        return Node(frame: frame, ground: flap, corner: corner, children: [glyph(digit, in: whole), hairline])
    }

    /// The new digit is already there. The old top half falls over it, then the new lower half rises
    /// over the old one.
    private func turning(from old: Character, to new: Character, in frame: CGRect, startMs: Double) -> Node {
        let fall = Voice.Flip.fallMs, rise = Voice.Flip.riseMs
        var out = cellNode(new, in: frame)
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
