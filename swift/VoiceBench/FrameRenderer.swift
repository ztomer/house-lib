import CoreGraphics
import HouseVoice
import Metal
import QuartzCore
import SwiftUI

/// Core Animation's own renderer into a texture, at a time the caller chooses: what a motion looks
/// like 300 ms in, or ten seconds after, with no window and no wait.
@MainActor
public final class FrameRenderer {
    private let renderer: CARenderer
    private let queue: any MTLCommandQueue
    private let texture: any MTLTexture
    private let size: CGSize
    private static let start: CFTimeInterval = 1000

    package init?(_ motion: Motion, size: CGSize, scale: CGFloat, ground: VoiceColor) {
        let wide = Int(size.width * scale), high = Int(size.height * scale)
        let shape = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: wide, height: high, mipmapped: false)
        shape.usage = [.renderTarget, .shaderRead]
        shape.storageMode = .shared
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let device = MTLCreateSystemDefaultDevice(),
            let queue = device.makeCommandQueue(), let texture = device.makeTexture(descriptor: shape)
        else { return nil }
        (self.queue, self.texture, self.size) = (queue, texture, CGSize(width: wide, height: high))
        renderer = CARenderer(mtlTexture: texture, options: [kCARendererColorSpace: space, kCARendererMetalCommandQueue: queue])
        let root = CALayer()
        root.bounds = CGRect(origin: .zero, size: self.size)
        root.position = CGPoint(x: self.size.width / 2, y: self.size.height / 2)
        root.backgroundColor = ground.cgColor
        let stage = motion.layer(size: size, start: Self.start, scale: scale)
        stage.anchorPoint = .zero
        stage.position = .zero
        stage.transform = CATransform3DMakeScale(scale, scale, 1)
        root.addSublayer(stage)
        renderer.layer = root
        renderer.bounds = root.bounds
        CATransaction.flush()
    }

    /// The layer tree being drawn.
    public var root: CALayer? { renderer.layer }

    /// The picture `ms` after the event.
    public func frame(atMs ms: Double) -> Frame {
        renderer.beginFrame(atTime: Self.start + ms / 1000, timeStamp: nil)
        renderer.addUpdate(renderer.bounds)
        renderer.render()
        renderer.endFrame()
        let wait = queue.makeCommandBuffer()
        wait?.commit()
        wait?.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: texture.width * texture.height * 4)
        texture.getBytes(&bytes, bytesPerRow: texture.width * 4, from: MTLRegionMake2D(0, 0, texture.width, texture.height), mipmapLevel: 0)
        for pixel in stride(from: 0, to: bytes.count, by: 4) { bytes.swapAt(pixel, pixel + 2) }
        // The texture's first row is y 0, which on macOS is the bottom of the layer.
        let line = texture.width * 4
        let upright = stride(from: bytes.count - line, through: 0, by: -line).flatMap { bytes[$0..<$0 + line] }
        return Frame(width: texture.width, height: texture.height, rgba: upright)
    }

    /// How long after the event Core Animation next wants a frame, asked at `ms`; nil when it wants
    /// none, ever: everything is still.
    public func nextChangeMs(after ms: Double) -> Double? {
        renderer.beginFrame(atTime: Self.start + ms / 1000, timeStamp: nil)
        renderer.render()
        renderer.endFrame()
        renderer.beginFrame(atTime: Self.start + ms / 1000, timeStamp: nil)
        let next = renderer.nextFrameTime()
        renderer.endFrame()
        return next.isFinite ? (next - Self.start) * 1000 : nil
    }
}

/// Pixels, 8 bits each of red, green, blue and alpha.
public struct Frame: Equatable {
    public let width, height: Int
    public let rgba: [UInt8]

    init(width: Int, height: Int, rgba: [UInt8]) { (self.width, self.height, self.rgba) = (width, height, rgba) }

    /// What SwiftUI draws for `view` on `ground`.
    @MainActor
    public init?(_ view: some View, size: CGSize, scale: CGFloat, ground: VoiceColor) {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height).background(ground.color))
        renderer.scale = scale
        guard let image = renderer.cgImage else { return nil }
        self.init(image)
    }

    public init?(_ image: CGImage) {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let whole = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let drawn: Void? = bytes.withUnsafeMutableBytes {
            Self.context($0.baseAddress, image.width, image.height)?.draw(image, in: whole)
        }
        guard drawn != nil else { return nil }
        self.init(width: image.width, height: image.height, rgba: bytes)
    }

    public var image: CGImage? {
        var bytes = rgba
        return bytes.withUnsafeMutableBytes { Self.context($0.baseAddress, width, height)?.makeImage() }
    }

    private static func context(_ bytes: UnsafeMutableRawPointer?, _ width: Int, _ height: Int) -> CGContext? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGContext(
            data: bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    /// The part of the pixels that differ from `other` by more than `tolerance` in some channel.
    public func difference(from other: Frame, tolerance: Int = 24) -> Double {
        guard width == other.width, height == other.height else { return 1 }
        let changed = stride(from: 0, to: rgba.count, by: 4).count { pixel in
            (pixel..<pixel + 3).contains { abs(Int(rgba[$0]) - Int(other.rgba[$0])) > tolerance }
        }
        return Double(changed) / Double(width * height)
    }
}
