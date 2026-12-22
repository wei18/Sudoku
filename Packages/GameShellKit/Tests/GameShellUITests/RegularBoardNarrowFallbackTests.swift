// RegularBoardNarrowFallbackTests — #1121: pins the one shared decision that
// moves a narrow Mac board to the compact layout only when that gives the
// bigger board, and pins that iPad can never reach it.

import SwiftUI
import Testing
@testable import GameShellUI

@Suite("RegularBoardContainer — narrow Mac fallback (#1121)")
struct RegularBoardNarrowFallbackTests {

    private let spacing = SpacingTokens()
    // Sudoku-shaped chrome: tall compact chrome, rail that narrows to 217.
    private let tallCompactChrome = BoardScreenChrome(compactHeight: 368, regularHeight: 88, regularRailMinimumWidth: 217)
    // Minesweeper-shaped chrome: short compact chrome, fixed 260 rail.
    private let shortCompactChrome = BoardScreenChrome(compactHeight: 152, regularHeight: 32, regularRailMinimumWidth: 260)

    private func decide(
        _ container: RegularBoardContainer,
        width: CGFloat,
        height: CGFloat,
        chrome: BoardScreenChrome
    ) -> UserInterfaceSizeClass? {
        let prefersCompact = RegularBoardContainer.narrowPrefersCompact(
            size: CGSize(width: width, height: height), chrome: chrome, spacing: spacing
        )
        return container.layoutSizeClass(for: .regular, narrowPrefersCompact: prefersCompact)
    }

    @Test("the side-by-side minimum is 360 board + 24 gap + 260 rail + 64 insets = 708")
    func sideBySideMinimumWidthArithmetic() {
        #expect(RegularBoardContainer.minimumSideBySideBoardSide == 360)
        #expect(RegularBoardContainer.minimumSideBySideBoardSide / 9 == 40)
        #expect(RegularBoardContainer.minimumSideBySideWidth(spacing: spacing) == 708)
    }

    @Test("from 708 wide the Mac board stays side by side even when compact would be bigger")
    func atOrAboveThresholdStaysRegular() {
        // A tall window: compact would give 708 against side-by-side 360, but
        // the fallback is a narrow-window rule only.
        #expect(decide(.cappedDetailPane, width: 708, height: 2000, chrome: shortCompactChrome) == .regular)
        #expect(decide(.cappedDetailPane, width: 1440, height: 2000, chrome: shortCompactChrome) == .regular)
    }

    @Test("below 708 a short-chrome game falls back when the compact board is bigger")
    func shortChromeFallsBackWhenBigger() {
        // 700 × 700: compact min(700, 548) = 548 > side-by-side min(352, 668) = 352.
        #expect(decide(.cappedDetailPane, width: 700, height: 700, chrome: shortCompactChrome) == .compact)
        // 380 × 500: compact 348 > side-by-side 32.
        #expect(decide(.cappedDetailPane, width: 380, height: 500, chrome: shortCompactChrome) == .compact)
    }

    @Test("below 708 a tall-chrome game keeps side by side when compact would be smaller")
    func tallChromeKeepsRegularWhenCompactSmaller() {
        // 700 × 500: compact min(700, 132) = 132 < side-by-side min(395, 412) = 395.
        #expect(decide(.cappedDetailPane, width: 700, height: 500, chrome: tallCompactChrome) == .regular)
        // 700 × 700: compact 332 < side-by-side 395.
        #expect(decide(.cappedDetailPane, width: 700, height: 700, chrome: tallCompactChrome) == .regular)
    }

    @Test("below 708 a tall-chrome game falls back once the side-by-side board is smaller")
    func tallChromeFallsBackWhenNarrowEnough() {
        // 560 × 700: compact 332 > side-by-side 560 − 64 − 24 − 217 = 255.
        #expect(decide(.cappedDetailPane, width: 560, height: 700, chrome: tallCompactChrome) == .compact)
    }

    @Test("equal estimates keep the side-by-side layout")
    func tieKeepsRegular() {
        // 637 × 700: side-by-side min(637 − 305, 612) = 332, compact min(637, 332) = 332.
        #expect(decide(.cappedDetailPane, width: 637, height: 700, chrome: tallCompactChrome) == .regular)
    }

    @Test("iPad (fillsColumn) keeps the regular layout at every size, even below the threshold",
          arguments: [CGSize(width: 1, height: 2000), CGSize(width: 380, height: 1200),
                      CGSize(width: 600, height: 900), CGSize(width: 707, height: 2000)])
    func fillsColumnNeverFallsBack(size: CGSize) {
        for chrome in [tallCompactChrome, shortCompactChrome] {
            #expect(decide(.fillsColumn, width: size.width, height: size.height, chrome: chrome) == .regular)
        }
        // Even when the size alone says compact would win.
        #expect(RegularBoardContainer.fillsColumn.layoutSizeClass(for: .regular, narrowPrefersCompact: true) == .regular)
    }

    @Test("a compact or unknown size class passes through untouched",
          arguments: [RegularBoardContainer.cappedDetailPane, .fillsColumn])
    func nonRegularPassesThrough(container: RegularBoardContainer) {
        #expect(container.layoutSizeClass(for: .compact, narrowPrefersCompact: true) == .compact)
        #expect(container.layoutSizeClass(for: nil, narrowPrefersCompact: true) == nil)
    }

    @Test("before the size is measured (no decision yet) the regular layout is kept")
    func unmeasuredKeepsRegular() {
        #expect(RegularBoardContainer.cappedDetailPane.layoutSizeClass(for: .regular, narrowPrefersCompact: false) == .regular)
    }

    @Test("board estimates never go negative")
    func estimatesClampAtZero() {
        let tiny = CGSize(width: 10, height: 10)
        #expect(RegularBoardContainer.sideBySideBoardSide(size: tiny, chrome: tallCompactChrome, spacing: spacing) == 0)
        #expect(RegularBoardContainer.compactBoardSide(size: tiny, chrome: tallCompactChrome) == 0)
    }
}
