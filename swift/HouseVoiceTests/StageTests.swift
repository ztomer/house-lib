import AppKit
import SwiftUI
import Testing
import VoiceBench
@testable import HouseVoice

/// The views in a real AppKit host that is never put on a screen. No test waits: a motion is ended by
/// hand, as its last layer ends it.
@MainActor
struct StageTests {
    @Test func theNewestEventWins() {
        let play: Playhead.Plan = { _, _ in Motion([]) }
        var head = Playhead()
        head.event(play)
        let first = head.play?.id ?? 0
        head.event(play)
        head.ended(first)
        #expect(head.play?.id == first + 1, "a late end stopped the newer motion")
        head.ended(first + 1)
        #expect(head.play == nil)
        head.event(play)
        head.event(nil)
        #expect(head.play == nil, "a change without a motion ends the one before it")
        head.event(play)
        head.cut()
        #expect(head.play == nil)
    }

    /// A Canvas on screen wakes the process every three seconds with nothing to draw (215 wakeups in ten minutes
    /// against 22), so what stands still is paths.
    @Test func whatStandsStillIsNoCanvas() {
        #expect(String(reflecting: type(of: StillDrawing([]).body)).contains("Canvas") == false)
        #expect(String(reflecting: type(of: Canvas { _, _ in })).contains("Canvas"), "the check cannot see a Canvas")
    }

    @Test func nothingPlaysOnFirstAppearance() {
        let views: [AnyView] = [
            AnyView(FlipNumber(19, of: 21)), AnyView(FillBar(19, of: 21)), AnyView(DrawnCheck(done: true)),
            AnyView(RingingPhone(needed: true)), AnyView(Confetti(small: 3, large: 1)), AnyView(VoicedWords("all baked")),
            AnyView(Color.clear.voiceTrace(on: 1)),
        ]
        for view in views { #expect(Host(view).motions.isEmpty) }
    }

    @Test func everyViewPlaysItsEventOnceAndLeavesNoLayerBehind() {
        func check(_ name: String, _ before: some View, _ after: some View) {
            let host = Host(AnyView(before))
            host.show(AnyView(after))
            #expect(host.motions.count == 1, "\(name) does not play")
            #expect(host.animations > 0, "\(name) has no animation")
            host.finish()
            #expect(host.motions.isEmpty, "\(name) leaves its layers")
            #expect(host.animations == 0)
            host.show(AnyView(after))
            #expect(host.motions.isEmpty, "\(name) plays without an event")
        }
        check("flip", Switch(a: FlipNumber(19)), Switch(a: FlipNumber(20)))
        check("flip the total", Switch(a: FlipNumber(19, of: 21)), Switch(a: FlipNumber(19, of: 22)))
        check("fill", Switch(a: FillBar(1, of: 3)), Switch(a: FillBar(2, of: 3)))
        check("check", Switch(a: DrawnCheck(done: false)), Switch(a: DrawnCheck(done: true)))
        check("phone", Switch(a: RingingPhone(needed: false)), Switch(a: RingingPhone(needed: true)))
        check("answer", Switch(a: RingingPhone(needed: true)), Switch(a: RingingPhone(needed: false)))
        check("confetti", Switch(a: Confetti(small: 1)), Switch(a: Confetti(small: 2)))
        check("words", Switch(a: VoicedWords("idle")), Switch(a: VoicedWords("all baked")))
        check("trace", Switch(a: Color.clear.voiceTrace(on: 1)), Switch(a: Color.clear.voiceTrace(on: 2)))
    }

    @Test func aTripleEventEndsOnTheRightValue() throws {
        let host = Host(FlipNumber(19, of: 23))
        for value in [20, 21, 22] { host.show(FlipNumber(value, of: 23)) }
        #expect(host.motions.count == 1, "motions queue")
        host.finish()
        let right = try #require(Host(FlipNumber(22, of: 23)).picture)
        let wrong = try #require(Host(FlipNumber(21, of: 23)).picture)
        let ours = try #require(host.picture)
        #expect(ours.difference(from: right) == 0)
        #expect(ours.difference(from: wrong) > 0, "the picture cannot tell 21 from 22")
    }

    @Test func aSharedBurstGoesOnAndALargeOneTakesOver() {
        func confetti(_ small: Int, _ large: Int, at time: TimeInterval) -> Confetti { Confetti(small: small, large: large) { time } }
        let host = Host(confetti(0, 0, at: 100))
        host.show(confetti(1, 0, at: 100))
        let first = host.motions.first
        #expect(first != nil)
        host.show(confetti(2, 0, at: 100.2))
        #expect(host.motions.first === first, "a second small event cut the burst it shares")
        host.show(confetti(2, 1, at: 100.4))
        #expect(host.motions.count == 1 && host.motions.first !== first)
    }

    @Test func aStepBackAndAReminderUnderReducedMotionAreStill() {
        let bar = Host(FillBar(2, of: 3))
        bar.show(FillBar(1, of: 3))
        #expect(bar.motions.isEmpty)
        let phone = Host(RingingPhone(needed: true).environment(\.voiceMotion, .reduced))
        phone.show(RingingPhone(needed: true, reminders: 1).environment(\.voiceMotion, .reduced))
        #expect(phone.motions.isEmpty)
    }

    @Test func anAppsOwnMotionSettingOutranksTheSystems() {
        #expect(VoiceMotion.system.isReduced(true) && !VoiceMotion.system.isReduced(false))
        #expect(VoiceMotion.reduced.isReduced(false) && !VoiceMotion.full.isReduced(true))
    }

    @Test func aNewGroundOrANewSizeEndsTheMotion() {
        let host = Host(FlipNumber(19).environment(\.voicePalette, .light))
        host.show(FlipNumber(20).environment(\.voicePalette, .light))
        #expect(host.motions.count == 1)
        host.show(FlipNumber(20).environment(\.voicePalette, .dark))
        #expect(host.motions.isEmpty)

        let bar = Host(FillBar(1, of: 3))
        bar.show(FillBar(2, of: 3))
        #expect(bar.motions.count == 1)
        bar.resize(CGSize(width: 100, height: 60))
        #expect(bar.motions.isEmpty)
    }

    @Test func anAbsentPhoneTakesNoRoom() {
        #expect(NSHostingView(rootView: RingingPhone(needed: false)).fittingSize == .zero)
        #expect(NSHostingView(rootView: RingingPhone(needed: true)).fittingSize == CGSize(width: 48, height: 48))
    }

    /// The bench flips its rows; this says the app's own host is the right way up too.
    @Test func theHostDrawsTheRightWayUp() throws {
        let drawing = PhoneDrawing(palette: .light), size = CGSize(width: 48, height: 48)
        let view = MotionNSView(play: .init(id: 1) { _, _ in Motion(drawing.still) }, ended: {})
        view.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: true)
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        let drawn = try #require(view.drawn()), want = try #require(Host(StillDrawing(drawing.still), size: size).picture)
        #expect(drawn.difference(from: want, tolerance: 60) < 0.02)
        #expect(view.hitTest(.zero) == nil)
    }

