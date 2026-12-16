import SwiftUI

/// Someone needs the user. The phone arrives, rings twice, then waits without moving, its handset
/// lifted. When `needed` turns false the handset is picked up and the phone leaves.
///
/// Keep the view in place and turn `needed` on: a phone that is there from the start does not ring.
/// The one reminder is the app's to send, by raising `reminders` after `Voice.Ring.remindAfterMs`, so
/// that no timer lives in a view.
public struct RingingPhone: View {
    let needed: Bool
    let reminders: Int
    let art: PhoneArt
    let label: String
    let answer: @MainActor () -> Void
    private let around = VoiceSurroundings()

    public init(
        needed: Bool, reminders: Int = 0, art: PhoneArt = .drawn, label: String = "Needs you. Click to answer.",
        answer: @escaping @MainActor () -> Void = {}
    ) {
        (self.needed, self.reminders, self.art, self.label, self.answer) = (needed, reminders, art, label, answer)
    }

    public var body: some View {
        let drawing = PhoneDrawing(art: art, palette: around.palette)
        let reduced = around.reduced
        Button(action: answer) {
            Stage(event: PhoneCall(needed: needed, reminders: reminders), surface: drawing, absent: !needed) { old, new in
                guard let motion = drawing.motion(from: old, to: new, reduced: reduced) else { return nil }
                return { _, _ in motion }
            } rest: {
                StillDrawing(needed ? drawing.still : []).frame(width: PhoneDrawing.side, height: PhoneDrawing.side)
                    .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .disabled(!needed)
        .accessibilityLabel(label)
        .accessibilityHidden(!needed)
    }
}

/// What the phone looks like: the plain drawing, or two pictures of the same size, one of the phone
/// and one of its handset.
public struct PhoneArt: Equatable {
    let painted: Painted?

    struct Painted: Equatable {
        let body, handset: CGImage
        let pivot: UnitPoint
    }

    public static var drawn: PhoneArt { PhoneArt(painted: nil) }

    /// - Parameter pivot: the middle of the handset in its picture; it turns about that point.
    public static func painted(body: CGImage, handset: CGImage, pivot: UnitPoint) -> PhoneArt {
        PhoneArt(painted: Painted(body: body, handset: handset, pivot: pivot))
    }
}

package struct PhoneCall: Equatable {
    let needed: Bool
    let reminders: Int

    package init(needed: Bool, reminders: Int = 0) { (self.needed, self.reminders) = (needed, reminders) }
}

package struct PhoneDrawing: Equatable {
    package static let side = 48.0
    let art: PhoneArt
    let palette: VoicePalette

    package init(art: PhoneArt = .drawn, palette: VoicePalette) { (self.art, self.palette) = (art, palette) }

    private static let frame = CGRect(x: 0, y: 0, width: side, height: side)
    private static let rest = Pose(turn: Voice.Ring.restDegrees, lift: Voice.Ring.restLift)

    private func phone(handset: [Track] = [], arcs: [Track] = [], whole: [Track] = []) -> Node {
        var lifted = handsetNode
        lifted.pose = Self.rest
        lifted.tracks = handset
        var sound = Self.arcs(palette.wait)
        sound.opacity = 0
        sound.tracks = arcs
        return Node(frame: Self.frame, tracks: whole, children: [bodyNode, lifted] + (arcs.isEmpty ? [] : [sound]))
    }

    package var still: [Node] { [phone()] }

    /// Nil when the change has no motion: a reminder in reduced motion, or a phone already gone.
    package func motion(from old: PhoneCall, to new: PhoneCall, reduced: Bool) -> Motion? {
        switch (old.needed, new.needed) {
        case (false, true): Motion([reduced ? fadingIn : arriving])
        case (true, false): reduced ? nil : Motion([leaving])
        case (true, true) where new.reminders > old.reminders && !reduced: Motion([ringing(1, after: 0)])
        default: nil
        }
    }

    private var fadingIn: Node {
        phone(whole: [Track(change: .opacity([0, 1]), lengthMs: Voice.Ring.reducedFadeMs)])
    }

    private var arriving: Node {
        let length = Voice.Ring.arriveMs, curve = [Voice.Curve.settle]
        var out = ringing(Int(Voice.Ring.rings), after: length)
        out.tracks = [
            Track(change: .pose([Pose(scale: Voice.Ring.arriveScale), Pose()]), lengthMs: length, curves: curve),
            Track(change: .opacity([0, 1]), lengthMs: length, curves: [Voice.Curve.arrive]),
        ]
        return out
    }

    private var leaving: Node {
        let up = Pose(turn: Voice.Ring.answerDegrees, lift: Voice.Ring.answerLift)
        var out = phone(
            handset: [Track(change: .pose([Self.rest, up]), lengthMs: Voice.Ring.answerMs, curves: [Voice.Curve.arrive])],
            whole: [Track(change: .opacity([1, 0]), startMs: Voice.Ring.answerMs, lengthMs: Voice.Ring.leaveMs)])
        out.children[1].pose = up
        out.opacity = 0
        return out
    }

    /// `count` rings with a pause between, as one track each for the handset and the arcs.
    private func ringing(_ count: Int, after startMs: Double) -> Node {
        let swing = Voice.Ring.swingMs, pause = Voice.Ring.pauseMs, swings = Int(Voice.Ring.swings)
        let length = Double(count) * swing + Double(count - 1) * pause
        var poses: [Pose] = [], swingTimes: [Double] = [], loud: [Double] = [], loudTimes: [Double] = []
        for ring in 0..<count {
            let begin = Double(ring) * (swing + pause)
            for half in 0...swings {
                let left = Voice.Ring.swingFloor + (1 - Voice.Ring.swingFloor) * (1 - Double(half) / Double(swings))
                let turn = (half.isMultiple(of: 2) ? 1 : -1) * Voice.Ring.swingDegrees * left
                let atRest = half == 0 || half == swings
                poses.append(atRest ? Self.rest : Pose(turn: turn, lift: Voice.Ring.restLift))
                swingTimes.append((begin + swing * Double(half) / Double(swings)) / length)
            }
            loud += [0, 1, 1, 0]
            loudTimes += [0, 0.15, 0.8, 1].map { (begin + swing * $0) / length }
        }
        return phone(
            handset: [Track(change: .pose(poses), startMs: startMs, lengthMs: length, times: swingTimes, waits: false)],
            arcs: [Track(change: .opacity(loud), startMs: startMs, lengthMs: length, times: loudTimes, waits: false)])
    }

    // The plain drawing, on a 48 point square.

    private var bodyNode: Node {
        if let painted = art.painted { return Node(frame: Self.frame, content: .image(painted.body)) }
        let body = CGMutablePath()
        body.move(to: CGPoint(x: 14, y: 24))
        body.addQuadCurve(to: CGPoint(x: 34, y: 24), control: CGPoint(x: 24, y: 16))
        body.addLine(to: CGPoint(x: 40, y: 41))
        body.addLine(to: CGPoint(x: 8, y: 41))
        body.closeSubpath()
        let dial = CGPath(ellipseIn: CGRect(x: 16.5, y: 24.5, width: 15, height: 15), transform: nil)
        let holes = CGMutablePath()
        for hole in 0..<10 {
            let angle = Double(hole * 30 - 60) * .pi / 180
            holes.addEllipse(in: CGRect(x: 23 + 5 * cos(angle), y: 31 + 5 * sin(angle), width: 2, height: 2))
        }
        return Node(
            frame: Self.frame,
            children: [
                .path(body, fill: palette.ink.mixed(0.82, over: palette.ground), in: Self.frame),
                .path(dial, fill: palette.ground, in: Self.frame),
                .path(holes, fill: palette.ink, in: Self.frame),
            ])
    }

    private var handsetNode: Node {
        if let painted = art.painted {
            return Node(frame: Self.frame, content: .image(painted.handset), anchor: painted.pivot)
        }
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 6, y: 21))
        path.addCurve(to: CGPoint(x: 42, y: 21), control1: CGPoint(x: 4, y: 8), control2: CGPoint(x: 44, y: 8))
        path.addLine(to: CGPoint(x: 34, y: 22.5))
        path.addLine(to: CGPoint(x: 32.5, y: 17.5))
        path.addQuadCurve(to: CGPoint(x: 15.5, y: 17.5), control: CGPoint(x: 24, y: 15))
        path.addLine(to: CGPoint(x: 14, y: 22.5))
        path.closeSubpath()
        let box = path.boundingBoxOfPath
        var out = Node.path(path, fill: palette.ink, in: Self.frame)
        out.anchor = UnitPoint(x: box.midX / Self.side, y: box.midY / Self.side)
        return out
    }

    private static func arcs(_ color: VoiceColor) -> Node {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 6, y: 8))
        path.addQuadCurve(to: CGPoint(x: 4, y: 19), control: CGPoint(x: 2, y: 13))
        path.move(to: CGPoint(x: 42, y: 8))
        path.addQuadCurve(to: CGPoint(x: 44, y: 19), control: CGPoint(x: 46, y: 13))
        return .path(path, stroke: color, width: 1.5, in: frame)
    }
}
