// ASCScreenshotEmitTests — emit submission-spec App Store screenshots for Sudoku
// by rendering the REAL screens through the snapshot harness at EXACT ASC pixel
// dimensions, opaque (no alpha). See ASCScreenshotRender.swift for the render
// path; this file wires the deterministic screen fixtures + ASC slot mapping.
//
// These tests WRITE real PNG files under docs/app-store/screenshots/sudoku/…,
// so they are gated behind `ASC_EMIT_SCREENSHOTS=1`
// (`.enabled(if: ASCScreenshotEmit.isEnabled)`). A normal `swift test` skips
// them. To run it:
//
//   ASC_EMIT_SCREENSHOTS=1 swift test \
//     --package-path Packages/SudokuKit \
//     --filter ASCScreenshotEmitTests
//
// The output lands on the committed preview symlinks (#1109): the run replaces
// them with regular files, which scan:store_baseline_orphans rejects. Treat it
// as scratch output, never commit it, and restore the links afterwards with
// `mise run store:screenshots sync`. Whether this emitter should exist: #1141.
//
// Determinism mirrors the existing snapshot suites: no Date.now / RNG; the same
// seeded view models (BoardViewTests clue strings, DailyHubViewModel fixed-date
// trio). All renders are light-mode (the ASC v1 storyline is light-mode per
// screenshot-strategy.md).

#if canImport(AppKit)
import Foundation
import SwiftUI
import Testing
@testable import SudokuUI

import GameAppKit
import GameCenterClient
import GameCenterTesting
import GameShellUI
import GameTestSupportKit
import SudokuGameState
import MonetizationCore
import MonetizationTesting
import MonetizationUI
import Persistence
import SudokuPersistence
import SudokuEngine
import SudokuKitTesting

@MainActor
@Suite("ASC screenshots — Sudoku (emit; gated on ASC_EMIT_SCREENSHOTS)")
struct ASCScreenshotEmitTests {

    private static let app = "sudoku"
    private static var background: Color { DefaultTheme().surface.background.resolved }

    // MARK: - Deterministic fixtures (reused from the snapshot suites)

    private static let inProgressClues =
        "53..7...." + "6..195..." + ".98....6." +
        "8...6...3" + "4..8.3..1" + "7...2...6" +
        ".6....28." + "...419..5" + "....8..79"

    private static let identityEasy = PuzzleIdentity(
        puzzleId: "test-easy", kind: .practice, difficulty: .easy
    )

    nonisolated(unsafe) private static let fixedDate = Date(timeIntervalSince1970: 1_715_000_000)

    private func boardView() throws -> BoardView {
        var board = try Board(clues: Self.inProgressClues)
        try board.setDigit(4, atRow: 0, column: 2)
        try board.setDigit(6, atRow: 0, column: 3)
        try board.setDigit(5, atRow: 4, column: 4)
        let viewModel = GameViewModel(
            identity: Self.identityEasy,
            board: board,
            status: .playing,
            elapsedSeconds: 201,
            errorIndices: [Board.index(row: 0, column: 2)],
            selection: GridCoordinate(row: 4, column: 4)
        )
        return BoardView(viewModel: viewModel)
    }

    private func dailyHubView() async -> some View {
        let provider = FakePuzzleProvider()
        await provider.setDailyTrioResult(.success(FakePuzzleProvider.defaultDailyTrio(date: Self.fixedDate)))
        let viewModel = DailyHubViewModel(
            provider: provider,
            persistence: FakePersistence(completedDailyIds: []),
            dateProvider: { Self.fixedDate }
        )
        await viewModel.bootstrap()
        return DailyHubView(viewModel: viewModel)
    }

    private func completionView() -> some View {
        // #698: leaderboard-state seeding removed — the popup has hardcoded
        // `state: .hidden` since v2.6, so the leaderboard slice never rendered.
        let viewModel = CompletionViewModel(
            puzzleId: "2026-05-19-easy",
            elapsedSeconds: 251,
            mistakeCount: 2,
            leaderboardId: "com.wei18.sudoku.leaderboard.easy.daily.v1"
        )
        // The hero-reveal `.onAppear` never fires on this off-screen render
        // path — see `completionHeroSkipsReveal`'s doc comment. Without this,
        // the emitted ASC screenshot would ship with a blank hero card.
        return CompletionView(viewModel: viewModel)
            .environment(\.completionHeroSkipsReveal, true)
    }

    /// Settings wrapped in the production navigation + grouped-Form chrome
    /// (mirrors SettingsViewTests.makeSettingsHost). Built `purchased: true` so
    /// the marketing frame shows the unlocked Purchases section, not the CTA.
    private func settingsView() async -> some View {
        let store = FakeAdGateStateStore(
            initial: AdGateState(
                firstLaunchAt: Date(timeIntervalSince1970: 0),
                hasPurchasedRemoveAds: true
            )
        )
        let iap = FakeIAPClient()
        await iap.setProducts([
            IAPProduct(
                id: removeAdsProductId,
                displayName: "Remove Ads",
                displayPrice: "$0.99",
                isPurchased: true
            )
        ])
        let controller = MonetizationStateController(
            iapClient: iap,
            stateStore: store,
            adGate: AdGate(store: store)
        )
        await controller.bootstrap()
        // #832: pass Sudoku's production `generatorVersionLabel` explicitly —
        // the shared VM defaults to nil (MS has no Generator row); this ASC
        // screenshot predates #832 and must keep showing the row.
        return NavigationStack {
            SettingsView(
                viewModel: SettingsViewModel(
                    generatorVersionLabel: GeneratorVersion.v1.rawValue,
                    persistence: FakePersistence()
                ),
                monetizationController: controller
            )
        }
        .formStyle(.grouped)
    }

