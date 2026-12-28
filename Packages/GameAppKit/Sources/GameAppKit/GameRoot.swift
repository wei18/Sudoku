// GameRoot — shared game-agnostic app-root container (#448 step 3).
//
// Owns the common Root shape every game shares:
//   - the generic `GameShellUI.RootShellView` (#1020: a 3-tab `sidebarAdaptable`
//     TabView with one navigation path per tab)
//   - launch-time `bootstrap()` via `.onAppear { Task { … } }`
//   - the bottom toast overlay
//   - SDD-003 Epic 1: fullScreenCover modal for board routes
//   - (retired #674: the modal no longer carries its own top-chrome elapsed
//     timer — see the SDD-003 OQ-001 note below and GameModalContent's doc)
//
// Game-specific bits stay app-side: each game supplies the root content for the
// three tabs through `tabRoot(_:)` (wired from `GameConfig.makeTabRoot`), and
// `makeGameApp` layers the shared `.attPrimerSheet(...)` on top.
//
// #1020 note on the fullScreenCover: it is attached HERE, to the result of
// `RootShellView`, so its content sits OUTSIDE the shell's TabView. That is why
// an iOS board inherits no `\.boardModalOverlayCoordinator` and keeps rendering
// its Pause/Completion overlay in place, while a pushed (macOS / iPad) board
// hoists its overlay out to a ZStack sibling of the TabView instead — locked by
// the overlay's own scrim geometry + `.isModal` AX pruning, not by disabling
// the TabView. See `GameShellUI.BoardModalOverlayHoist`.
//
// SDD-003 Epic 1 — Modal game presentation:
// Board routes are presented as fullScreenCover modals (R1.1).
// Hub VMs still `path.append(boardRoute)`. On iOS a card tap is intercepted
// before the path is stored (#1132, `GameRootViewModel+BoardZoom`); the resume
// pill and deep links push for real and `GameBoardRedirect` presents them.
// The Pause overlay's Leave button now handles the leave flow directly (no separate
// confirmationDialog — Epic 2 replaced by the unified pause menu).
//
// SDD-003 OQ-001 — Timer nav-bar item (retired #674):
// `GameRoot` still owns a `GameChromeState` instance injected via
// `.environment(\.gameChrome, …)` into the fullScreenCover hierarchy, but as of
// #674 neither board reads it any more — the modal's fixed-offset chrome-timer
// capsule overlapped the board's first grid row on some devices, so the timer
// moved permanently into each board's own header/status row instead (both
// push and modal presentation). The seam is kept (not deleted) as a possible
// injection point; see `GameChromeState.swift` for the follow-up note.
//
// Note on `.onAppear { Task { … } }` (NOT `.task { … }`): the original #361 arm64
// device Release link failure — an opaque `.task` descriptor linking undefined
// (sim / macOS / Debug build fine) — was at THIS app-root composition bootstrap, so
// it stays on `.onAppear`. `bootstrap()` is a one-shot boot with its own idempotency
// guard, so `.task`'s disappear-cancellation isn't needed. NOTE (#607): the rule is
// scoped to the app-root bootstrap, NOT a blanket ban — leaf-view one-shot `.task`
// bootstraps (Settings / Daily hub / banner) verify link-clean in an arm64 device
// Release archive (build 202606260559). #361 / #4499

public import SwiftUI
public import GameShellUI
public import MonetizationUI

public struct GameRoot<Route: Hashable & Sendable, TabRoot: View, Accessory: View>: View {
    // The app-side Root owns the VM as `@State`; GameRoot holds the same
    // `@Observable` reference. Property access in `body` registers observation,
    // so a plain stored reference (not a second `@State`) is correct here and
    // keeps single ownership.
    private let viewModel: GameRootViewModel<Route>
    /// The session's one banner model (#1058). GameRoot starts it, drives its
    /// foreground repoll, and re-injects it on the board cover. The primary
    /// `\.bannerSession` injection sits on the `GameRoot(…)` value in
    /// `makeGameApp`, next to `\.theme`.
    private let bannerSession: BannerSessionModel
    private let routeFactory: any RouteFactory<Route>
    // #1041: threaded straight into `RootShellView`'s fixed sidebar Settings
    // row (iPad regular / macOS) — the same route `GameConfig.settingsRoute`
    // already supplies to the per-tab gear (`TabRootChrome`, via `MakeGameApp`).
    private let settingsRoute: Route
    private let toastController: ToastController?
    private let successTint: Color
    private let failureTint: Color
    private let infoTint: Color
    private let tabRoot: (AppTab) -> TabRoot
    // #1024: forwarded straight into `RootShellView`'s `tabViewBottomAccessory`
    // content (design.md §2.4). `MakeGameApp` supplies the real (monetization)
    // content on iOS and `{ EmptyView() }` on macOS — this type stays agnostic
    // either way, same as `tabRoot`.
    private let bottomAccessory: () -> Accessory

