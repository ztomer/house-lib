import SwiftUI

extension Node {
    /// The tint left behind a changed thing, gone at its end.
    static func trace(_ color: VoiceColor, corner: Double, in frame: CGRect) -> Node {
        Node(
            frame: frame, ground: color, corner: corner, opacity: 0,
            tracks: [Track(change: .opacity([Voice.Trace.tint, 0]), lengthMs: Voice.Trace.fadeMs)])
    }
}

/// Which state's colour a trace takes.
public enum VoiceState: Equatable, Sendable {
    case done, wait, failed

    func color(in palette: VoicePalette) -> VoiceColor {
        switch self {
        case .done: palette.done
        case .wait: palette.wait
        case .failed: palette.failed
        }
    }
}

extension View {
    /// Tints the ground behind this view for a moment when `event` changes. It plays in reduced motion
    /// too: it is the trace that says what changed to someone who looked away.
    public func voiceTrace(_ state: VoiceState = .done, on event: some Equatable, corner: Double = Voice.Radius.row) -> some View {
        background { TraceView(state: state, event: event, corner: corner) }
    }
}

struct TraceView<Event: Equatable>: View {
    let state: VoiceState
    let event: Event
    let corner: Double
    private let around = VoiceSurroundings()

    init(state: VoiceState, event: Event, corner: Double) {
        (self.state, self.event, self.corner) = (state, event, corner)
    }

    var body: some View {
        let color = state.color(in: around.palette)
        Stage(event: event, surface: color) { _, _ in
            return { size, _ in TraceDrawing.motion(color, corner: corner, size: size) }
        } rest: {
            Color.clear
        }
        .accessibilityHidden(true)
    }
}

package enum TraceDrawing {
    package static func motion(_ color: VoiceColor, corner: Double, size: CGSize) -> Motion {
        Motion([.trace(color, corner: corner, in: CGRect(origin: .zero, size: size))])
    }
}
