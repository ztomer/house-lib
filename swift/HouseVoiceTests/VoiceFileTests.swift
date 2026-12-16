import Foundation
@testable import HouseVoice
import Testing

/// The Swift side says what voice.toml says, read here without the generator.
struct VoiceFileTests {
    @Test func everySwiftValueIsTheFiles() throws {
        let file = try VoiceFile.read()
        let ours = Dictionary(uniqueKeysWithValues: Voice.every.map { ($0.path, $0.value) })
        for (path, value) in file.values { #expect(ours[path] == value, "\(path) differs from voice.toml") }
        #expect(ours.count == file.values.count, "Swift has a value the file does not")
        #expect(file.values.count > 70, "the reader lost the file")
    }

    @Test func everyLineAndPlaceIsTheFiles() throws {
        let file = try VoiceFile.read()
        #expect(Voice.lines == file.lines)
        #expect(VoicePlace.voiced.map(\.rawValue) == file.voiced)
        #expect(VoicePlace.plain.map(\.rawValue) == file.plain)
        #expect(VoicePlace.allCases == VoicePlace.voiced + VoicePlace.plain)
    }

    @Test func failuresMoneyAndPermissionsGetNoWords() {
        #expect(VoicePlace.plain == [.failure, .money, .permission])
        for place in VoicePlace.plain {
            #expect(Voice.lines(for: place).isEmpty)
            #expect(Voice.line(for: place) == nil)
            #expect(Voice.line(for: place, counted: true) == nil)
        }
        for place in VoicePlace.voiced { #expect(!Voice.lines(for: place).isEmpty, "\(place) has no words") }
    }

    @Test func aLineIsPickedByTheEventAndWraps() {
        #expect(Voice.line(for: .done)?.text == "all baked")
        #expect(Voice.line(for: .done, pick: Voice.lines(for: .done).count)?.text == "all baked")
        #expect(Voice.line(for: .done, pick: .min) != nil)
        #expect(Voice.line(for: .idle, counted: true)?.with(13) == "All quiet. 13 closed today.")
    }

    @Test func aColourKeepsItsChannels() {
        #expect(VoiceColor(0x3366_99FF).channels == [0.2, 0.4, 0.6, 1])
        let half = VoiceColor(0xFFFF_FFFF).mixed(0.5, over: VoiceColor(0x0000_00FF))
        #expect(half == VoiceColor(0x8080_80FF))
        #expect(VoicePalette.of(.dark) == .dark && VoicePalette.of(.light) == .light)
    }
}

/// The part of TOML that voice.toml uses.
struct VoiceFile {
    struct Unread: Error { let line: String }

    var values: [String: VoiceValue] = [:]
    var lines: [VoiceLine] = []
    var voiced: [String] = []
    var plain: [String] = []

    static func read() throws -> VoiceFile {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try VoiceFile(String(contentsOf: root.appending(path: "voice.toml"), encoding: .utf8))
    }

    init(_ text: String) throws {
        var section = ""
        var open: [String: String] = [:]
        for raw in text.split(separator: "\n") {
            let line = Self.uncommented(raw)
            if line.isEmpty { continue }
            if line.hasPrefix("[") {
                section = line.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
                continue
            }
            guard let equals = line.firstIndex(of: "=") else { throw Unread(line: line) }
            let key = line[..<equals].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: equals)...].trimmingCharacters(in: .whitespaces)
            switch (section, key) {
            case ("place", "voiced"): voiced = Self.strings(value)
            case ("place", "plain"): plain = Self.strings(value)
            case ("line", "places"):
                let places = Self.strings(value).compactMap(VoicePlace.init(rawValue:))
                lines.append(VoiceLine(text: open["text"] ?? "", plain: open["plain"] ?? "", places: places))
            case ("line", _): open[key] = Self.strings(value).first
            default:
                guard let read = Self.value(value) else { throw Unread(line: line) }
                values["\(section).\(key)"] = read
            }
        }
    }

    private static func uncommented(_ line: Substring) -> String {
        var quoted = false
        let end = line.indices.first { index in
            if line[index] == "\"" { quoted.toggle() }
            return line[index] == "#" && !quoted
        }
        return line[..<(end ?? line.endIndex)].trimmingCharacters(in: .whitespaces)
    }

    private static func strings(_ value: String) -> [String] {
        value.split(separator: "\"", omittingEmptySubsequences: false).enumerated().filter { !$0.offset.isMultiple(of: 2) }.map { String($0.element) }
    }

    private static func value(_ text: String) -> VoiceValue? {
        if let number = Double(text) { return .number(number) }
        if text.hasPrefix("\"#") {
            let digits = text.trimmingCharacters(in: CharacterSet(charactersIn: "\"#"))
            return UInt32(digits.count == 6 ? digits + "FF" : digits, radix: 16).map { .color(VoiceColor($0)) }
        }
        let points = text.trimmingCharacters(in: CharacterSet(charactersIn: "[]")).split(separator: ",")
            .compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        return points.count == 4 ? .curve(VoiceCurve(points[0], points[1], points[2], points[3])) : nil
    }
}
