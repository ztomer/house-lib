import QuartzCore
import SwiftUI

/// Where a node stands: what Core Animation calls its transform.
package struct Pose: Equatable {
    package var tilt = 0.0  // degrees about the horizontal axis
    package var turn = 0.0  // degrees in the plane, clockwise
    package var lift = 0.0  // points up
    package var scale = 1.0

    package init(tilt: Double = 0, turn: Double = 0, lift: Double = 0, scale: Double = 1) {
        (self.tilt, self.turn, self.lift, self.scale) = (tilt, turn, lift, scale)
    }

    var transform: CATransform3D {
        var out = CATransform3DMakeTranslation(0, -lift, 0)
        out = CATransform3DRotate(out, turn * .pi / 180, 0, 0, 1)
        out = CATransform3DRotate(out, tilt * .pi / 180, 1, 0, 0)
        return CATransform3DScale(out, scale, scale, 1)
    }
}

/// One change of one node over time. It plays once: there is no way to say "repeat".
package struct Track {
    package enum Change {
        case opacity([Double])
        case pose([Pose])
        case width([Double])
        case stroke([Double])
        case across([Double])
        case down([Double])
    }

    package var change: Change
    package var startMs = 0.0
    package var lengthMs: Double
    /// Where each value falls in the length, 0 to 1. Nil spreads them evenly.
    package var times: [Double]?
    /// One curve for all steps, or one per step. Empty is linear.
    package var curves: [VoiceCurve] = []
    /// Whether the first value already shows before the start.
    package var waits = true

    package var endMs: Double { startMs + lengthMs }
}

/// One drawn thing with what is in it. A still view and a motion draw the same nodes: SwiftUI draws
/// them at rest, Core Animation while they move, so the two cannot drift.
package struct Node {
    package enum Content {
        case none
        case path(CGPath, fill: VoiceColor?, stroke: VoiceColor?, width: Double)
        case image(CGImage)
    }

    package var frame: CGRect
    package var content = Content.none
    package var ground: VoiceColor?
    package var corner = 0.0
    /// Which ends carry the corner.
    package var corners: Edge.Set = [.top, .bottom]
    package var clips = false
    package var anchor = UnitPoint.center
    package var opacity = 1.0
    package var pose = Pose()
    /// Perspective for the children, in points.
    package var depth: Double?
    package var tracks: [Track] = []
    package var children: [Node] = []

    package var endMs: Double { (tracks.map(\.endMs) + children.map(\.endMs)).max() ?? 0 }

    package init(
        frame: CGRect, content: Content = .none, ground: VoiceColor? = nil, corner: Double = 0, corners: Edge.Set = [.top, .bottom],
        clips: Bool = false, anchor: UnitPoint = .center, opacity: Double = 1, depth: Double? = nil, tracks: [Track] = [],
        children: [Node] = []
    ) {
        (self.frame, self.content, self.ground, self.corner, self.corners) = (frame, content, ground, corner, corners)
        (self.clips, self.anchor, self.opacity, self.depth) = (clips, anchor, opacity, depth)
        (self.tracks, self.children) = (tracks, children)
    }

    static func path(_ path: CGPath, fill: VoiceColor? = nil, stroke: VoiceColor? = nil, width: Double = 0, in frame: CGRect) -> Node {
        Node(frame: frame, content: .path(path, fill: fill, stroke: stroke, width: width))
    }
}

/// One event's motion: nodes whose tracks have an end. The nodes' own values are the end state, so
/// whatever happens to the animations, what is left is right.
package struct Motion {
    package var nodes: [Node]
    /// When the last thing stops changing.
    package var endMs: Double { nodes.map(\.endMs).max() ?? 0 }

    package init(_ nodes: [Node]) { self.nodes = nodes }
}

// MARK: - At rest, in SwiftUI

/// Nodes as they stand, with no layer, timer or animation behind them.
package struct StillDrawing: View {
    let nodes: [Node]

    package init(_ nodes: [Node]) { self.nodes = nodes }

    package var body: some View {
        // Paths, not a Canvas: macOS wakes the process every three seconds for as long as a Canvas is shown.
        Color.clear.overlay(alignment: .topLeading) { StillNodes(nodes: nodes, outer: .identity) }
    }
}

extension Node {
    fileprivate var shape: Path {
        let top = corners.contains(.top) ? corner : 0, bottom = corners.contains(.bottom) ? corner : 0
        let radii = RectangleCornerRadii(topLeading: top, bottomLeading: bottom, bottomTrailing: bottom, topTrailing: top)
        return Path(roundedRect: CGRect(origin: .zero, size: frame.size), cornerRadii: radii, style: .circular)
    }

