// BoardView+Layout — the board screen's two size-class arrangements.
//
// Extracted from BoardView.swift to keep that file under SwiftLint's
// file_length ceiling (repo convention: extract a `+Feature.swift` sibling
// rather than disabling the rule). BoardView.swift keeps the view's state,
// `body` and lifecycle; the geometry lives here.
//
// #1022 reshaped both layouts: the compact one puts the board edge-to-edge
// and floats the G4 control cluster below it, while the Mac one keeps the
// capped 960/640 detail column it has always had. See `compactLayout` for
// why the board keeps its size when the cluster unmounts.

internal import GameAppKit
@_spi(BoardGeometry) import GameShellUI
import MonetizationUI
import SudokuEngine
import SwiftUI

extension BoardView {
    // MARK: - Compact (iPhone) layout

    var compactLayout: some View {
        // Structural (#762 PR2 two-tier spacing contract) — screen rhythm
        // between header/board/control cluster; fixed because inflating it
        // would shrink the `GeometryReader`-sized board grid below it.
        VStack(spacing: theme.spacing.medium) {
            // Chrome keeps its screen margin; the board below does not.
            header
                .padding(.horizontal, theme.spacing.medium)
            // #1022: full-bleed — no horizontal padding between this square
            // and the screen edge, so the cell side is the offered width / 9
            // (design.md §3.4). `.layoutPriority(1)` gives the board first
            // claim on the leftover height and `.frame(maxHeight: .infinity)`
            // lets it absorb the slack, so when the cluster unmounts on
            // pause/completion the freed space goes to the board's own band
            // rather than resizing the square (which is already width-bound).
            // `.frame(maxHeight: .infinity)` lets the square centre in
            // whatever vertical band is left, matching Minesweeper's board
            // (whose grid already centres in its fitted branch, #764) and
            // §3.4's ASCII, which shows breathing room above and below the
            // board rather than a board welded under the header.
            boardWithOverlay
                .frame(maxHeight: .infinity)
                .layoutPriority(1)
            // v2.3.5: banner sits between the grid and the control cluster,
            // suppressed while paused — pause is a moment of intentional quiet
            // (PauseOverlayView already dims the grid) and an ad on top of that
            // contradicts the calm contract.
            themedBanner(horizontalPadding: theme.spacing.medium)
            controlCluster
        }
        // #1022: vertical screen margin only — the horizontal half of the old
        // blanket padding is what used to inset the board; it is per-child now.
        .padding(.vertical, theme.spacing.medium)
    }

    // MARK: - iPad + Mac (regular) 2-column layout
    //
    // Per docs/designs/05-board.md §b Mac wireframe (locked 2026-05-30):
    //   - outer maxWidth 960 pt, centered
    //   - left: 9×9 board (capped to ≤ 640 pt square)
    //   - right: 260 pt control rail (history / Notes / 3×3 digit / Erase)
    //   - 24 pt gap between board and rail
    // #1105: this VStack/HStack shape is shared by BOTH iPad and Mac (both
    // report `.regular`); `regularBoardContainer` decides whether the outer
    // column and board viewport are capped to the Mac numbers above
    // (`.cappedDetailPane`) or fill the column (`.fillsColumn`, iPad) — see
    // the three static mapping functions below.
    var macLayout: some View {
        // Structural (#762 PR2 two-tier spacing contract) — same rationale
        // as `compactLayout` above.
        VStack(spacing: theme.spacing.medium) {
            header
            // Structural — 24 pt gap between board and rail (locked in the
            // Mac wireframe comment above); fixed because it governs how
            // much width `macBoardColumn` gets, which drives its cell size.
            HStack(alignment: .top, spacing: theme.spacing.large) {
                macBoardColumn
                controlCluster
            }
            // Pause-time banner suppression preserved on Mac too.
            themedBanner(horizontalPadding: 0)
        }
        .frame(maxWidth: Self.regularOuterMaxWidth(for: regularBoardContainer))
        .frame(maxWidth: .infinity, alignment: .center)
        // Structural (#762 PR2 two-tier spacing contract) — additive to the
        // screen-margin padding below (→ ≥ 32 pt combined); fixed for
        // the same board-sizing reason as that screen margin.
        .padding(.horizontal, theme.spacing.medium)
        // #1022: the screen margin `body` used to apply to BOTH layouts.
        // Full-bleed is an iPhone-board rule (§3.4's cell table is three
        // iPhone widths); the Mac board sits in a capped 960/640 detail
        // column and iPad fills it (#1105), so both keep the margin they
        // had and are unchanged by #1022.
        .padding(theme.spacing.medium)
    }

