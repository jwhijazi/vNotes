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
        .package(url: "https://github.com/Jud/kokoro-coreml.git", from: "0.11.0"),
        // Phonon 40M adds French, German, Spanish, and Arabic. The runtime is
        // MIT/Apache-2.0; the models are separate and downloaded on demand.
        .package(url: "https://github.com/gradium-ai/xn-ptts.git", from: "0.8.5"),
        // The model bundles are hosted as zips. This extracts them before
        // PhononModels validates and installs the bundle.
        .package(url: "https://github.com/weichsel/ZIPFoundation.git", from: "0.9.21")
    ],
    targets: [
        // Models, services and AppKit editor plumbing that are unit-testable.
        .target(name: "vNotesKit", dependencies: [
            .product(name: "KokoroCoreML", package: "kokoro-coreml"),
            .product(name: "ptts", package: "xn-ptts"),
            .product(name: "ZIPFoundation", package: "ZIPFoundation")
        ], resources: [
            .copy("Assistant/Logos")
        ]),
        // The shipping app: SwiftUI shell + views.
        .executableTarget(name: "vNotes", dependencies: ["vNotesKit"]),
        .testTarget(name: "vNotesTests", dependencies: ["vNotesKit"])
    ]
)