    // SDD-003 OQ-001: single chrome state instance, owned here so it outlives
    // individual modal presentations. Reset on dismiss so a stale label from a
    // previous game never bleeds into a new one. `@State` gives it stable
    // identity across body re-evaluations — the board view holds an `@Environment`
    // reference to the same object and mutates it in its timer loop.
    #if os(iOS)
    @State private var chromeState = GameChromeState()
    #endif

    // #1080: the accessory's banner lease, owned HERE (not by
    // `BannerAccessoryView` itself) so it outlives `tabViewBottomAccessory`'s
    // native re-hosting of its content — see
    // `meetings/2026-09-11_1058-slot-model-design.md` §"Externally owned
    // lease (#1080)". `GameRoot` is the scene-lifetime owner every other
    // `@State` on this type already relies on (`chromeState` above), and
    // injecting it here (not in GameShellKit) is what keeps GameShellKit
    // itself zero-dependency on monetization types.
    @State private var accessoryLease = BannerSlotLease()

    // #1132: one namespace for the hub thumbnails and the board cover.
    @Namespace private var zoomNamespace
    @Environment(\.boardZoomMode) private var zoomMode

    @Environment(\.scenePhase) private var scenePhase

    // #823 / #1042: the join point between a board's terminal-persist Task
    // and the teardown-triggered hub refresh now lives on
    // `GameRootViewModel.persistJoin` (one join per root VM), not as a
    // separate `@State` here — `pathBinding(for:)` threads it through for
    // every tab, mac and iOS alike. See `TerminalPersistJoin`'s doc for the
    // full race.

    public init(
        viewModel: GameRootViewModel<Route>,
        bannerSession: BannerSessionModel,
        routeFactory: any RouteFactory<Route>,
        settingsRoute: Route,
        toastController: ToastController?,
        successTint: Color,
        failureTint: Color,
        infoTint: Color,
        @ViewBuilder tabRoot: @escaping (AppTab) -> TabRoot,
        @ViewBuilder bottomAccessory: @escaping () -> Accessory
    ) {
        self.viewModel = viewModel
        self.bannerSession = bannerSession
        self.routeFactory = routeFactory
        self.settingsRoute = settingsRoute
        self.toastController = toastController
        self.successTint = successTint
        self.failureTint = failureTint
        self.infoTint = infoTint
        self.tabRoot = tabRoot
        self.bottomAccessory = bottomAccessory
    }

    public var body: some View {
        shellContent
            // #1058: the banner session's foreground repoll (#341). Observed
            // here — always mounted, never `EmptyView` — rather than on any
            // slot; the boards' own scenePhase flush observers are separate.
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                Task { await bannerSession.sceneDidBecomeActive() }
            }
            .onAppear {
                Task { await viewModel.bootstrap() }
                Task { await bannerSession.start() }
            }
            // #761: route views (e.g. the Daily hubs) read this to refresh
            // after a game session ends — see `GameRootViewModel.sessionTeardownCount`.
            .environment(\.gameSessionTeardownCount, viewModel.sessionTeardownCount)
            // #1021 CR3b: route views read this to react to becoming the
            // active tab again — see `GameRootViewModel+Environment.swift`.
            .environment(\.gameSelectedTab, viewModel.selectedTab)
            // #823: board views register their in-flight terminal-persist
            // Task here before dismissing — see `TerminalPersistJoin`.
            .environment(\.terminalPersistJoin, viewModel.persistJoin)
            // #685: moved here from the former `universalRootModifiers` helper
            // (called once from the plain `makeGameApp` function, outside any
            // View's own `body`). That outer attachment point never got
            // revisited by SwiftUI's Observation-driven invalidation once
            // mounted — flipping `showGameCenterSignedOutAlert` never made the
            // alert reappear (confirmed via instrumented sim repro: the
            // Binding's `get` fired at initial mount and never again after the
            // flag flipped true). Mounting it inside `GameRoot.body` — the
            // same pattern the `fullScreenCover` binding below already uses
            // successfully — keeps it inside an actively re-evaluated View body
            // so the Observable flag reliably re-triggers presentation.
            .alert(
                "Sign in to Game Center",
                isPresented: Binding(
                    get: { viewModel.showGameCenterSignedOutAlert },
                    set: { viewModel.showGameCenterSignedOutAlert = $0 }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Sign in to Game Center to compare with others.")
            }
            .toastOverlay(
                toastController,
                successTint: successTint,
                failureTint: failureTint,
                infoTint: infoTint
            )
            // SDD-003 Epic 1: fullScreenCover replaces push navigation for board
            // routes on iOS. On macOS `fullScreenCover` is unavailable; the Mac
            // board stays a NavigationStack push.
            // The `#if` keeps the shared target building for both platforms.
            #if os(iOS)
            .fullScreenCover(isPresented: Binding(
                get: { viewModel.isGamePresented },
                set: { presented in
                    // A plain fullScreenCover has no interactive dismiss, and the
                    // #1132 zoom (which adds one) disables it, so in practice this
                    // setter only fires when we set it to `false`.
                    if !presented {
                        // #823: pass the join so the teardown counter bump
                        // waits (bounded) for any in-flight terminal-persist
                        // save the dismissing board registered.
                        viewModel.dismissGame(persistJoin: viewModel.persistJoin)
                        chromeState.reset()
                    }
                }
            )) {
                if let route = viewModel.activeGameRoute {
                    GameModalContent(
                        view: routeFactory.view(for: route, path: nil),
                        chromeState: chromeState
                    )
                    // #674: the chrome timer capsule is retired — the boards
                    // render their own in-header timer and no longer read this
                    // key. The injection stays only so the dormant seam keeps
                    // compiling until the follow-up removal.
                    .environment(\.gameChrome, chromeState)
                    // #1058: belt-and-braces re-injection; the `\.theme`-level
                    // injection in `makeGameApp` already reaches cover content.
                    .environment(\.bannerSession, bannerSession)
                    // #1132: the namespace goes outside the destination
                    // modifier, which reads it.
                    .boardZoomDestination(source: viewModel.boardZoomSource)
                    .environment(\.boardZoomNamespace, liveZoomNamespace)
                }
            }
            #endif
    }

