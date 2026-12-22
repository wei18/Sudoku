// RegularBoardNarrowFallback — #1121, shared by both games.
//
// A Mac window can be narrower than the side-by-side board layout needs. The
// rail keeps its width there and the board absorbs the whole squeeze: Sudoku's
// board shrinks until it cannot be played, and Minesweeper's board viewport
// shrinks to a sliver of one column. Below a minimum width, a narrow Mac board
// screen may use the compact (iPhone) layout instead, but ONLY when that gives
// the bigger board. The compact layout spends far more height on chrome than
// the side-by-side one (Sudoku: 368 pt against 88), so a width-only switch
// would trade the width squeeze for a worse height squeeze in a short window
// (measured at 500 pt tall: Sudoku's board would drop from 352 to 132 pt).
//
// Only the Mac detail pane (`.cappedDetailPane`) can fall back. iPad
// (`.fillsColumn`) keeps the side-by-side layout at every size.
//
// The chrome heights are measured constants, so they do not track Dynamic
// Type or locale. If one is wrong, only the switch point moves: the predicate
// still compares two real candidate layouts, so it never picks a layout that
// is worse than both.
//
// Residual, not fixed here: below about 360 pt wide the compact board itself
// still shrinks, because nothing stops the window getting that narrow. A
// declared minimum window size would close that gap, but it needs a live Mac
// window to verify.

public import SwiftUI

/// The space one game's board screen spends outside the board, per layout.
/// Measured per game; the narrow Mac fallback uses it to estimate which
/// layout gives the bigger board.
public struct BoardScreenChrome: Sendable, Equatable {
    /// Height the compact (iPhone) layout spends outside the board.
    public let compactHeight: CGFloat
    /// Height the side-by-side layout spends outside the board.
    public let regularHeight: CGFloat
    /// The narrowest the side-by-side rail gets before the board absorbs the
    /// rest of the squeeze.
    public let regularRailMinimumWidth: CGFloat

    public init(compactHeight: CGFloat, regularHeight: CGFloat, regularRailMinimumWidth: CGFloat) {
        self.compactHeight = compactHeight
        self.regularHeight = regularHeight
        self.regularRailMinimumWidth = regularRailMinimumWidth
    }
}

public extension RegularBoardContainer {
    /// The smallest board side the side-by-side layout should give the board:
    /// nine cells at 40 pt, the macOS BoardView cell minimum documented in
    /// docs/designs/design-system.md §Touch / mouse targets (~40 × 40 pt).
    static let minimumSideBySideBoardSide: CGFloat = 9 * 40

    /// The board-screen width below which the side-by-side layout gives the
    /// board less than `minimumSideBySideBoardSide`:
    /// board 360 + board-to-rail gap (`large`, 24) + rail
    /// (`BoardControlRail.width`, 260) + horizontal insets (two `medium`
    /// paddings per side, 4 × 16 = 64) = 708 pt with the default tokens.
    /// The gap and insets are the ones both games' `macLayout` apply.
    static func minimumSideBySideWidth(spacing: SpacingTokens) -> CGFloat {
        minimumSideBySideBoardSide + spacing.large + BoardControlRail.width + horizontalInsets(spacing)
    }

    /// Estimated board side of the side-by-side layout at `size`. It assumes
    /// the rail is at its narrowest, which can only overestimate the board,
    /// so any error keeps the side-by-side layout (today's behaviour).
    static func sideBySideBoardSide(size: CGSize, chrome: BoardScreenChrome, spacing: SpacingTokens) -> CGFloat {
        let width = size.width - horizontalInsets(spacing) - spacing.large - chrome.regularRailMinimumWidth
        return max(0, min(width, size.height - chrome.regularHeight))
    }

    /// Estimated board side of the compact layout at `size`: the compact
    /// board runs edge to edge, so it is bound by the width or by the height
    /// left after the compact chrome.
    static func compactBoardSide(size: CGSize, chrome: BoardScreenChrome) -> CGFloat {
        max(0, min(size.width, size.height - chrome.compactHeight))
    }

    /// The size class a board screen should lay out with.
    ///
    /// - Returns: `.compact` only for the Mac detail pane, when `size` is
    ///   known, its width is below `minimumSideBySideWidth(spacing:)`, and the
    ///   compact layout gives the bigger board. Otherwise `sizeClass`
    ///   unchanged. An unknown size keeps the regular layout.
    func layoutSizeClass(
        for sizeClass: UserInterfaceSizeClass?,
        size: CGSize?,
        chrome: BoardScreenChrome,
        spacing: SpacingTokens
    ) -> UserInterfaceSizeClass? {
        guard sizeClass == .regular, self == .cappedDetailPane, let size,
              size.width < Self.minimumSideBySideWidth(spacing: spacing) else { return sizeClass }
        let compactIsBigger = Self.compactBoardSide(size: size, chrome: chrome)
            > Self.sideBySideBoardSide(size: size, chrome: chrome, spacing: spacing)
        return compactIsBigger ? .compact : .regular
    }

    private static func horizontalInsets(_ spacing: SpacingTokens) -> CGFloat {
        4 * spacing.medium
    }
}
