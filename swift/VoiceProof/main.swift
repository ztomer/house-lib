import AppKit

// The proof of the voice, outside the test run because a person looks at it:
//   swift run VoiceProof pictures DIR   every view at rest, moving and reduced; light, dark, grey
//   swift run VoiceProof cost           this process's CPU for one event of each motion
let arguments = CommandLine.arguments.dropFirst()
switch arguments.first {
case "pictures":
    guard let directory = arguments.dropFirst().first else { fatal("pictures needs a directory") }
    try Pictures.write(to: URL(fileURLWithPath: directory))
case "cost":
    Cost.run()
default:
    fatal("usage: VoiceProof pictures DIR | cost")
}

func fatal(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(2)
}