    private var liveZoomNamespace: Namespace.ID? {
        zoomMode == .live ? zoomNamespace : nil
    }

    private var shellContent: some View {
        RootShellView(
            // A tab switch is a plain state write with no side effects —
            // design.md §3.6.2 / N-AB: switching tabs is not a pop, so it must
            // not refresh the resume pill.
            selectedTab: Binding(
                get: { viewModel.selectedTab },
                set: { viewModel.selectedTab = $0 }
            ),
            // #1020: one binding per tab. The shrink detection that used to
            // live in this setter now lives in `setPath(_:for:_:)` so it is
            // unit-testable without SwiftUI — and, crucially, so it fires for
            // ANY tab's path shortening rather than only the visible one
            // (§3.6.2 ①; completing a Practice game and switching back to Today
            // used to leave a stale pill).
            //
            // #675: on macOS a board is a `NavigationStack` push, so its Leave /
            // completion Close pops the path directly instead of going through
            // `dismissGame()`. #761: the shrink also bumps the teardown counter
            // the hubs observe. #912: `handlePathShrink` filters the iOS
            // board-OPEN false positive (`GameBoardRedirect` popping its
            // synthetic entry) via `isGamePresented`. #823: the join lets that
            // bump wait (bounded) for an in-flight terminal CloudKit save —
            // same race as the `fullScreenCover` branch above.
            // #1042: built by `GameRootViewModel.pathBinding(for:)` — the same
            // factory the apps' tab roots use, so hub-originated writes share
            // this contract.
            path: viewModel.pathBinding(for:),
            routeFactory: routeFactory,
            settingsRoute: settingsRoute,
            tabRoot: tabRoot,
            // #1079: drives `tabViewBottomAccessory(isEnabled:)` — this read
            // happens inside `shellContent`, which is only ever evaluated
            // from `body`, so `@Observable`'s dependency tracking picks up
            // `bannerSession.isVisible` changes and re-renders the shell.
            bottomAccessoryIsEnabled: bannerSession.isVisible,
            bottomAccessory: bottomAccessory
        )
        // #1080: the accessory's own externally-owned lease, scene-lifetime
        // via `accessoryLease` above.
        .environment(\.bannerAccessoryLease, accessoryLease)
        // #1132: the thumbnails' side of the zoom.
        .environment(\.boardZoomNamespace, liveZoomNamespace)
        .environment(\.openBoard, BoardZoomOpener(origin: viewModel.zoomOrigin))
    }
}

// MARK: - GameModalContent

/// Wraps the route factory's game view for the fullScreenCover modal.
///
/// #674: previously also rendered a top-left elapsed-timer capsule
/// (SDD-003 OQ-001) at a fixed `.padding(.top, 56)`. That fixed offset
/// overlapped the board's own header row / grid first row on some devices
/// (owner report, #674) because it was positioned independent of where the
/// board's actual header landed. The timer now lives permanently in each
/// board's own header/status row (SudokuUI.BoardView / MinesweeperUI's
/// MinesweeperBoardView, mirroring MS's #663 uplift) instead of this
/// separate chrome layer, so `GameModalContent` no longer renders anything
/// beyond the game view itself.
///
/// Leave is handled by the unified PauseOverlayView in each board, which
/// provides a Leave button that calls `dismiss()` directly (Epic 2 removed
/// the former ✕ close button + confirmationDialog pattern).
///
/// Kept as a separate named type (not an inline closure body) so view identity
/// is stable across body re-evaluations.
private struct GameModalContent: View {
    let view: AnyView
    /// #674: neither board still feeds `chromeState.elapsedLabel` /
    /// `isHidingChrome` (both retired their chrome-timer calls once their
    /// header/status row took over rendering). Kept as an injection seam
    /// rather than deleted outright — see the follow-up note in
    /// `GameChromeState.swift` — but no longer read here.
    let chromeState: GameChromeState

    var body: some View {
        view
    }
}
