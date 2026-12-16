import AppKit
import SwiftUI

/// Which motion is on, if any. The newest event wins: it ends the one before it, and nothing queues.
package struct Playhead {
    /// What to play, once the size and the screen's scale are known.
    package typealias Plan = @MainActor (CGSize, CGFloat) -> Motion

    package struct Play {
        package let id: Int
        package let motion: Plan
    }

    package private(set) var play: Play?
    private var last = 0

    package init() {}

    /// A new event, with its motion, or nil when it changes without one.
    package mutating func event(_ motion: Plan?) {
        last += 1
        play = motion.map { Play(id: last, motion: $0) }
    }

    /// The end of motion `id`. A late end of an older one says nothing about the newest.
    package mutating func ended(_ id: Int) {
        if play?.id == id { play = nil }
    }

    /// The surface changed under the motion: straight to the end state.
    package mutating func cut() { play = nil }
}

/// A view at rest that plays a motion over itself when its event changes, and only then: never when it
/// first appears. While the motion plays the rest view keeps the layout but is not drawn; afterwards
/// the motion's layers are gone.
struct Stage<Event: Equatable, Surface: Equatable, Rest: View>: View {
    let event: Event
    /// What the drawing depends on besides the event. A change of it ends a motion at once.
    let surface: Surface
    /// Nothing to show at rest, so no room is taken either.
    var absent = false
    /// What playing `old` to `new` looks like in a given size and scale, or nil for no motion.
    let motion: (_ old: Event, _ new: Event) -> Playhead.Plan?
    @ViewBuilder let rest: Rest

    @State private var head = Playhead()

    var body: some View {
        ZStack {
            if !absent || head.play != nil {
                rest
                    .opacity(head.play == nil ? 1 : 0)
                    .overlay {
                        if let play = head.play {
                            MotionView(play: play) { head.ended(play.id) }.id(play.id)
                        }
                    }
            }
        }
        .onChange(of: event) { old, new in head.event(motion(old, new)) }
        .onChange(of: surface) { head.cut() }
    }
}

/// Hosts one motion's layers for as long as it plays.
struct MotionView: NSViewRepresentable {
    let play: Playhead.Play
    let ended: @MainActor () -> Void

    func makeNSView(context _: Context) -> MotionNSView { MotionNSView(play: play, ended: ended) }
    func updateNSView(_: MotionNSView, context _: Context) {}
}

package final class MotionNSView: NSView {
    private let play: Playhead.Play
    private let ended: @MainActor () -> Void
    private var playedSize: CGSize?

    init(play: Playhead.Play, ended: @escaping @MainActor () -> Void) {
        (self.play, self.ended) = (play, ended)
        super.init(frame: .zero)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) { nil }

    /// Straight to the end, as the next event or a resize does it.
    package func finish() { ended() }

    /// The surface under a motion gets every click.
    override package func hitTest(_: NSPoint) -> NSView? { nil }

    override package func layout() {
        super.layout()
        guard let window, let layer, !bounds.isEmpty, playedSize != bounds.size else { return }
        guard playedSize == nil else { return finish() }  // resized under the motion
        playedSize = bounds.size
        let scale = window.backingScaleFactor
        CATransaction.begin()
        CATransaction.setCompletionBlock { [ended] in MainActor.assumeIsolated { ended() } }
        let start = layer.convertTime(CACurrentMediaTime(), from: nil)
        layer.addSublayer(play.motion(bounds.size, scale).layer(size: bounds.size, start: start, scale: scale))
        CATransaction.commit()
    }
}
