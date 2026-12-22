// swift-tools-version: 6.2

import PackageDescription

// MARK: - Shared settings (foundations.md §1: Swift 6 + complete concurrency)

let swiftSettings: [SwiftSetting] = [
    .enableUpcomingFeature("StrictConcurrency"),
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("InternalImportsByDefault"),
]

// MARK: - WindowCaptureKit
//
// macOS-only developer tool for the #1054 R1 phase 1 glass probe: does
// ScreenCaptureKit composite Liquid Glass faithfully when it captures a
// background, off-screen app window? Apple does not document it either way.
//
// - `WindowCaptureCore`: pure logic (argument parsing, window selection, the
//   consent message, pixel comparison). Foundation + CoreGraphics only, so it
//   is unit-tested without Screen Recording consent.
// - `WindowCapture` (product `window-capture`): the ScreenCaptureKit and
//   ImageIO side. `mise run probe:mac_glass` wraps it in a dedicated app bundle
//   so the Screen Recording grant belongs to that bundle, not to Terminal.
//
// A standalone leaf package like ASCRegisterKit: zero arrows into the app
// graph, never linked into a shipped product.

let package = Package(
    name: "WindowCaptureKit",
    platforms: [
        .macOS(.v26),
    ],
    products: [
        .executable(name: "window-capture", targets: ["WindowCapture"]),
    ],
    targets: [
        .target(
            name: "WindowCaptureCore",
            swiftSettings: swiftSettings
        ),
        .executableTarget(
            name: "WindowCapture",
            dependencies: ["WindowCaptureCore"],
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "WindowCaptureCoreTests",
            dependencies: ["WindowCaptureCore"],
            swiftSettings: swiftSettings
        ),
    ],
    swiftLanguageModes: [.v6]
)
