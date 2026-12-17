@testable import HouseVoice
import SwiftUI
import Testing
import VoiceBench

/// Every motion of the voice, drawn by Core Animation's own renderer at times the test names.
@MainActor
struct MotionTests {
    private let palettes = [("light", VoicePalette.light), ("dark", .dark)]
    private let scale = 2.0

    private func bench(_ motion: Motion, _ scene: VoiceScene, _ palette: VoicePalette) throws -> FrameRenderer {
        try #require(FrameRenderer(motion, size: scene.size, scale: scale, ground: palette.ground))
    }

    private func still(_ view: AnyView, _ scene: VoiceScene, _ palette: VoicePalette) throws -> Frame {
        try #require(Frame(view, size: scene.size, scale: scale, ground: palette.ground))
    }

    @Test func nothingAnimatesTwoSecondsAfterAnEvent() throws {
        for scene in VoiceScene.all(.light, scale: scale) {
            for motion in [scene.full, scene.reduced].compactMap(\.self) {
                #expect(motion.endMs > 0 && motion.endMs <= Voice.Motion.stillByMs, "\(scene.name) ends at \(motion.endMs) ms")
                let bench = try bench(motion, scene, .light)
                #expect(bench.nextChangeMs(after: 5) != nil, "\(scene.name) never starts")
                #expect(bench.nextChangeMs(after: 2000) == nil, "\(scene.name) still asks for frames at 2 s")
                #expect(bench.frame(atMs: 2000) == bench.frame(atMs: 60000), "\(scene.name) changes after 2 s")
            }
        }
    }

    /// The instrument above, on a motion that is too long.
    @Test func theBenchSeesAMotionThatOutlivesTheLimit() throws {
        let scene = try #require(VoiceScene.all(.light, scale: scale).first)
        let long = Track(change: .opacity([1, 0]), lengthMs: 2500)
        let node = Node(frame: CGRect(origin: .zero, size: scene.size), ground: VoicePalette.light.done, opacity: 0, tracks: [long])
        let bench = try bench(Motion([node]), scene, .light)
        #expect(bench.nextChangeMs(after: 2000) != nil)
        #expect(bench.frame(atMs: 2000) != bench.frame(atMs: 60000))
    }

    /// Core Animation's last frame is the picture SwiftUI then draws: no jump at the end, and one
    /// drawing in two renderers.
    @Test func everyMotionEndsOnTheStillView() throws {
        for (look, palette) in palettes {
            for scene in VoiceScene.all(palette, scale: scale) {
                let after = try still(scene.after, scene, palette)
                for motion in [scene.full, scene.reduced].compactMap(\.self) {
                    let off = try bench(motion, scene, palette).frame(atMs: 2000).difference(from: after, tolerance: 40)
                    #expect(off < 0.01, "\(look) \(scene.name): \(off) of the pixels jump at the end")
                }
            }
        }
    }

    @Test func everyMotionStartsFromWhatStoodBefore() throws {
        for scene in VoiceScene.all(.dark, scale: scale) where !scene.name.hasPrefix("flip") && scene.name != "trace" {
            // a layer's round edge is softer than a view's: up to 48 of 255 on the 10 pt mark, at no pixel out of place
            let off = try bench(scene.full, scene, .dark).frame(atMs: 0).difference(from: still(scene.before, scene, .dark), tolerance: 56)
            #expect(off < 0.01, "\(scene.name): \(off) of the pixels jump at the start")
        }
    }

    @Test func everyMotionShowsItselfOnTheWay() throws {
        for (look, palette) in palettes {
            for scene in VoiceScene.all(palette, scale: scale) {
                let bench = try bench(scene.full, scene, palette), after = try still(scene.after, scene, palette)
                let most = scene.moments.map { bench.frame(atMs: $0).difference(from: after, tolerance: 8) }.max() ?? 0
                #expect(most > 0.005, "\(look) \(scene.name) shows nothing between its start and its end")
            }
        }
    }

    @Test func nothingMovesInReducedMotion() {
        func moves(_ node: Node) -> Bool {
            node.tracks.contains { if case .opacity = $0.change { false } else { true } } || node.children.contains(where: moves)
        }
        for scene in VoiceScene.all(.light, scale: scale) {
            #expect(scene.reduced?.nodes.contains(where: moves) != true, "\(scene.name) moves in reduced motion")
            #expect(scene.name == "trace" || scene.name == "words" || scene.full.nodes.contains(where: moves), "\(scene.name) has no full form")
        }
    }

    /// Running, done and needed differ by shape: told apart with the colour gone.
    @Test func theMarksReadInGrey() throws {
        for (look, palette) in palettes {
            let check = CheckDrawing(size: 10, palette: palette), size = CGSize(width: 10, height: 10)
            let pictures = try [false, true].map {
                try #require(Frame(StillDrawing(check.still(done: $0)), size: size, scale: 4, ground: palette.ground)).silhouette(on: palette.ground)
            }
            let apart = zip(pictures[0], pictures[1]).count { $0 != $1 }
            #expect(Double(apart) > 0.2 * Double(pictures[0].count), "\(look): running and done have one shape")
        }
    }

    @Test func onlyTheDigitsThatChangedFlip() {
        func nodes(_ old: FlipCount, _ new: FlipCount) -> [Node] {
            FlipDrawing(size: 10, palette: .light).motion(from: old, to: new, reduced: false).nodes
        }
        func flaps(_ old: Int, _ new: Int) -> Int { nodes(FlipCount(old), FlipCount(new)).count { $0.children.count > 2 } }
        #expect(flaps(20, 21) == 1)
        #expect(flaps(19, 20) == 2)
        #expect(flaps(99, 100) == 3)
        #expect(flaps(100, 99) == 2)
        #expect(flaps(-1, 1) == 0)
        let more = nodes(FlipCount(19, of: 21), FlipCount(19, of: 22))
        #expect(more.map { $0.children.count > 2 } == [false, false, false, false, false, false, true], "a total that grew flips")
        #expect(nodes(FlipCount(19, of: 21), FlipCount(20, of: 22)).count == 7, "the plate, the trace, the sign and four flaps")
    }

