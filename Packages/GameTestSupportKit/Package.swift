// swift-tools-version: 6.2

import PackageDescription

// MARK: - Shared settings (foundations.md §1: Swift 6 + complete concurrency)

let swiftSettings: [SwiftSetting] = [
    .enableUpcomingFeature("StrictConcurrency"),
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("InternalImportsByDefault"),
]

// MARK: - GameTestSupportKit
//
// Test-only AppKit/SwiftUI helpers shared by SudokuUITests and
// MinesweeperUITests: `makeOffscreenTestWindow` (#1103) and
// `renderedPreference` / `settleLayout` (#1121). Zero dependency on any other
// Kit, so it is wired into SudokuKit / MinesweeperKit exclusively via their
// *UITests target dependency lists, never a production target. That keeps it
// out of the shipped app binaries while still letting both apps consume one
// implementation instead of forking it (#750).
//
// Nothing here names a Sudoku/Minesweeper-specific type. The per-app seam,
// `hostingView(...)`, stays in each target's SnapshotConfig.swift.

let productionTargets: [Target] = [
    .target(name: "GameTestSupportKit", swiftSettings: swiftSettings),
]

// MARK: - Test targets

let testTargets: [Target] = [
    .testTarget(
        name: "GameTestSupportKitTests",
        dependencies: ["GameTestSupportKit"],
        swiftSettings: swiftSettings
    ),
]

// MARK: - Package

let package = Package(
    name: "GameTestSupportKit",
    platforms: [
        .iOS("26.1"),
        .macOS(.v26),
    ],
    products: [
        .library(name: "GameTestSupportKit", targets: ["GameTestSupportKit"]),
    ],
    targets: productionTargets + testTargets,
    swiftLanguageModes: [.v6]
)
