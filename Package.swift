// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "vNotes",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "vNotes", targets: ["vNotes"])
    ],
    dependencies: [
        // Neural text to speech. The Kokoro-82M weights are Apache-2.0. The
        // models are downloaded on demand and cached in Application Support,
        // so the shipped app stays small.
        .package(url: "https://github.com/Jud/kokoro-coreml.git", from: "0.11.0")
    ],
    targets: [
        // Models, services and AppKit editor plumbing that are unit-testable.
        .target(name: "vNotesKit", dependencies: [
            .product(name: "KokoroCoreML", package: "kokoro-coreml")
        ]),
        // The shipping app: SwiftUI shell + views.
        .executableTarget(name: "vNotes", dependencies: ["vNotesKit"]),
        // Dev tool that renders the app icon (.png set -> .icns).
        .executableTarget(name: "vnotes-icon"),
        .testTarget(name: "vNotesTests", dependencies: ["vNotesKit"])
    ]
)