    /// A count is "19/21", with no word between, and its two numbers look alike.
    @Test func aCountsTwoNumbersLookAlikeWithOnlyASignBetween() {
        let nodes = FlipDrawing(size: 10, palette: .light).still(FlipCount(19, of: 19))
        #expect(nodes.count == 6)
        let (plate, count, sign, total) = (nodes[0], nodes[1...2], nodes[3], nodes[4...5])
        #expect(nodes.dropFirst().allSatisfy { plate.frame.contains($0.frame) }, "one plate behind the pair")
        #expect(sign.frame.width < 7)
        #expect(sign.frame.minX >= count.map(\.frame.maxX).max() ?? .infinity)
        #expect(sign.frame.maxX <= total.map(\.frame.minX).min() ?? 0)
        #expect(zip(count, total).allSatisfy { $0.frame.size == $1.frame.size && $0.ground == $1.ground })
        #expect(FlipNumber.width(19, of: 19) == Double(total.map(\.frame.maxX).max() ?? 0) + 1)
    }

    /// The sign is the plate's, not a third digit: as tall as the digits, softer than they are even where an
    /// app's soft ink is its ink, and clear of the flaps on both sides.
    @Test func theSignBetweenTwoNumbersIsQuieterThanTheDigits() throws {
        func light(_ color: VoiceColor) -> Double {
            zip(color.channels, [0.2126, 0.7152, 0.0722]).reduce(0) { $0 + pow(($1.0 + 0.055) / 1.055, 2.4) * $1.1 }
        }
        func drawing(_ node: Node?) -> (path: CGPath, fill: VoiceColor)? {
            guard case let .path(path, fill?, _, _) = node?.content else { return nil }
            return (path, fill)
        }
        func contrast(_ one: VoiceColor, _ other: VoiceColor) -> Double {
            let (high, low) = (max(light(one), light(other)), min(light(one), light(other)))
            return (high + 0.05) / (low + 0.05)
        }
        for (look, stock) in palettes {
            var palette = stock
            palette.inkSoft = palette.ink
            for size in [10.0, 24] {
                let nodes = FlipDrawing(size: size, palette: palette).still(FlipCount(80, of: 80))
                let (plate, before, sign, after) = (nodes[0], nodes[2], nodes[3], nodes[4])
                let drawn = try #require(drawing(sign)), digit = try #require(drawing(before.children.first))
                let (slash, zero) = (drawn.path.boundingBoxOfPath, digit.path.boundingBoxOfPath)
                #expect(abs(slash.midY - zero.midY) < 0.02 * size && abs(slash.height - zero.height) < 0.04 * size,
                        "\(look) \(size): the sign stands \(slash.minY) to \(slash.maxY), a digit \(zero.minY) to \(zero.maxY)")
                let rooms = (sign.frame.minX + slash.minX - before.frame.maxX, after.frame.minX - sign.frame.minX - slash.maxX)
                #expect(abs(rooms.0 - rooms.1) < 0.01 && rooms.0 > 0.2 * size, "\(look) \(size): \(rooms) beside the sign")
                let ground = try #require(plate.ground)
                let (soft, strong) = (contrast(drawn.fill, ground), contrast(palette.ink, ground))
                #expect(soft >= 3 && soft < strong / 2, "\(look): the sign's contrast is \(soft), a digit's \(strong)")
            }
        }
    }

    /// A row plans its line in a plain value, off the main actor; the gate's warnings check is red where it cannot.
    @Test nonisolated func aRowMeasuresACountOffTheMainActor() {
        let (long, short) = (FlipNumber.width(119, of: 121), FlipNumber.width(19, of: 21))
        #expect(long > short)
    }

    @Test func aFillOutsideItsRangeStaysInTheBar() {
        let size = CGSize(width: 100, height: 5)
        func widths(_ value: Double, of total: Double) -> [Double] {
            FillDrawing(total: total, palette: .light).still(value, size: size).flatMap { $0.children }.map { Double($0.frame.width) }
        }
        #expect(widths(30, of: 21) == [100])
        #expect(widths(-1, of: 21) == [0])
        #expect(widths(1, of: 0) == [0])
    }

    @Test func smallBurstsCloseTogetherShareOne() {
        let gate = BurstGate()
        #expect(gate.admits(.small, at: 100))
        #expect(!gate.admits(.small, at: 109.9))
        #expect(gate.admits(.large, at: 109.9), "a large one always plays")
        #expect(!gate.admits(.small, at: 115))
        #expect(gate.admits(.small, at: 120))
    }

    @Test func aPhoneAlreadyGoneOrAlreadyRingingDoesNothing() {
        let phone = PhoneDrawing(palette: .light)
        let gone = PhoneCall(needed: false), here = PhoneCall(needed: true, reminders: 1)
        #expect(phone.motion(from: gone, to: PhoneCall(needed: false, reminders: 2), reduced: false) == nil)
        #expect(phone.motion(from: here, to: PhoneCall(needed: true, reminders: 0), reduced: false) == nil)
    }
}

extension Frame {
    /// Which pixels are drawn on at all.
    func silhouette(on ground: VoiceColor) -> [Bool] {
        let base = ground.channels.map { Int($0 * 255) }
        return stride(from: 0, to: rgba.count, by: 4).map { pixel in (0..<3).contains { abs(Int(rgba[pixel + $0]) - base[$0]) > 40 } }
    }
}