    nonisolated private static let macOuterMaxWidth: CGFloat = 960
    nonisolated private static let macBoardMaxSide: CGFloat = 640

    /// #1121: the space each layout spends outside the board, for the shared
    /// narrow Mac fallback (`RegularBoardContainer.layoutSizeClass`).
    /// Measured platform facts, not derived: SwiftPM render on macOS 27.0,
    /// 2026-12-22, with an in-progress Easy board.
    /// - compact 368: header, the G4 control cluster (260 pt tall with macOS
    ///   button metrics) and the spacing between them. Host height minus the
    ///   board side gave 368 at both 700 and 500 pt tall.
    /// - regular 88: header and screen margins above and below the
    ///   side-by-side row. Measured 88 at 500 pt tall and 92 at 700 pt; the
    ///   smaller value is used because it can only overestimate the
    ///   side-by-side board, which keeps today's layout.
    /// - rail 217: the rail stops narrowing when the 3×3 digit grid reaches
    ///   its minimum, 3 × (57 pt label + ~5 pt glass chrome per side) + 2 × 8.
    /// Pinned by `BoardNarrowFallbackTests`; re-measure if it fails.
    nonisolated static let screenChrome = BoardScreenChrome(
        compactHeight: 368,
        regularHeight: 88,
        regularRailMinimumWidth: 217
    )

    // #1105: capped (Mac) keeps the locked 960pt outer column; fillsColumn
    // (iPad) removes the cap so the column takes the full width the parent
    // offers. `.infinity`, not `nil` — `.frame(maxWidth: nil)` logs a
    // SwiftUI runtime warning (same reason MS gives in
    // `MinesweeperBoardView.macOuterFrameMaxWidth`).
    nonisolated static func regularOuterMaxWidth(for container: RegularBoardContainer) -> CGFloat {
        switch container {
        case .cappedDetailPane: Self.macOuterMaxWidth
        case .fillsColumn: .infinity
        }
    }

    // #1105 PM ruling B: capped (Mac) keeps the locked 640pt width cap;
    // fillsColumn (iPad) lifts it so the board takes the column width.
    nonisolated static func regularBoardMaxWidth(for container: RegularBoardContainer) -> CGFloat {
        switch container {
        case .cappedDetailPane: Self.macBoardMaxSide
        case .fillsColumn: .infinity
        }
    }

    // #1105 PM ruling B: width cap lifted so the board takes the column
    // width; height cap left `nil` so the frame hugs the fitted square and
    // the whole regular stack keeps centring as a block in portrait (#1101
    // top-aligned MS because its frame improved, Sudoku's got worse under
    // top-align, so Sudoku keeps today's centred block — change only with
    // a new frame in hand).
    nonisolated static func regularBoardMaxHeight(for container: RegularBoardContainer) -> CGFloat? {
        switch container {
        case .cappedDetailPane: Self.macBoardMaxSide
        case .fillsColumn: nil
        }
    }

    // `.leading` keeps the board flush under the header title in
    // landscape, where the square is height-bound.
    nonisolated static func regularBoardAlignment(for container: RegularBoardContainer) -> Alignment {
        switch container {
        case .cappedDetailPane: .center
        case .fillsColumn: .leading
        }
    }

    /// Themed shared `MonetizationUI.BannerSlotView` (#441). The session model
    /// in the environment decides whether it shows (#1058); the board only
    /// suppresses it while paused. The slot is always built, so its identity
    /// and loaded banner survive a pause, and a hidden slot adds no spacing.
    private func themedBanner(horizontalPadding: CGFloat) -> some View {
        BannerSlotView(
            isSuppressed: viewModel.isPaused,
            // #688 item 2: was `theme.surface.placeholder.resolved` — mirrors
            // the MS fix in `MinesweeperBoardView` so both apps' banner
            // containers match their own page background instead of a
            // "card" tone that reads as a seam in dark mode.
            backgroundColor: theme.surface.background.resolved,
            progressTint: theme.accent.primary.resolved,
            captionColor: theme.text.secondary.resolved,
            // uiux-bugfix-plan P1-6 / #1084: text.secondary, not accent.muted
            // — the muted accent reads as a ghost on the paper ground even
            // at 16pt and full opacity.
            dismissTint: theme.text.secondary.resolved,
            horizontalPadding: horizontalPadding
        )
    }

