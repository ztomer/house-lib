import SwiftUI

/// One line of words. When `text` changes, the old line leaves and the new one arrives.
///
/// Take the words from `Voice.line(for:)`: it offers none for a failure, money or a permission, which
/// stay plain.
public struct VoicedWords: View {
    let text: String
    let font: Font
    let color: VoiceColor?
    private let around = VoiceSurroundings()

    /// - Parameter color: nil is the palette's soft ink.
    public init(_ text: String, font: Font = .system(size: 10), color: VoiceColor? = nil) {
        (self.text, self.font, self.color) = (text, font, color)
    }

    public var body: some View {
        let drawing = WordsDrawing(font: font, color: color ?? around.palette.inkSoft)
        let reduced = around.reduced
        Stage(event: text, surface: drawing) { old, new in
            guard !reduced else { return nil }
            return { size, scale in drawing.motion(from: old, to: new, size: size, scale: scale) }
        } rest: {
            drawing.words(text)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

package struct WordsDrawing: Equatable {
    let font: Font
    let color: VoiceColor

    package init(font: Font, color: VoiceColor) { (self.font, self.color) = (font, color) }

    package func words(_ text: String) -> some View {
        Text(text).font(font).foregroundStyle(color.color).lineLimit(1)
    }

    /// The two lines as pictures, so that Core Animation fades them.
    @MainActor
    package func motion(from old: String, to new: String, size: CGSize, scale: CGFloat) -> Motion {
        var leaving = picture(old, size: size, scale: scale), arriving = picture(new, size: size, scale: scale)
        leaving?.opacity = 0
        leaving?.tracks = [Track(change: .opacity([1, 0]), lengthMs: Voice.Words.leaveMs)]
        arriving?.tracks = [Track(change: .opacity([0, 1]), startMs: Voice.Words.leaveMs, lengthMs: Voice.Words.arriveMs)]
        return Motion([leaving, arriving].compactMap(\.self))
    }

    @MainActor
    private func picture(_ text: String, size: CGSize, scale: CGFloat) -> Node? {
        let renderer = ImageRenderer(content: words(text))
        renderer.scale = scale
        renderer.proposedSize = ProposedViewSize(width: size.width, height: nil)
        guard let image = renderer.cgImage else { return nil }
        let drawn = CGSize(width: Double(image.width) / scale, height: Double(image.height) / scale)
        return Node(frame: CGRect(x: 0, y: (size.height - drawn.height) / 2, width: drawn.width, height: drawn.height), content: .image(image))
    }
}