    /// The node's own points to its parent's, its pose taken about its anchor.
    fileprivate var placed: CGAffineTransform {
        let pivot = CGPoint(x: frame.width * anchor.x, y: frame.height * anchor.y)
        return CGAffineTransform(translationX: frame.minX + pivot.x, y: frame.minY + pivot.y - pose.lift)
            .rotated(by: pose.turn * .pi / 180).scaledBy(x: pose.scale, y: pose.scale).translatedBy(x: -pivot.x, y: -pivot.y)
    }
}

private struct StillNodes: View {
    let nodes: [Node], outer: CGAffineTransform

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(nodes.indices, id: \.self) { StillNode(node: nodes[$0], place: nodes[$0].placed.concatenating(outer)) }
        }
    }
}

/// The paths themselves are moved, never their views: a view lands on whole pixels, a path where it is drawn.
private struct StillNode: View {
    let node: Node, place: CGAffineTransform

    var body: some View {
        Group { if node.clips { drawn.clipShape(node.shape.applying(place)) } else { drawn } }.opacity(node.opacity)
    }

    private var drawn: some View {
        ZStack(alignment: .topLeading) {
            if let ground = node.ground { node.shape.applying(place).fill(ground.color) }
            switch node.content {
            case .none: EmptyView()
            case let .path(path, fill, stroke, width):
                if let fill { Path(path).applying(place).fill(fill.color) }
                if let stroke {
                    Path(path).strokedPath(StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)).applying(place).fill(stroke.color)
                }
            case let .image(image):
                Image(decorative: image, scale: 1).resizable().frame(width: node.frame.width, height: node.frame.height).transformEffect(place)
            }
            if !node.children.isEmpty { AnyView(StillNodes(nodes: node.children, outer: place)) }
        }
    }
}

// MARK: - Moving, in Core Animation

extension Motion {
    /// The motion as a layer tree that starts at `start` (layer time), y down, `size` large. The render
    /// server plays it; this process does nothing between the start and the end.
    @MainActor
    package func layer(size: CGSize, start: CFTimeInterval, scale: CGFloat) -> CALayer {
        let stage = CALayer()
        stage.isGeometryFlipped = true
        stage.frame = CGRect(origin: .zero, size: size)
        for node in nodes { stage.addSublayer(node.layer(start: start, scale: scale)) }
        return stage
    }
}

extension Node {
    @MainActor
    func layer(start: CFTimeInterval, scale: CGFloat) -> CALayer {
        let layer: CALayer
        switch content {
        case .none: layer = CALayer()
        case let .path(path, fill, stroke, width):
            let shape = CAShapeLayer()
            shape.path = path
            shape.fillColor = fill?.cgColor
            shape.strokeColor = stroke?.cgColor
            shape.lineWidth = width
            shape.lineCap = .round
            shape.lineJoin = .round
            layer = shape
        case let .image(image):
            layer = CALayer()
            layer.contents = image
        }
        layer.contentsScale = scale
        layer.anchorPoint = CGPoint(x: anchor.x, y: anchor.y)
        layer.bounds = CGRect(origin: .zero, size: frame.size)
        layer.position = CGPoint(x: frame.minX + frame.width * anchor.x, y: frame.minY + frame.height * anchor.y)
        layer.backgroundColor = ground?.cgColor
        layer.cornerRadius = corner
        layer.maskedCorners = [
            corners.contains(.top) ? [.layerMinXMinYCorner, .layerMaxXMinYCorner] : [],
            corners.contains(.bottom) ? [.layerMinXMaxYCorner, .layerMaxXMaxYCorner] : [],
        ]
        layer.masksToBounds = clips
        layer.opacity = Float(opacity)
        layer.transform = pose.transform
        if let depth { layer.sublayerTransform.m34 = -1 / depth }
        for track in tracks {
            let animation = track.animation(start: start)
            layer.add(animation, forKey: animation.keyPath)
        }
        for child in children { layer.addSublayer(child.layer(start: start, scale: scale)) }
        return layer
    }
}

extension Track {
    func animation(start: CFTimeInterval) -> CAKeyframeAnimation {
        let (key, values): (String, [Any]) =
            switch change {
            case let .opacity(values): ("opacity", values)
            case let .pose(poses): ("transform", poses.map { NSValue(caTransform3D: $0.transform) })
            case let .width(values): ("bounds.size.width", values)
            case let .stroke(values): ("strokeEnd", values)
            case let .across(values): ("position.x", values)
            case let .down(values): ("position.y", values)
            }
        let out = CAKeyframeAnimation(keyPath: key)
        out.values = values
        out.keyTimes = times?.map { NSNumber(value: $0) }
        let steps = curves.count == 1 ? Array(repeating: curves[0], count: values.count - 1) : curves
        out.timingFunctions = steps.map {
            CAMediaTimingFunction(controlPoints: Float($0.x1), Float($0.y1), Float($0.x2), Float($0.y2))
        }
        out.beginTime = start + startMs / 1000
        out.duration = lengthMs / 1000
        out.fillMode = waits ? .backwards : .removed
        return out
    }
}
