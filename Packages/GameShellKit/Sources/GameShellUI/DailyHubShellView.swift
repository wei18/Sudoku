// DailyHubShellView — generic Daily hub chrome + responsive card grid.
//
// Owns the parts of a "today's puzzles" hub that don't change across games:
//   - chrome triple (`.frame.infinity` + `.background(Color)` + `.navigationTitle`)
//   - the 1-or-3-column `LazyVGrid` inside a `ScrollView` with `.padding(16)`
//   - the state switch over `HubLoadState<Item>` (idle / loading / loaded /
//     empty / failed)
//   - the `Button { onItemTap } label: { card }`.buttonStyle(.plain) wrapper
//
// The caller supplies:
//   - the title (as `LocalizedStringKey`)
//   - the resolved theme background `Color` (DI via init — shells do not
//     read `@Environment(\.theme)`; mirrors PR X4 SettingsShellView)
//   - the load state (lifted from the caller's view-model state machine
//     via a value-level map; see `SudokuUI.DailyHubView` for an example)
//   - the per-item card builder (`@ViewBuilder card`)
//   - the failure overlay builder (`@ViewBuilder failure`); kept caller-
//     provided so each game owns its own warning copy + tinting tokens
//   - the empty-state overlay builder (`@ViewBuilder empty`), defaulting to
//     `Color.clear` so existing callers (Minesweeper) compile unchanged.
//     #768: Sudoku now supplies an inline icon+message+action block here
//     instead of layering a system `.alert` on top of a blank shell.
//   - the per-item tap action
//   - `opensBoard` (#1132): whether that tap pushes a board. Only then does it
//     go through `openBoard` (on iOS the root presents the pushed board from
//     this card instead of pushing it). Other destinations, such as a
//     completed card's review, push as usual. Defaults to `true`.
//   - the `header` slot (#840): rendered ABOVE the content in every state —
//     idle/loading/loaded/empty/failed — the same injected-slot shape the
//     retired HOME scaffold used. Defaults to `EmptyView` so existing callers
//     compile unchanged. Sudoku/MS inject their `DailyStripView` /
//     `MinesweeperDailyStripView` week strip here so it SCROLLS WITH the
//     card grid in `.loaded` (it now lives inside the same `ScrollView`,
//     ahead of the `LazyVGrid`) instead of being pinned above a fixed
//     shell (#840 — owner-reported: the trio scrolled UNDER a fixed strip).
//     For the non-scrolling states (idle/loading/empty/failed) there is no
//     scroll container to join, so the header still renders, just above
//     the centered content, preserving the #774 "never disappears" property.
//   - the `loading` slot (#1021 Phase B, additive): rendered in the content
//     area for `.idle`/`.loading`, in place of the default `ProgressView`.
//     design.md §3.1's `loading` row requires grid-preserving skeleton
//     CARDS ("保留格線結構,不是空白方塊"), not a bare spinner — the shell
//     stays agnostic to what a "card" looks like, so this slot lets each
//     caller supply its own skeleton grid (e.g. 3 `DailyCardContent(model:
//     .skeleton)` rows) while every OTHER existing caller that doesn't pass
//     one keeps the original spinner via the default.
//
// #1096: the shell no longer takes a slot below the scroll region for an
// app-injected ad banner (Epic 5 — Banner Coverage Expansion) — no
// production caller has filled that slot since #1020, and the banner now
// lives in the shared `tabViewBottomAccessory` (#1024).
//
// `.task { bootstrap() }` is NOT owned by the shell — same precedent as X4
// (SettingsShellView owns no side-effect modifiers). The caller applies
// that on top of the shell.

public import SwiftUI

