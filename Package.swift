// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Darkroom",
    platforms: [.macOS(.v15)],
    targets: [
        // Findit's search engine (Subito, Vinted, relevance filter), copied from
        // ../Findit/Sources/ScovaCore so this app doesn't depend on a sibling repo.
        // Local changes: Site has juza/mpb/rce, VintedBrowser.read(_:script:site:) reads any page.
        .target(name: "ScovaCore", path: "Sources/ScovaCore"),
        // JuzaPhoto catalogue and spec pages, RCE Foto, MPB, eBay Browse API, archive models. No UI.
        .target(name: "DarkroomCore", dependencies: ["ScovaCore"], path: "Sources/DarkroomCore"),
        // Command-line front end: selftest over saved pages, live checks of each source.
        .executableTarget(name: "darkroom-cli", dependencies: ["DarkroomCore", "ScovaCore"], path: "Sources/darkroom-cli"),
        // The macOS app ("DarkroomApp": macOS file names ignore case next to the CLI).
        .executableTarget(name: "DarkroomApp", dependencies: ["DarkroomCore", "ScovaCore"], path: "Sources/Darkroom"),
    ],
    swiftLanguageModes: [.v5]
)
