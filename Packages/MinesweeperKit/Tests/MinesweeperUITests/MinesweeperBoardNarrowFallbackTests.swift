// MinesweeperBoardNarrowFallbackTests — #1121: pins Minesweeper's measured
// board-screen chrome (`MinesweeperBoardView.screenChrome`) against a real
// render, and pins what the shared narrow Mac fallback does with it (mirrors
// SudokuUI's `BoardNarrowFallbackTests`).
//
// Cell sides come from the value the board publishes
// (`BoardCellSidePreferenceKey`). The Beginner grid is 9 × 9 cells with 2 pt
// gaps, and the viewport the chrome leaves is floored to whole cells, so each chrome constant is pinned at two host heights: one
// where a single extra point of chrome drops a whole cell, one where a single
// point less adds one.

#if canImport(AppKit)
@_spi(BoardGeometry) import GameShellUI
import GameTestSupportKit
import SnapshotTesting
import SwiftUI
import Testing
@testable import MinesweeperUI
import MinesweeperEngine
import MonetizationUI

@MainActor
@Suite("MinesweeperBoardView — narrow Mac fallback (#1121)")
struct MinesweeperBoardNarrowFallbackTests {

    private func board(
        sizeClass: UserInterfaceSizeClass,
        container: RegularBoardContainer
    ) -> some View {
        MinesweeperBoardView(difficulty: .beginner, seed: 42, tapModeDefaults: BoardTestDefaults.store)
            .environment(\.bannerSession, .disabled)
            .environment(\.regularBoardContainer, container)
            .environment(\.theme, MinesweeperTheme())
            .environment(\.minesweeperCell, MinesweeperTheme().cell)
            .environment(\.horizontalSizeClass, sizeClass)
            .preferredColorScheme(.light)
    }

    /// The Beginner cell side rendered at `width` × `height`.
    private func cellSide(
        width: CGFloat,
        height: CGFloat,
        sizeClass: UserInterfaceSizeClass = .regular,
        container: RegularBoardContainer = .cappedDetailPane
    ) throws -> CGFloat {
        let cell = renderedPreference(
            BoardCellSidePreferenceKey.self,
            of: board(sizeClass: sizeClass, container: container),
            size: CGSize(width: width, height: height)
        )
        let settled = try #require(cell, "the published cell side never settled")
        try #require(settled > 0, "the board published no cell side")
        return settled
    }

    /// The cell the ladder picks for a height-bound viewport of `viewportHeight`.
    private func expectedCell(viewportHeight: CGFloat) -> CGFloat {
        ((viewportHeight - 16) / 9).rounded(.down)
    }

    // MARK: - Chrome constants (measured platform facts)

    @Test("compact chrome is 152: one point more or less moves the cell", arguments: [CGFloat(708), 716])
    func compactChromeMatchesRender(height: CGFloat) throws {
        let chrome = MinesweeperBoardView.screenChrome.compactHeight
        let cell = try cellSide(width: 1000, height: height, sizeClass: .compact)
        #expect(cell == expectedCell(viewportHeight: height - chrome), "cell \(cell) pt in a \(height) pt host")
    }

    @Test("regular chrome is 32: one point more or less moves the cell", arguments: [CGFloat(498), 506])
    func regularChromeMatchesRender(height: CGFloat) throws {
        let chrome = MinesweeperBoardView.screenChrome.regularHeight
        let cell = try cellSide(width: 1200, height: height)
        #expect(cell == expectedCell(viewportHeight: height - chrome), "cell \(cell) pt in a \(height) pt host")
    }

    // MARK: - Behaviour

    @Test("narrow, tall Mac window: the compact board is bigger, so the whole board fits at 59 pt cells")
    func narrowMacFallsBackToCompact() throws {
        // Side by side at 560 would give a 212 pt viewport: 64 pt cells in a
        // two-column sliver, scrolled. Compact gives 548 pt of height.
        #expect(try cellSide(width: 560, height: 700) == 59)
    }

    @Test("narrow, short Mac window: compact would be smaller (348 < 352), so side by side stays")
    func shortMacKeepsSideBySide() throws {
        // Side by side: viewport 352 wide, fitted cell floor(336 / 9) = 37.
        #expect(try cellSide(width: 700, height: 500) == 37)
    }

    @Test("iPad (fillsColumn) keeps side by side below the threshold where a Mac falls back")
    func iPadNeverFallsBack() throws {
        // Side by side at 560: a 212 pt viewport, height-fit scrolling cells,
        // never the compact layout's 59.
        let cell = try cellSide(width: 560, height: 700, container: .fillsColumn)
        #expect(cell > 59, "height-fit scroll cell \(cell)")
    }

    @Test("a window smaller than either layout settles instead of flipping between them")
    func tinyWindowSettles() throws {
        // Both layouts overflow 300 × 390; the decision reads the space
        // offered, not the content, so it cannot feed back on itself.
        // `cellSide` requires the published value to settle.
        _ = try cellSide(width: 300, height: 390)
    }

    @Test("the board screen keeps main's 348 pt minimum width, so a content-sized window cannot shrink further")
    func minimumWidthUnchanged() {
        let controller = NSHostingController(rootView: board(sizeClass: .regular, container: .cappedDetailPane))
        let fitting = controller.sizeThatFits(in: CGSize(width: 1, height: 700))
        #expect(fitting.width == 348, "fitting width \(fitting.width)")
    }

    // MARK: - Baseline

    @Test(.enabled(if: !SnapshotEnv.isXcodeCloud))
    func snapshotNarrowMac_light() {
        let view = MinesweeperBoardView(difficulty: .beginner, seed: 42, tapModeDefaults: BoardTestDefaults.store)
            .environment(\.bannerSession, .disabled)
            .environment(\.regularBoardContainer, .cappedDetailPane)
        let host = hostingView(view, size: CGSize(width: 560, height: 700), colorScheme: .light, sizeClass: .regular)
        settleLayout(host)
        assertUISnapshot(
            of: host,
            as: .tolerantImage,
            named: "Board-Mac-narrow-light-beginner-covered",
            record: SnapshotMode.recordMode
        )
    }
}
#endif