    @Test func aPaintedPhoneStandsWhereTheDrawnOneDoes() throws {
        let red = try #require(Frame(Color.red, size: CGSize(width: 48, height: 48), scale: 1, ground: VoicePalette.light.ground)?.image)
        let art = PhoneArt.painted(body: red, handset: red, pivot: .center)
        let picture = try #require(Host(RingingPhone(needed: true, art: art), size: CGSize(width: 48, height: 48)).picture)
        let middle = picture.rgba.count / 2 + picture.width * 2
        #expect(picture.rgba[middle] > 200 && picture.rgba[middle + 1] < 100)
    }
}

/// Gives both states of a view one identity.
private struct Switch<Content: View>: View {
    let a: Content
    var body: some View { a }
}

@MainActor
private final class Host {
    private let window: NSWindow
    private let view: NSHostingView<AnyView>

    init(_ root: some View, size: CGSize = CGSize(width: 240, height: 60)) {
        view = NSHostingView(rootView: Self.framed(root))
        view.frame = CGRect(origin: .zero, size: size)
        window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = view
        settle()
    }

    private static func framed(_ root: some View) -> AnyView {
        AnyView(root.frame(maxWidth: .infinity, maxHeight: .infinity).environment(\.colorScheme, .light))
    }

    func show(_ root: some View) {
        view.rootView = Self.framed(root)
        settle()
    }

    func resize(_ size: CGSize) {
        window.setContentSize(size)
        settle()
    }

    func finish() {
        motions.forEach { $0.finish() }
        settle()
    }

    /// An event is one update, the motion it starts the next.
    private func settle() {
        for _ in 0..<4 { view.layoutSubtreeIfNeeded() }
    }

    var motions: [MotionNSView] { view.all.compactMap { $0 as? MotionNSView } }

    var animations: Int {
        func count(_ layer: CALayer) -> Int { (layer.animationKeys()?.count ?? 0) + (layer.sublayers ?? []).map(count).reduce(0, +) }
        return motions.compactMap(\.layer).map(count).reduce(0, +)
    }

    var picture: Frame? { view.drawn() }
}

extension NSView {
    fileprivate var all: [NSView] { [self] + subviews.flatMap(\.all) }

    fileprivate func drawn() -> Frame? {
        guard let picture = bitmapImageRepForCachingDisplay(in: bounds) else { return nil }
        cacheDisplay(in: bounds, to: picture)
        return picture.cgImage.flatMap(Frame.init)
    }
}