public struct DailyHubShellView<Item, Card, Failure, Empty, Header, Loading>: View
where Item: Hashable & Sendable & Identifiable, Card: View, Failure: View, Empty: View, Header: View, Loading: View {
    private let title: LocalizedStringKey
    private let backgroundColor: Color
    private let state: HubLoadState<Item>
    private let card: (Item) -> Card
    private let failure: (String) -> Failure
    private let empty: () -> Empty
    private let onItemTap: (Item) -> Void
    private let opensBoard: (Item) -> Bool
    private let header: Header
    private let loading: () -> Loading

    // Structural spacing (#762 PR1 two-tier spacing contract). This shell
    // deliberately does not read `@Environment(\.theme)` for colors (DI via
    // init, mirrors SettingsShellView) — `SpacingTokens()`'s defaults are
    // theme-invariant, so reading the type directly keeps `screenEdgeInset`
    // routed through the token type without a live environment dependency.
    // `cardGridGap` (12pt) predates the 5-tier scale and has no matching
    // field, so it's a plain named constant instead.
    private let screenEdgeInset = SpacingTokens().medium
    private let cardGridGap: CGFloat = 12

    public init(
        title: LocalizedStringKey,
        backgroundColor: Color,
        state: HubLoadState<Item>,
        @ViewBuilder card: @escaping (Item) -> Card,
        // #1021 CR2 M7: defaults to `Color.clear` (mirrors `empty:`'s own
        // default below) — since BOTH apps route every reachable state
        // through `.idle`/`.loading`/`.loaded`/`.empty` now (a phase-1 fetch
        // failure renders degraded skeleton CARDS via `.loading` instead of
        // this overlay), `.failed` is unreachable in either app's
        // `HubLoadState` lift and neither caller needs to supply this
        // closure anymore.
        @ViewBuilder failure: @escaping (String) -> Failure = { _ in Color.clear },
        @ViewBuilder empty: @escaping () -> Empty = { Color.clear },
        onItemTap: @escaping (Item) -> Void,
        opensBoard: @escaping (Item) -> Bool = { _ in true },
        @ViewBuilder header: () -> Header = { EmptyView() },
        @ViewBuilder loading: @escaping () -> Loading = { ProgressView().controlSize(.large) }
    ) {
        self.title = title
        self.backgroundColor = backgroundColor
        self.state = state
        self.card = card
        self.failure = failure
        self.empty = empty
        self.onItemTap = onItemTap
        self.opensBoard = opensBoard
        self.header = header()
        self.loading = loading
    }

    public var body: some View {
        VStack(spacing: 0) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(backgroundColor)
        .navigationTitle(title)
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .idle, .loading:
            // #840: `header` joins every non-scrolling state too (no
            // ScrollView to ride here — see `cardList` for the `.loaded`
            // case, where it scrolls WITH the grid instead).
            VStack(spacing: 0) {
                header
                loading()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        case .loaded(let items):
            cardList(items)
        case .empty:
            // #768: caller-provided inline block (defaults to `Color.clear`
            // for callers with no reachable `.empty` state, e.g. Minesweeper).
            VStack(spacing: 0) {
                header
                empty()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        case .failed(let reason):
            VStack(spacing: 0) {
                header
                failure(reason)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    @ViewBuilder
    private func cardList(_ items: [Item]) -> some View {
        // #840: `header` sits ahead of the grid INSIDE the same `ScrollView`
        // so it scrolls with the trio instead of staying pinned above a
        // fixed shell (owner-reported regression from #774's original
        // "sibling above the shell" placement).
        ScrollView {
            VStack(spacing: 0) {
                header
                LazyVGrid(columns: columns, spacing: cardGridGap) {
                    ForEach(items) { item in
                        Button {
                            tap(item, opener: openBoard)
                        } label: {
                            card(item)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(screenEdgeInset)
            }
        }
    }

    /// Internal, not inlined in the button, so a test can drive the gate.
    func tap(_ item: Item, opener: BoardZoomOpener) {
        guard opensBoard(item) else { return onItemTap(item) }
        // #1132: this card's thumbnail is the zoom source.
        opener(from: .daily("\(item.id)")) { onItemTap(item) }
    }

    @Environment(\.openBoard) private var openBoard
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var columns: [GridItem] {
        Array(
            repeating: GridItem(.flexible()),
            count: DailyHubGridLayout.columnCount(sizeClass: sizeClass, dynamicTypeSize: dynamicTypeSize)
        )
    }
}

/// Shared column-count rule for the Daily grid AND its per-app loading
/// skeleton (which must reflow identically so the grid doesn't visibly jump
/// once real data lands — see `DailyHubView`/`MinesweeperDailyHubView`
/// `skeletonColumns`). Hoisted out of the generic `DailyHubShellView` so
/// callers don't have to spell its full generic signature just to reuse the
/// rule. #1021 Phase G: an accessibility Dynamic Type size (AX1–AX5) forces
/// a single column REGARDLESS of size class — at AX3 on a 834pt-wide iPad,
/// three ~262pt columns wrap every status word onto its own line (and
/// hyphenate), which design.md §5.6/§7 forbids even though nothing is
/// clipped.
public enum DailyHubGridLayout {
    public static func columnCount(sizeClass: UserInterfaceSizeClass?, dynamicTypeSize: DynamicTypeSize) -> Int {
        guard !dynamicTypeSize.isAccessibilitySize else { return 1 }
        return sizeClass == .regular ? 3 : 1
    }
}
