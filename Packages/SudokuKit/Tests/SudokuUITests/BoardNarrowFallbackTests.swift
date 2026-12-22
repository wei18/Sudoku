// BoardNarrowFallbackTests — #1121: pins Sudoku's measured board-screen
// chrome (`BoardView.screenChrome`) against a real render, and pins what the
// shared narrow Mac fallback does with it: a narrow Mac window takes the
// compact layout only when that gives the bigger board, and iPad never does.
//
// Board sides come from the cell side the board publishes
// (`BoardCellSidePreferenceKey`), so a drift in the header, the control
// cluster or the rail floor fails here with the number that moved.

#if canImport(AppKit)
@_spi(BoardGeometry) import GameShellUI
import GameTestSupportKit
import SnapshotTesting
import SwiftUI
import Testing
@testable import SudokuUI
import SudokuEngine
import SudokuGameState
import SudokuPersistence

@MainActor
@Suite("BoardView — narrow Mac fallback (#1121)")
struct BoardNarrowFallbackTests {

    private static let clues =
        "53..7...." + "6..195..." + ".98....6." +
        "8...6...3" + "4..8.3..1" + "7...2...6" +
        ".6....28." + "...419..5" + "....8..79"

    private func makeViewModel() throws -> GameViewModel {
        GameViewModel(
            identity: PuzzleIdentity(puzzleId: "narrow-1121", kind: .practice, difficulty: .easy),
            board: try Board(clues: Self.clues),
            status: .playing,
            elapsedSeconds: 0,
            errorIndices: [],
            selection: nil
        )
    }

    private func board(
        sizeClass: UserInterfaceSizeClass,
        container: RegularBoardContainer = .cappedDetailPane
    ) throws -> some View {
        adFreeBoard(try makeViewModel())
            .environment(\.regularBoardContainer, container)
            .environment(\.theme, DefaultTheme())
            .environment(\.sudokuCell, DefaultTheme().cell)
            .environment(\.horizontalSizeClass, sizeClass)
            .preferredColorScheme(.light)
    }

    /// The rendered board side at `width` × `height`.
    private func boardSide(
        width: CGFloat,
        height: CGFloat,
        sizeClass: UserInterfaceSizeClass = .regular,
        container: RegularBoardContainer = .cappedDetailPane
    ) throws -> CGFloat {
        let cell = renderedPreference(
            BoardCellSidePreferenceKey.self,
            of: try board(sizeClass: sizeClass, container: container),
            size: CGSize(width: width, height: height)
        )
        let settled = try #require(cell, "the published cell side never settled")
        try #require(settled > 0, "the board published no cell side")
        return settled * 9
    }

    // MARK: - Chrome constants (measured platform facts)

    @Test("compact chrome: a height-bound compact board is the host height minus 368")
    func compactChromeMatchesRender() throws {
        let side = try boardSide(width: 1000, height: 700, sizeClass: .compact)
        #expect(abs((700 - side) - BoardView.screenChrome.compactHeight) <= 0.5,
                "compact board \(side) pt in a 700 pt host")
    }

    @Test("regular chrome: a height-bound side-by-side board is the host height minus 88")
    func regularChromeMatchesRender() throws {
        let side = try boardSide(width: 1200, height: 500)
        #expect(abs((500 - side) - BoardView.screenChrome.regularHeight) <= 0.5,
                "side-by-side board \(side) pt in a 500 pt host")
    }

    @Test("rail floor: a width-bound side-by-side board leaves the rail at 217")
    func railFloorMatchesRender() throws {
        // `.fillsColumn` so the fallback cannot fire; at 480 pt both containers
        // are width-bound and uncapped, so the board side is the same.
        let side = try boardSide(width: 480, height: 700, container: .fillsColumn)
        let rowWidth: CGFloat = 480 - 64 - 24
        #expect(abs((rowWidth - side) - BoardView.screenChrome.regularRailMinimumWidth) <= 0.5,
                "side-by-side board \(side) pt in a 480 pt host")
    }

    // MARK: - Behaviour

    @Test("narrow, tall Mac window: compact is bigger (332 > 255), so the board takes the compact layout")
    func narrowMacFallsBackToCompact() throws {
        #expect(abs(try boardSide(width: 560, height: 700) - 332) <= 0.5)
    }

    @Test("narrow, short Mac window: compact would be smaller (132 < 352), so side by side stays")
    func shortMacKeepsSideBySide() throws {
        #expect(abs(try boardSide(width: 700, height: 500) - 352) <= 0.5)
    }

    @Test("iPad (fillsColumn) keeps side by side below the threshold where a Mac falls back")
    func iPadNeverFallsBack() throws {
        // Side by side at 560: row 472, rail at its 236 split → board 236, not compact's 332.
        #expect(abs(try boardSide(width: 560, height: 700, container: .fillsColumn) - 236) <= 0.5)
    }

    @Test("a window smaller than either layout settles instead of flipping between them")
    func tinyWindowSettles() throws {
        // Both layouts overflow 300 × 390; the decision reads the space
        // offered, not the content, so it cannot feed back on itself.
        // `boardSide` requires the published value to settle.
        _ = try boardSide(width: 300, height: 390)
    }

    @Test("the board screen keeps main's 305 pt minimum width, so a content-sized window cannot shrink further")
    func minimumWidthUnchanged() throws {
        let controller = NSHostingController(rootView: try board(sizeClass: .regular))
        let fitting = controller.sizeThatFits(in: CGSize(width: 1, height: 700))
        #expect(fitting.width == 305, "fitting width \(fitting.width)")
    }

    // MARK: - Baseline

    @Test(.enabled(if: !SnapshotEnv.isXcodeCloud))
    func snapshotNarrowMac_light() throws {
        let host = hostingView(
            adFreeBoard(try makeViewModel()).environment(\.regularBoardContainer, .cappedDetailPane),
            size: CGSize(width: 560, height: 700),
            colorScheme: .light,
            sizeClass: .regular
        )
        settleLayout(host)
        withSnapshotTesting(record: SnapshotMode.recordMode) {
            assertUISnapshot(of: host, as: .tolerantImage, named: "Board-Mac-narrow-light-inProgress")
        }
    }
}
#endif