    // MARK: - Fixtures

    // #1020: HOME is gone — the marketing "01-home" slot (name kept; ASC
    // ordering depends on it) now renders the Today tab's real content:
    // `TodayTabHost` (resume pill) wrapping the Daily hub, exactly what
    // `Live+TabRoots.swift` wires for the `.today` tab. #1024: the banner /
    // ATT anchor `TodayTabHost` used to carry moved to the shared
    // `tabViewBottomAccessory` — this ASC fixture has no ad seams to stub any
    // more.
    private func todayTabView() async -> some View {
        let rootVM = RootViewModel(
            gameCenter: FakeGameCenterClient(),
            persistence: FakePersistence()
        )
        let provider = FakePuzzleProvider()
        await provider.setDailyTrioResult(.success(FakePuzzleProvider.defaultDailyTrio(date: Self.fixedDate)))
        let dailyViewModel = DailyHubViewModel(
            provider: provider,
            persistence: FakePersistence(completedDailyIds: []),
            dateProvider: { Self.fixedDate }
        )
        await dailyViewModel.bootstrap()
        return TodayTabHost(rootViewModel: rootVM) {
            DailyHubView(viewModel: dailyViewModel)
        }
        .environment(\.bannerSession, .disabled)
    }

    // MARK: - iPhone 6.9" (1290×2796) — Today / Daily / Board / Completion / Settings

    @Test(.enabled(if: ASCScreenshotEmit.isEnabled))
    func emit_iPhone_home() async throws {
        try emitASCScreenshot(
            await todayTabView(),
            profile: .iPhone69, app: Self.app, device: "iphone-6.9", locale: "en",
            slot: "01-home", background: Self.background,
            host: hostingView
        )
    }

    @Test(.enabled(if: ASCScreenshotEmit.isEnabled))
    func emit_iPhone_daily() async throws {
        try emitASCScreenshot(
            await dailyHubView(),
            profile: .iPhone69, app: Self.app, device: "iphone-6.9", locale: "en",
            slot: "02-daily", background: Self.background,
            host: hostingView
        )
    }

    @Test(.enabled(if: ASCScreenshotEmit.isEnabled))
    func emit_iPhone_board() throws {
        try emitASCScreenshot(
            try boardView().environment(\.bannerSession, .disabled),
            profile: .iPhone69, app: Self.app, device: "iphone-6.9", locale: "en",
            slot: "03-board", background: Self.background,
            host: hostingView
        )
    }

    @Test(.enabled(if: ASCScreenshotEmit.isEnabled))
    func emit_iPhone_completion() throws {
        try emitASCScreenshot(
            completionView(),
            profile: .iPhone69, app: Self.app, device: "iphone-6.9", locale: "en",
            slot: "04-completion", background: Self.background,
            host: hostingView
        )
    }

    @Test(.enabled(if: ASCScreenshotEmit.isEnabled))
    func emit_iPhone_settings() async throws {
        try emitASCScreenshot(
            await settingsView(),
            profile: .iPhone69, app: Self.app, device: "iphone-6.9", locale: "en",
            slot: "05-settings", background: Self.background,
            host: hostingView
        )
    }

    // MARK: - iPad 13" (2064×2752) — Today + Board (fills the #311 iPad gap)

    @Test(.enabled(if: ASCScreenshotEmit.isEnabled))
    func emit_iPad_home() async throws {
        try emitASCScreenshot(
            await todayTabView(),
            profile: .iPad13, app: Self.app, device: "ipad-13", locale: "en",
            slot: "01-home", background: Self.background,
            host: hostingView
        )
    }

    @Test(.enabled(if: ASCScreenshotEmit.isEnabled))
    func emit_iPad_board() throws {
        // #1105: tell the macOS test host this is the iPad board rule (MS pattern).
        try emitASCScreenshot(
            try boardView()
                .environment(\.bannerSession, .disabled)
                .environment(\.regularBoardContainer, .fillsColumn),
            profile: .iPad13, app: Self.app, device: "ipad-13", locale: "en",
            slot: "03-board", background: Self.background,
            host: hostingView
        )
    }

    // MARK: - Mac (2880×1800) — Today + Board

    @Test(.enabled(if: ASCScreenshotEmit.isEnabled))
    func emit_mac_home() async throws {
        try emitASCScreenshot(
            await todayTabView(),
            profile: .mac, app: Self.app, device: "mac", locale: "en",
            slot: "01-home", background: Self.background,
            host: hostingView
        )
    }

    @Test(.enabled(if: ASCScreenshotEmit.isEnabled))
    func emit_mac_board() throws {
        try emitASCScreenshot(
            try boardView().environment(\.bannerSession, .disabled),
            profile: .mac, app: Self.app, device: "mac", locale: "en",
            slot: "03-board", background: Self.background,
            host: hostingView
        )
    }
}
#endif