    private var macBoardColumn: some View {
        boardWithOverlay
            .frame(
                maxWidth: Self.regularBoardMaxWidth(for: regularBoardContainer),
                maxHeight: Self.regularBoardMaxHeight(for: regularBoardContainer),
                alignment: Self.regularBoardAlignment(for: regularBoardContainer)
            )
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // #1022 scene exclusivity (design.md §4.3): when Completion's G6 panel
    // rises, board-scene G4 must LEAVE — "不是被蓋住,是真的 unmount" — and it
    // must equally be gone while paused. Both come off the ONE value that
    // already drives every board modal, `modalOverlayPresentation`
    // (BoardView+Completion.swift), nil exactly when no completion / pause /
    // leave-confirmation surface is up. Deliberately NO new observer and NO
    // preference key: #1020 removed `BoardModalOverlayActivePreferenceKey`
    // because observing it from the shell root unmounted the pushed board on
    // macOS, and #1019 proved `.disabled()` on the shell deadlocks the
    // overlay's own CTA.
    @ViewBuilder
    private var controlCluster: some View {
        if modalOverlayPresentation == nil {
            digitPad
        }
    }

    private var digitPad: some View {
        DigitPadView(
            pencilMode: viewModel.pencilMode,
            canUndo: viewModel.canUndo,
            canRedo: viewModel.canRedo,
            sizeClass: sizeClass,
            remainingCounts: (1...9).map { dgt in max(0, 9 - viewModel.board.cells.filter { $0 == UInt8(dgt) }.count) },
            armedDigit: viewModel.armedDigit,
            hasSelection: viewModel.selection != nil,
            // #722: routing (place-into-selection vs arm/disarm) lives on the
            // VM (`keypadDigit`), matching every other mutation on this board.
            onDigit: { digit in Task { await viewModel.keypadDigit(digit) } },
            onErase: { Task { await viewModel.eraseCell() } },
            onTogglePencil: { viewModel.togglePencil() },
            onUndo: { Task { await viewModel.undo() } },
            onRedo: { Task { await viewModel.redo() } }
        )
    }

    // MARK: - Layout
    //
    // The header (incl. the #540 Dynamic Type robustness via ViewThatFits)
    // lives in the sibling file BoardView+AccessibilityHeader.swift.

    private var boardWithOverlay: some View {
        // GeometryReader reports the offered size to its children but takes
        // the full offered frame for its own layout — so we read the offered
        // box here, compute the square `side`, and explicitly size both the
        // grid and the overlay to that square.
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let cellSide = side / CGFloat(Board.dimension)
            ZStack {
                // spacing-exempt: zero-gap — the board grid's own row/column
                // seams are cell geometry, not a spacing decision (#762 PR2).
                VStack(spacing: 0) {
                    ForEach(0..<Board.dimension, id: \.self) { row in
                        HStack(spacing: 0) {
                            ForEach(0..<Board.dimension, id: \.self) { col in
                                cell(row: row, column: col, side: cellSide)
                            }
                        }
                    }
                }
                .frame(width: side, height: side)
                // #1121: tests pin the narrow Mac fallback's chrome against this.
                .preference(key: BoardCellSidePreferenceKey.self, value: cellSide)
                // #1018: unit sweep above the grid. Its body is a `ZStack`
                // around a `ForEach` that is empty while no event is active,
                // so it adds no pixels then.
                UnitSweepOverlay(
                    entries: viewModel.cellFeedback.activeEvents,
                    plan: cellFeedbackMotionPlan,
                    boardSide: side
                )
            }
            // Centre the square grid within the GR's offered rectangle so
            // the board sits inline with the surrounding header/digit pad
            // padding instead of sticking to the leading edge.
            .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
        }
        .aspectRatio(1, contentMode: .fit)
    }

}
