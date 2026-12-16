// swift-tools-version:6.3
import PackageDescription

// HouseVoice: the design voice of voice.toml as SwiftUI views. The package sits at the root because
// SwiftPM takes a package by git tag only from a repository's root; everything Swift is under
// swift/, and cargo reads none of it.
//
// The values reach Swift as a generated source file, not as a bundled resource: an app assembled by
// hand from `swift build` would have to carry the resource bundle too, and Bundle.module stops the
// process when it is missing. Generated and committed, the package needs no build step.
let settings: [SwiftSetting] = [.swiftLanguageMode(.v6)]

let package = Package(
    name: "HouseVoice",
    platforms: [.macOS(.v14)],
    products: [.library(name: "HouseVoice", targets: ["HouseVoice"])],
    targets: [
        .target(name: "HouseVoice", path: "swift/HouseVoice", swiftSettings: settings),
        // Frames of a motion at a chosen time, without a window or a wait: for the tests and the proof.
        .target(name: "VoiceBench", dependencies: ["HouseVoice"], path: "swift/VoiceBench", swiftSettings: settings),
        // `swift run VoiceProof pictures DIR` and `swift run VoiceProof cost`.
        .executableTarget(
            name: "VoiceProof", dependencies: ["HouseVoice", "VoiceBench"], path: "swift/VoiceProof",
            swiftSettings: settings),
        .testTarget(
            name: "HouseVoiceTests", dependencies: ["HouseVoice", "VoiceBench"], path: "swift/HouseVoiceTests",
            swiftSettings: settings),
    ]
)
