// swift-tools-version: 6.0
import PackageDescription

// The sound engine, MIDI handling and sequencing. Pure Swift with no Apple
// frameworks, so it builds and tests on Linux as well as on iOS.
let package = Package(
    name: "SynthiaCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "SynthiaCore", targets: ["SynthiaCore"]),
    ],
    targets: [
        .target(name: "SynthiaCore"),
        .testTarget(name: "SynthiaCoreTests", dependencies: ["SynthiaCore"]),
    ],
    swiftLanguageModes: [.v5]
)
