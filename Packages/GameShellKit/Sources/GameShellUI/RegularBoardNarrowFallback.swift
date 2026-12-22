// RegularBoardNarrowFallback — #1121, shared by both games.
//
// A Mac window can be narrower than the side-by-side board layout needs. The
// rail keeps its width there and the board absorbs the whole squeeze: Sudoku's
// board shrinks until it cannot be played, and Minesweeper's board viewport
// shrinks to a sliver of one column. Below a minimum width, a narrow Mac board
// screen may use the compact (iPhone) layout instead, but ONLY when that gives
// the bigger board. The compact layout spends far more height on chrome than
// the side-by-side one (see each game's `screenChrome`), so a width-only
// switch would trade the width squeeze for a worse height squeeze in a short
// window.
//
// Only the Mac detail pane (`.cappedDetailPane`) can fall back. iPad
// (`.fillsColumn`) keeps the side-by-side layout at every size.
//
// The chrome numbers are measured constants, so they do not track Dynamic
// Type, locale or OS font metrics. If one is wrong, only the switch point
// moves; near that point the fallback may pick the slightly smaller of the two
// boards. It never produces a third layout.
//
// Residual, not fixed here: below about 360 pt wide the compact board itself
// still shrinks, because nothing stops the window getting that narrow. A
// declared minimum window size would close that gap, but it needs a live Mac
// window to verify.

public import SwiftUI

/// The space one game's board screen spends outside the board, per layout.
/// Measured per game; the narrow Mac fallback uses it to estimate which
/// layout gives the bigger board. Both estimates treat the board as a square,
/// which is exact for 9 × 9 boards and a rough proxy for Minesweeper's larger,
/// scrolled boards.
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
    /// The gap and insets are the ones both games' `macLayout` apply. The
    /// full rail width is used here because the rail only starts to narrow
    /// well below this width (Sudoku's narrows from about 608 pt).
    static func minimumSideBySideWidth(spacing: SpacingTokens) -> CGFloat {
        minimumSideBySideBoardSide + spacing.large + BoardControlRail.width + horizontalInsets(spacing)
    }

    /// Estimated board side of the side-by-side layout at `size`. It assumes
    /// the rail is already at its narrowest, which can only overestimate the
    /// board, so an error keeps the side-by-side layout (today's behaviour).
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

    /// Whether a board screen of `size` is narrower than
    /// `minimumSideBySideWidth(spacing:)` AND the compact layout gives the
    /// bigger board there. Says nothing about the platform; see
    /// `layoutSizeClass(for:narrowPrefersCompact:)`.
    static func narrowPrefersCompact(size: CGSize, chrome: BoardScreenChrome, spacing: SpacingTokens) -> Bool {
        size.width < minimumSideBySideWidth(spacing: spacing)
            && compactBoardSide(size: size, chrome: chrome)
            > sideBySideBoardSide(size: size, chrome: chrome, spacing: spacing)
    }

    /// The size class a board screen should lay out with: `.compact` only for
    /// a regular-width Mac detail pane whose size `narrowPrefersCompact`;
    /// otherwise `sizeClass` unchanged.
    func layoutSizeClass(
        for sizeClass: UserInterfaceSizeClass?,
        narrowPrefersCompact: Bool
    ) -> UserInterfaceSizeClass? {
        guard sizeClass == .regular, self == .cappedDetailPane, narrowPrefersCompact else { return sizeClass }
        return .compact
    }

    private static func horizontalInsets(_ spacing: SpacingTokens) -> CGFloat {
        4 * spacing.medium
    }
}

// MARK: - Board screen wiring (one copy for both games)

/// The size class a board screen lays out with, after the narrow Mac
/// fallback. Declare it on the board view and attach
/// `.boardScreenLayout($sizeClass)` to the end of `body`.
@propertyWrapper
public struct BoardLayoutSizeClass: DynamicProperty {
    @Environment(\.horizontalSizeClass) private var environmentSizeClass
    @Environment(\.regularBoardContainer) private var container
    @Environment(\.theme) private var theme
    // Only the decision is stored, so a live resize re-runs the board's body
    // only when the decision flips, not on every pixel.
    @State private var narrowPrefersCompact = false
    let chrome: BoardScreenChrome

    public init(chrome: BoardScreenChrome) {
        self.chrome = chrome
    }

    public var wrappedValue: UserInterfaceSizeClass? {
        container.layoutSizeClass(for: environmentSizeClass, narrowPrefersCompact: narrowPrefersCompact)
    }

    public var projectedValue: Self { self }

    var spacing: SpacingTokens { theme.spacing }

    func record(narrowPrefersCompact value: Bool) {
        narrowPrefersCompact = value
    }
}

public extension View {
    /// Measures the board screen for the narrow Mac fallback and hands the
    /// resulting size class to the board's in-place subtree, so children that
    /// read `\.horizontalSizeClass` themselves agree with the layout. Overlays
    /// the shell hoists out of the board (`BoardModalOverlayCoordinator`) do
    /// not see it. Attach at the end of the board view's `body`.
    func boardScreenLayout(_ layout: BoardLayoutSizeClass) -> some View {
        let chrome = layout.chrome
        let spacing = layout.spacing
        return OfferedSizeLayout {
            self.environment(\.horizontalSizeClass, layout.wrappedValue)
            Color.clear
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .onGeometryChange(for: Bool.self) { proxy in
                    RegularBoardContainer.narrowPrefersCompact(size: proxy.size, chrome: chrome, spacing: spacing)
                } action: { value in
                    layout.record(narrowPrefersCompact: value)
                }
        }
    }
}

/// Lays out its first subview exactly as if it stood alone, so the board
/// screen keeps its own size and minimum size (a window whose minimum follows
/// its content still cannot shrink past the board). The second subview, a
/// clear probe, is given the space offered to the board screen rather than
/// the board's own size. Measuring the offer, never the content, means the
/// measurement cannot depend on which layout is showing: a layout wider than
/// a tiny window would otherwise feed its own width back in and could flip
/// the decision back and forth.
private struct OfferedSizeLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(proposal) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let content = subviews.first else { return }
        content.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        let offered = proposal.replacingUnspecifiedDimensions(by: bounds.size)
        for probe in subviews.dropFirst() {
            probe.place(at: bounds.origin, proposal: ProposedViewSize(offered))
        }
    }
}
