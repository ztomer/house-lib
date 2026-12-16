import AppKit
import HouseVoice
import SwiftUI
import VoiceBench

/// One sheet per ground: a row per event, with what stood before, four moments, the end, and the
/// reduced form at its start and end.
@MainActor
enum Pictures {
    private static let gap = 8.0
    private static let name = 72.0
    private static let room = 26.0

    static func write(to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for (look, palette) in [("light", VoicePalette.light), ("dark", .dark)] {
            for (zoom, scale) in [("close", 4.0), ("real", 2.0)] {
                let scenes = VoiceScene.all(palette, scale: scale)
                for (part, scenes) in [("marks", scenes.filter { $0.size.width < 130 }), ("wide", scenes.filter { $0.size.width >= 130 })] {
                    let sheet = try sheet(scenes, palette, scale: scale)
                    try save(sheet, to: directory.appending(path: "\(part)-\(look)-\(zoom).png"))
                    if zoom == "close" { try save(grey(sheet), to: directory.appending(path: "\(part)-\(look)-grey.png")) }
                }
            }
        }
    }

    private static func sheet(_ scenes: [VoiceScene], _ palette: VoicePalette, scale: Double) throws -> CGImage {
        let cells = scenes.map { row(of: $0, palette, scale: scale) }
        let widths = scenes.map { name + (max($0.size.width, room) + gap) * 8 + gap }
        let width = widths.max() ?? 0, height = scenes.map { $0.size.height + gap + 10 }.reduce(gap, +)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: Int(width * scale), height: Int(height * scale), bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw CocoaError(.fileWriteUnknown) }
        context.scaleBy(x: scale, y: scale)
        context.setFillColor(palette.ground.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        var top = height - gap
        for (scene, cells) in zip(scenes, cells) {
            top -= 10
            label(scene.name, at: CGPoint(x: gap, y: top - scene.size.height / 2), palette.ink, context)
            for (index, cell) in cells.enumerated() {
                let left = name + Double(index) * (max(scene.size.width, room) + gap)
                label(cell.title, at: CGPoint(x: left, y: top + 2), palette.inkSoft, context)
                let box = CGRect(x: left, y: top - scene.size.height, width: scene.size.width, height: scene.size.height)
                if let image = cell.frame?.image { context.draw(image, in: box) }
                context.setStrokeColor(palette.edge.cgColor)
                context.setLineWidth(0.25)
                context.stroke(box.insetBy(dx: -0.5, dy: -0.5))
            }
            top -= scene.size.height + gap
        }
        guard let image = context.makeImage() else { throw CocoaError(.fileWriteUnknown) }
        return image
    }

    private static func row(of scene: VoiceScene, _ palette: VoicePalette, scale: Double) -> [(title: String, frame: Frame?)] {
        func still(_ view: AnyView) -> Frame? { Frame(view, size: scene.size, scale: scale, ground: palette.ground) }
        func at(_ ms: Double, _ motion: Motion) -> Frame? {
            FrameRenderer(motion, size: scene.size, scale: scale, ground: palette.ground)?.frame(atMs: ms)
        }
        return [("rest", still(scene.before))] + scene.moments.map { ("\(Int($0)) ms", at($0, scene.full)) }
            + [
                ("2 s", at(2000, scene.full)),
                ("reduced", scene.reduced.map { at(75, $0) } ?? still(scene.after)), ("still", still(scene.after)),
            ]
    }

    private static func label(_ text: String, at place: CGPoint, _ color: VoiceColor, _ context: CGContext) {
        let font = NSFont.systemFont(ofSize: 5.5)
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor(cgColor: color.cgColor) ?? .black]))
        context.textPosition = place
        CTLineDraw(line, context)
    }

    private static func grey(_ image: CGImage) throws -> CGImage {
        guard let space = CGColorSpace(name: CGColorSpace.genericGrayGamma2_2),
            let context = CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { throw CocoaError(.fileWriteUnknown) }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard let out = context.makeImage() else { throw CocoaError(.fileWriteUnknown) }
        return out
    }

    private static func save(_ image: CGImage, to file: URL) throws {
        guard let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try png.write(to: file)
        print("wrote \(file.lastPathComponent)")
    }
}
