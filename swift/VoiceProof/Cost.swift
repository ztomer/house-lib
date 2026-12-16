import AppKit
import HouseVoice
import SwiftUI

/// What one event costs this process: the state change, the layers, the end. Each view lives in a
/// borderless window beyond every screen, so nobody sees it. The window server's own compositing is
/// not in the number.
@MainActor
enum Cost {
    @Observable
    final class Model { var events = 0 }

    private static let rounds = 10

    static func run() {
        NSApplication.shared.setActivationPolicy(.prohibited)
        row("planted: 20 ms of work", lasts: 100, host: Color.clear) { _ in spin(20) }
        let model = Model()
        func measured(_ name: String, _ lasts: Double, _ view: some View, _ motion: VoiceMotion = .full) {
            row(name, lasts: lasts, host: view.environment(\.voiceMotion, motion)) { _ in model.events += 1 }
        }
        measured("flip number", Voice.Trace.fadeMs, Flip(model: model))
        measured("flip number, reduced", Voice.Trace.fadeMs, Flip(model: model), .reduced)
        measured("filling bar", Voice.Fill.growMs + Voice.Fill.freshMs, Fill(model: model))
        measured("check", 300, Check(model: model))
        measured("phone, arrival and answer in turn", 1640, Phone(model: model))
        measured("confetti, large", Voice.Burst.largeMs, Party(model: model))
        measured("words", 320, Words(model: model))
        measured("trace", Voice.Trace.fadeMs, Tint(model: model))
    }

    private static func row(_ name: String, lasts ms: Double, host view: some View, event: (Int) -> Void) {
        let window = NSWindow(
            contentRect: CGRect(x: -30000, y: -30000, width: 240, height: 60), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: view.frame(width: 240, height: 60))
        window.contentView = host
        window.orderFrontRegardless()
        let wait = ms + 150
        pass(1000)
        let idle = spent { for _ in 0..<rounds { pass(wait) } }
        var layersAtEnd = 0, played = 0
        let busy = spent {
            for round in 0..<rounds {
                event(round)
                pass(60)
                played += count(in: host)
                pass(wait - 60)
                layersAtEnd += count(in: host)
            }
        }
        window.close()
        let each = (busy - idle) / Double(rounds)
        print(
            name.padding(toLength: 36, withPad: " ", startingAt: 0)
                + String(format: "%6.2f ms per event   idle %.2f ms/s   ", each, idle / (wait * Double(rounds)) * 1000)
                + "played \(played) of \(rounds), left over \(layersAtEnd)")
    }

    /// The motions now hosted under `view`.
    private static func count(in view: NSView) -> Int {
        (view is MotionNSView ? 1 : 0) + view.subviews.map(count).reduce(0, +)
    }

    private static func pass(_ ms: Double) { RunLoop.main.run(until: Date(timeIntervalSinceNow: ms / 1000)) }

    private static func spent(_ work: () -> Void) -> Double {
        let start = cpuMs()
        work()
        return cpuMs() - start
    }

    private static func cpuMs() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        func ms(_ time: timeval) -> Double { Double(time.tv_sec) * 1000 + Double(time.tv_usec) / 1000 }
        return ms(usage.ru_utime) + ms(usage.ru_stime)
    }

    private static func spin(_ ms: Double) {
        let end = cpuMs() + ms
        while cpuMs() < end {}
    }
}

private struct Flip: View {
    let model: Cost.Model
    var body: some View { FlipNumber(19 + model.events, of: 99) }
}

private struct Fill: View {
    let model: Cost.Model
    var body: some View { FillBar(Double(model.events % 100), of: 100).frame(width: 74) }
}

private struct Check: View {
    let model: Cost.Model
    @State private var done = false
    var body: some View {
        // back to running just before each event, without a motion, so that every event draws a check
        DrawnCheck(done: done).onChange(of: model.events) {
            done = false
            Task { done = true }
        }
    }
}

private struct Phone: View {
    let model: Cost.Model
    var body: some View { RingingPhone(needed: !model.events.isMultiple(of: 2)) }
}

private struct Party: View {
    let model: Cost.Model
    var body: some View { Confetti(small: 0, large: model.events) }
}

private struct Words: View {
    let model: Cost.Model
    var body: some View { VoicedWords("All quiet. \(model.events) closed today.") }
}

private struct Tint: View {
    let model: Cost.Model
    var body: some View { Color.clear.voiceTrace(on: model.events) }
}
