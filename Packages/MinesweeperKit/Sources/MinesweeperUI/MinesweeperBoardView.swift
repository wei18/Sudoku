// MinesweeperBoardView — MVP SwiftUI board renderer.
//
// Renders an `MinesweeperGameViewModel` as a row-major grid of cell buttons:
//   - Tap = reveal OR flag, depending on the on-screen Reveal/Flag mode toggle
//     (#278 Tier-0 #3 — discoverable, works on iPhone tap + Mac click).
//   - Long-press (iOS) / secondary click via context menu (macOS) = toggle flag
//     (accelerators, available in either mode).
//
// The board grid is sized by a GeometryReader (#278 Tier-0 #1/#2): cell side is
// derived from the offered rect, fitting the NON-SQUARE board by its longer axis,
// and the board scrolls instead of shrinking below a tap-target floor.
//
// Win/lose overlay is plain Text on a translucent backdrop — no animation,
// no haptics, no localization (English inline per dispatch spec).

// swiftlint:disable file_length
// Over the 400 limit. The #297 snapshot seam + #329 mode threading + #434
// pause/resume (toolbar toggle + board-cover overlay) pushed a file that was
// already at the limit further over it; the view is cohesive (one board renderer +
// its layout/overlay) and extracting a helper for a test seam would be a larger,
// non-surgical change. Mirrors the SudokuUI/Board/GameViewModel.swift precedent.

public import SwiftUI
public import GameAudio
public import GameCenterClient
// #1023 Phase B: `public` — `fetchStreakAdvance`'s public init param exposes
// GameShellUI's `CompletionStreakAdvance` in this view's public API.
@_spi(BoardGeometry) public import GameShellUI
public import MinesweeperEngine
import MonetizationUI
internal import MinesweeperGameState
public import MinesweeperPersistence
public import Telemetry
// #720 G3: `LastSelectionStore` backs the tap-mode persistence below.
// MinesweeperUI already depends on GameAppKit for `GameRootViewModel`, so this
// is not a new module edge.
internal import GameAppKit
// #814: `ReminderPrimerCoordinator` (SettingsUI) appears in the public inits'
// `makeDailyReminderPrimer` builder — mirrors Sudoku's BoardView import.
public import SettingsUI

public struct MinesweeperBoardView: View {

    @Environment(\.theme) private var theme
    // #298 #6 (Tier-1 leftover): drive the Mac 2-column side-rail layout. On
    // iPad/Mac (regular width) the board + a control rail sit side-by-side,
    // mirroring Sudoku's BoardView.macLayout; iPhone (compact) keeps the
    // vertical stack. swiftui-interaction-footguns: read `horizontalSizeClass`,
    // which is `.regular` on Mac, not a hardcoded `#if os(macOS)`.
    @Environment(\.horizontalSizeClass) private var environmentSizeClass
    // #1101: which sizing rule `macLayout` applies to the board viewport on a
    // regular-width host — iPad fills the column, Mac stays capped to the
    // 900/600 detail-pane rule. Platform-defaulted; tests override it.
    @Environment(\.regularBoardContainer) private var regularBoardContainer
    // #1121: the board screen's own size, read by the narrow Mac fallback.
    // `nil` until the first layout pass reports it.
    @State private var boardScreenSize: CGSize?
    /// The size class this board screen lays out with. A narrow Mac window
    /// gets `.compact` when that gives the bigger board (#1121,
    /// `RegularBoardContainer.layoutSizeClass`, shared with Sudoku's
    /// `BoardView`), so the layout and the pause toggle switch together.
    private var sizeClass: UserInterfaceSizeClass? {
        regularBoardContainer.layoutSizeClass(
            for: environmentSizeClass, size: boardScreenSize, chrome: Self.screenChrome, spacing: theme.spacing
        )
    }
    // #1018 (design.md §6 M13): the reveal wave's plan (Reduce Motion form +
    // timing), resolved once by GameShellUI's `cellFeedbackMotionPlan`; each
    // cell gets its own input from it, mirroring SudokuUI's `BoardView`.
    @Environment(\.cellFeedbackMotionPlan) private var cellFeedbackMotionPlan
    // #455 step 4: app-backgrounding is a save point (the other two are pause
    // and terminal reveal, both inside the VM). Mirrors Sudoku's
    // scenePhase-triggered flush (§How.5.5).
    @Environment(\.scenePhase) private var scenePhase
    // #615: dismisses the presenting fullScreenCover so the Completion overlay's
    // Close returns to the hub — mirrors Sudoku's BoardView.dismiss (close-to-hub).
    @Environment(\.dismiss) private var dismiss
    // #823: join point the Close/Play Again handlers register the in-flight
    // terminal-persist Task with, right before calling `dismiss()` — see
    // `TerminalPersistJoin`.
    @Environment(\.terminalPersistJoin) private var persistJoin
    // #762 PR3: content-tier spacing (two-tier contract, design-system.md
    // §Spacing scale). Each wraps a self-contained content flow (the Mac
    // control rail's own stack / the mode-toggle chip's label / the two-row
    // status-bar fallback), mirroring GameShellUI's `PracticeHubShellView`
    // main-content-stack and `HomeModeCard.cardPadding` precedents (PR1) —
    // NOT screen margins, card-outer gaps, or board-cell geometry, which stay
    // structural per the contract and are called out at their call sites below.
    @ScaledSpacing(.medium) private var railContentGap
    @ScaledSpacing(.small) private var toggleChipPadding
    @ScaledSpacing(.extraSmall) private var twoRowStatusGap

    @State private var viewModel: MinesweeperGameViewModel
    // #278 Tier-0 #3: on-screen reveal/flag mode. View-local because it has no
    // engine semantics — it only routes which action a cell tap fires. Mirrors
    // Sudoku's pencil-mode toggle as a discoverable primary control.
    // #720 G3: seeded from `UserDefaults` (via `LastSelectionStore`) instead of
    // always starting at `.reveal`, so the player's last tap-mode choice
    // survives opening a new board.
    // #796: the seed read moved out of this property initializer (which ran
    // against `Self.tapModeStore`, hard-wired to `UserDefaults.standard`) and
    // into both `init` bodies below, so it can read the injected
    // `tapModeDefaults` instead. The swiftpm test host's persistent defaults
    // domain otherwise leaks a prior run's `tapMode` value into every
    // snapshot recording — see `tapModeDefaults` below. `internal` (not
    // `private`), mirroring `tapModeKey` below, so
    // `MinesweeperBoardViewTapModeTests` can assert the injected store
    // actually seeds this value without a live SwiftUI render tree.
    @State var interactionMode: InteractionMode
    // #292: the Completion overlay's VM. Held in `@State` so it survives the
    // board's recomputes (the status bar's 1 Hz TimelineView re-runs `body`
    // every second) — building it inline would reset its leaderboard-slice
    // fetch on every tick. Populated lazily the first time the board reaches a
    // terminal state, cleared on Retry. swiftui-interaction-footguns: a
    // recompute-rebuilt @Observable VM loses its loaded state + re-fires .task.
    @State private var completionViewModel: MinesweeperCompletionViewModel?
    // #814 (mirrors Sudoku BoardView's `completionReminderPrimer`, #610): the
    // Daily-win reminder primer coordinator, built alongside the Completion VM
    // on the terminal transition and cleared with it. Held in `@State` so it
    // survives body recomputes without resetting its auth-check state.
    @State private var completionReminderPrimer: ReminderPrimerCoordinator?
    // #1023: `.allDone` default — never claims a "Next" that doesn't exist
    // while `fetchDailyProgress` is still resolving.
    @State var dailyCompletionProgress: MinesweeperDailyCompletionProgress = .allDone
    // #1023 Phase B: `nil` default — no streak section renders until (and
    // unless) `fetchStreakAdvance` resolves a value.
    @State var streakAdvance: CompletionStreakAdvance?
    // #681: the pre-first-tap `.idle` board has no exit — `PauseOverlayView` is
    // only mounted while `viewModel.isPaused` (== session `.paused`), and
    // `MinesweeperSession.pause()` deliberately no-ops unless `.playing` (mine
    // placement defers to the first reveal, so pausing an untouched board is
    // meaningless). Rather than force the session through an illegal
    // idle→paused transition, this is a view-local flag: the header button
    // shows the SAME overlay without touching session state at all. Resume just
    // hides it again (no session call); Leave still dismisses as normal.
    @State private var showIdleLeaveOverlay = false
    // #815: pinch-to-zoom committed scale, composed ON TOP of the #764
    // `cellSizing` ladder result (never inside it — `cellSizing` stays a pure
    // floor/branch decision with its own frozen unit tests). Applies only to
    // the two SCROLL branches (`heightFitScrollHorizontal` /
    // `pinnedFloorScrollBoth`) — see the design note on `pinchToZoomGesture`
    // below for why the `fitted` branch (Beginner, typically) is excluded.
    // Deliberately view-local `@State`, never written to `UserDefaults`:
    // #815 scope requires zoom to reset per board session, not persist. It IS
    // reset explicitly on a VM-identity change (new board) — see the
    // `ObjectIdentifier`-keyed `.onChange` in `body` below, mirroring the
    // existing VM-identity-keyed ticker/BGM `.task(id:)`s.
    @State private var zoomScale: CGFloat = 1.0
    // Live in-gesture magnification factor. `@GestureState` auto-resets to
    // 1.0 the instant the pinch ends or is cancelled, so `pinchToZoomGesture`
    // below has exactly one commit point (`.onEnded`) and can never leak a
    // stale in-flight value into the next gesture.
    @GestureState private var pinchMagnification: CGFloat = 1.0
    // #292: Game Center client forwarded into the Completion overlay's
    // leaderboard-slice VM. Optional so MVP / preview callsites stay no-op
    // (the slice degrades to the sign-in affordance, never blocking the win).
    private let gameCenter: (any GameCenterClient)?
    // #297: snapshot / preview seam. `true` skips the in-body ticker `.task` so
    // a pre-seeded board survives capture and no Completion overlay is drawn
    // over a loss board. Defaults `false` — production never sets it, so the
    // live refresh path is preserved. Pairs with `MinesweeperGameViewModel(seeded:)`.
    private let suppressTickerForSnapshot: Bool
    // #329: daily/practice classification, forwarded to the rebuilt VM on Retry
    // so a retried board keeps the same submit-gating as the original. The
    // `viewModel:` init path takes the VM's mode as already-decided (Retry uses
    // `viewModel.mode`); the `difficulty:seed:` init path threads it explicitly.
    // Defaults `.practice` — the most cautious (no daily submit) value.
    // `internal` (not `private`) — `MinesweeperBoardView+Completion` reads it.
    let mode: GameMode
    // #330 P2: gameplay-audio seam, held at the board so it can (a) start the
    // looping BGM when the board appears and (b) be re-threaded into the VM that
    // Retry rebuilds in place. Defaults `NoopSoundPlaying` so preview / snapshot /
    // MVP callsites stay silent; production wires `LiveSoundPlayer` via the
    // route factory. The `viewModel:` init derives it from the supplied VM is NOT
    // possible (the VM keeps its player private), so callers that pass a built VM
    // also pass the same player for BGM/Retry — defaulting to Noop is safe.
    private let soundPlayer: any SoundPlaying
    // #652: Play Again CTA. When wired, the completion overlay shows "Play Again"
    // above Close. The closure receives the current difficulty so the caller can
    // dismiss and start a fresh board at the same level. `nil` → Close-only
    // (existing behavior; snapshot tests are unaffected).
    // `internal` (not `private`) — `MinesweeperBoardView+Completion` reads it.
    let onPlayAgain: ((Difficulty) -> Void)?
    // #814 (mirrors Sudoku BoardView's `makeDailyReminderPrimer`, #610): builds
    // a fresh daily-ready primer coordinator per Daily-WIN completion mount.
    // Injected as a closure so ALL reminder wiring stays in composition
    // (LiveRouteFactory ← Live.swift ← GameDeps); this view only decides WHEN
    // (Daily win — see `makeReminderPrimer()` below). `nil` in previews /
    // tests → no primer, byte-identical Completion overlay.
    private let makeDailyReminderPrimer: (@MainActor () -> ReminderPrimerCoordinator)?
    // #1023: resolves the post-Daily-WIN CTA row (§3.5) — "is there another
    // difficulty left today, and if so, which + its puzzleId/seed". Mirrors
    // `makeDailyReminderPrimer`'s injection shape.
    private let fetchDailyProgress: (@MainActor () async -> MinesweeperDailyCompletionProgress)?
    // Presents the next daily entry returned by `fetchDailyProgress`.
    let onDailyNext: ((MinesweeperDailyEntry) -> Void)?
    // #1023 Phase B: resolves the M3/M4 streak-ritual pre/post state on a
    // Daily WIN. Mirrors `fetchDailyProgress`'s injection shape.
    private let fetchStreakAdvance: (@MainActor () async -> CompletionStreakAdvance?)?
    // #796: the store backing the tap-mode toggle's seed/persist round trip
    // (#720 G3). Defaults `.standard` so every production call site compiles
    // and behaves unchanged; snapshot/ASC-screenshot tests MUST pass an
    // isolated `UserDefaults(suiteName:)` instead — the swiftpm test host's
    // shared `.standard` domain otherwise leaks a prior run's `tapMode` key
    // into deterministic recordings (found during #786's re-record).
    private let tapModeDefaults: UserDefaults

    public init(
        viewModel: MinesweeperGameViewModel,
        gameCenter: (any GameCenterClient)? = nil,
        soundPlayer: any SoundPlaying = NoopSoundPlaying(),
        onPlayAgain: ((Difficulty) -> Void)? = nil,
        makeDailyReminderPrimer: (@MainActor () -> ReminderPrimerCoordinator)? = nil,
        fetchDailyProgress: (@MainActor () async -> MinesweeperDailyCompletionProgress)? = nil,
        onDailyNext: ((MinesweeperDailyEntry) -> Void)? = nil,
        fetchStreakAdvance: (@MainActor () async -> CompletionStreakAdvance?)? = nil,
        suppressTickerForSnapshot: Bool = false,
        completionViewModelForSnapshot: MinesweeperCompletionViewModel? = nil,
        tapModeDefaults: UserDefaults = .standard
    ) {
        self._viewModel = State(initialValue: viewModel)
        self.gameCenter = gameCenter
        self.soundPlayer = soundPlayer
        self.onPlayAgain = onPlayAgain
        self.makeDailyReminderPrimer = makeDailyReminderPrimer
        self.fetchDailyProgress = fetchDailyProgress
        self.onDailyNext = onDailyNext
        self.fetchStreakAdvance = fetchStreakAdvance
        self.suppressTickerForSnapshot = suppressTickerForSnapshot
        // #388 / #315 snapshot seam: pre-seed the Completion overlay's VM so a
        // seeded terminal board renders WITH the overlay mounted (the in-body
        // `.task` that normally seeds it is skipped under
        // `suppressTickerForSnapshot`, and `.onChange` never fires because the
        // board mounts already-terminal — no transition). Defaults nil; the live
        // app always seeds via `.task` / `.onChange`, never this parameter.
        self._completionViewModel = State(initialValue: completionViewModelForSnapshot)
        self.mode = viewModel.mode
        self.tapModeDefaults = tapModeDefaults
        self._interactionMode = State(initialValue: Self.interactionMode(
            fromRawValue: Self.tapModeStore(defaults: tapModeDefaults).load()
        ))
    }

    public init(
        difficulty: Difficulty = .beginner,
        seed: UInt64 = 0,
        mode: GameMode = .practice,
        gameCenter: (any GameCenterClient)? = nil,
        errorReporter: (any ErrorReporter)? = nil,
        soundPlayer: any SoundPlaying = NoopSoundPlaying(),
        onPlayAgain: ((Difficulty) -> Void)? = nil,
        makeDailyReminderPrimer: (@MainActor () -> ReminderPrimerCoordinator)? = nil,
        fetchDailyProgress: (@MainActor () async -> MinesweeperDailyCompletionProgress)? = nil,
        onDailyNext: ((MinesweeperDailyEntry) -> Void)? = nil,
        fetchStreakAdvance: (@MainActor () async -> CompletionStreakAdvance?)? = nil,
        store: MinesweeperSavedGameStore? = nil,
        recordName: String? = nil,
        personalRecordStore: MinesweeperPersonalRecordStore? = nil,
        tapModeDefaults: UserDefaults = .standard
    ) {
        self._viewModel = State(initialValue: MinesweeperGameViewModel(
            difficulty: difficulty,
            seed: seed,
            mode: mode,
            gameCenter: gameCenter,
            errorReporter: errorReporter,
            soundPlayer: soundPlayer,
            store: store,
            recordName: recordName,
            personalRecordStore: personalRecordStore
        ))
        self.gameCenter = gameCenter
        self.soundPlayer = soundPlayer
        self.onPlayAgain = onPlayAgain
        self.makeDailyReminderPrimer = makeDailyReminderPrimer
        self.fetchDailyProgress = fetchDailyProgress
        self.onDailyNext = onDailyNext
        self.fetchStreakAdvance = fetchStreakAdvance
        self.suppressTickerForSnapshot = false
        self.mode = mode
        self.tapModeDefaults = tapModeDefaults
        self._interactionMode = State(initialValue: Self.interactionMode(
            fromRawValue: Self.tapModeStore(defaults: tapModeDefaults).load()
        ))
    }

    // MARK: - Overlay presentation key (#763 / #1020)

    /// Which full-screen-intent overlay this board is showing, or `nil` for
    /// none. Passed as the single `presentation` argument to
    /// `.boardModalOverlay(presentation:content:)`, which drives BOTH the
    /// rendering and — when the board is pushed inside a tab — the hoisted copy
    /// the shell shows outside its `TabView`. One value, so the two cannot
    /// drift (#763's hand-maintained invariant is now structural).
    ///
    /// The branch ORDER matters and mirrors the `content` closure's: completion
    /// wins once the session is terminal. Because the key changes on a
    /// branch-to-branch switch (not just on appear/disappear), the hoisted copy
    /// re-registers instead of stranding the previous branch's snapshot.
    var modalOverlayPresentation: BoardModalPresentation? {
        if viewModel.isTerminal, completionViewModel != nil { return .completion }
        if viewModel.isPaused { return .pause }
        if showIdleLeaveOverlay { return .leaveConfirmation }
        return nil
    }

    public var body: some View {
        // #298 #6: compact (iPhone) keeps the vertical stack; regular (iPad /
        // Mac) splits into a 2-column board + control rail, mirroring Sudoku's
        // BoardView.macLayout.
        Group {
            if sizeClass == .regular {
                macLayout
            } else {
                compactLayout
            }
        }
        // #1022: the blanket screen margin is GONE from here — design.md §3.4
        // puts the board edge-to-edge, and a padding here would inset it by
        // definition. Each layout owns its own margins instead, mirroring
        // Sudoku's BoardView.
        // #388: stretch the board's host frame to fill the whole screen BEFORE
        // attaching the Completion overlay. An `.overlay` is laid out within the
        // frame of the view it modifies — the root cause of the prior 16pt inset
        // was that the overlay was attached directly to the `.padding(16)` result,
        // which on iPhone is only as tall as the VStack's *intrinsic* height. So
        // the surface's own `.frame(maxHeight: .infinity)` had nothing to expand
        // into and the live exploded board showed through the border. Pinning to
        // `.infinity` here makes the modified view fill the screen, so the overlay
        // is proposed the full screen and the surface can reach every edge.
        //
        // Alignment stays `.center` — that is already how the playing board is
        // positioned by the host (see the recorded covered/mid-reveal baselines,
        // which sit vertically centered), so this frame is layout-neutral for the
        // playing state: the board keeps its 16pt padding and centered position.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGSize.self) { proxy in
            proxy.size
        } action: { size in
            boardScreenSize = size
        }
        // #292: the post-game Completion surface replaces the old inline
        // `terminalOverlay` (plain Text on material). It covers the whole board
        // on win/lose with the result hero + leaderboard slice + CTAs. Mounted
        // as a full-cover overlay (not a pushed route) because the board owns its
        // terminal state inline and has no completion AppRoute (route-pushed
        // Completion deferred — #386).
        // #518: `.ignoresSafeArea()` removed from the overlay call-site. The
        // background-only safe-area extension is now handled inside
        // `completionSurface()` via a `ZStack` split (background ignores safe
        // area; content remains within it). This keeps the hero icon below the
        // Dynamic Island / status bar safe area while the background colour still
        // fills behind the status bar and home indicator.
        // #763/#1019/#1020: one key drives both this rendering and the hoisted
        // copy the shell shows when the board is pushed inside a tab — see
        // `BoardModalOverlayHoist.swift` for the in-place vs. hoisted split.
        .boardModalOverlay(presentation: modalOverlayPresentation) {
            if viewModel.isTerminal, let completionViewModel {
                completionSurface(completionViewModel)
            }
            // Pause menu — full-screen so the mask hides the whole board and the
            // "Leave Game?" card is centred on the screen (not framed to the board
            // square). Merged close+pause: the only exit/pause affordance.
            // #681: also mounted for the pre-first-tap `.idle` board via
            // `showIdleLeaveOverlay` — same overlay, but Resume just hides the
            // local flag instead of calling `viewModel.resume()` (which would be
            // an illegal idle→paused→playing detour; `resume()` no-ops unless
            // `.paused` anyway, so this branch is required, not just tidier).
            if viewModel.isPaused || showIdleLeaveOverlay {
                PauseOverlayView(
                    onLeave: { dismiss() },
                    onResume: {
                        if viewModel.isPaused {
                            Task { await viewModel.resume() }
                        } else {
                            showIdleLeaveOverlay = false
                        }
                    }
                )
            }
        }
        // Build the Completion VM once when the board crosses into a terminal
        // state (and not on every TimelineView tick). Cleared by Retry below.
        .onChange(of: viewModel.isTerminal) { _, isTerminal in
            if isTerminal, completionViewModel == nil {
                completionViewModel = makeCompletionViewModel()
                // #814: build the Daily-win reminder primer alongside the VM
                // (mirrors Sudoku BoardView's onChange seed, #610).
                completionReminderPrimer = makeReminderPrimer()
                // #1023: resolve the Daily "more today?" CTA row on a WIN
                // only — a loss never offers "Next" (design.md §3.5's loss
                // row is Try Again / Close, not a daily-progress row).
                if mode == .daily, viewModel.status == .won, let fetchDailyProgress {
                    Task { @MainActor in
                        dailyCompletionProgress = await fetchDailyProgress()
                    }
                }
                // #1023 Phase B: same Daily-WIN-only gate as the daily
                // progress fetch above — a loss never qualifies for the
                // streak ritual (design.md §3.5's `loss` row plays no
                // ritual regardless of mode).
                if mode == .daily, viewModel.status == .won, let fetchStreakAdvance {
                    Task { @MainActor in
                        streakAdvance = await fetchStreakAdvance()
                    }
                }
            } else if !isTerminal {
                completionViewModel = nil
                completionReminderPrimer = nil
                dailyCompletionProgress = .allDone
                streakAdvance = nil
            }
        }
        // #815: zoom resets per board session — a new VM identity means a new
        // board (fresh game, Play Again, or a loader-driven Retry), so drop
        // any pinch-to-zoom the player left on the previous board rather than
        // carrying it forward. Mirrors the VM-identity-keyed `.task(id:)`s
        // below (ticker / BGM), which restart on the exact same signal.
        .onChange(of: ObjectIdentifier(viewModel)) { _, _ in
            zoomScale = 1.0
        }
        // #455 step 4: view-lifecycle save points.
        // #539: also pause so the elapsed clock doesn't accrue background time
        // (mirrors Sudoku). #548: pause ONLY on a real `.background` transition —
        // a transient `.inactive` (Control Center / Notification Center peek)
        // just persists, so a momentary glance doesn't force a tap-to-resume.
        // `pause()` calls `persistCurrentState()` internally; when not `.playing`
        // we fall back to a plain persist so the save point is never skipped.
        // VM self-guards, so these are no-ops where the persistence seam isn't wired.
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                Task {
                    if viewModel.status == .playing {
                        await viewModel.pause()
                    } else {
                        await viewModel.persistCurrentState()
                    }
                }
            case .inactive:
                Task { await viewModel.persistCurrentState() }
            default:
                break
            }
        }
        .onDisappear {
            Task { await viewModel.persistCurrentState() }
        }
        // #330 P2: start the looping background music when the board appears, and
        // stop it when the board goes away (the `.task` is cancelled on disappear).
        // The Live player auto-yields if another app is already playing audio, so
        // this never stomps the user's podcast / music. Skipped for seeded snapshot
        // boards so capture stays side-effect-free. The Noop player (preview / MVP)
        // makes both calls no-ops. NOTE: assets ship in P3 — `playMusic` is silent
        // until then (the Live player tolerates the missing track and logs).
        .task(id: ObjectIdentifier(viewModel)) {
            guard !suppressTickerForSnapshot else { return }
            // #446 part-2: the BGM track is the SHARED asset vended by GameAudioKit
            // under the canonical key "gameplay" (same bytes Sudoku uses); the Live
            // player falls back to `Bundle.module` to find it.
            soundPlayer.playMusic(key: "gameplay")
            // Keep the task alive so its cancellation (board disappear / VM swap)
            // is what stops the music — mirrors the ticker's lifetime-binding.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
            }
            soundPlayer.stopMusic()
        }
        // #298 #9: single elapsed-mirror ticker, replacing the prior
        // TimelineView-nested-`.task` 1 Hz hack (which re-fired a fresh `.task`
        // on every timeline tick — swiftui-interaction-footguns: .task re-fire).
        // Mirrors Sudoku BoardView: one `.task(id:)` owning a `while
        // !Task.isCancelled { sleep }` loop, cancelled automatically on
        // disappear. Keyed on the VM's identity so Retry (which swaps the VM in
        // place at the same seed) restarts the loop with a fresh clock.
        .task(id: ObjectIdentifier(viewModel)) {
            // #297: skip the ticker for a seeded snapshot board (see property).
            guard !suppressTickerForSnapshot else { return }
            // Pull once immediately so the first frame isn't stale. The very
            // first snapshot could already be terminal (e.g. a board restored
            // into a finished state); `.onChange` only fires on a transition,
            // so seed the completion VM here too.
            await viewModel.refresh()
            if viewModel.isTerminal, completionViewModel == nil {
                completionViewModel = makeCompletionViewModel()
                // #814: same primer seed as `.onChange` above — a board
                // restored into a terminal state never fires the transition.
                completionReminderPrimer = makeReminderPrimer()
            }
            // Then poll once per second while the game is live. The elapsed
            // label re-renders because `refresh()` republishes the @Observable
            // snapshot (the in-board `clockLabel` reads it). Stop polling once
            // terminal (the clock is frozen) but keep the task alive so
            // cancellation stays tied to the view.
            while !Task.isCancelled {
                if viewModel.status == .playing {
                    await viewModel.refresh()
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    // MARK: - Compact (iPhone) layout

    private var compactLayout: some View {
        // Spacing literal preserved verbatim (12) from the pre-#298 VStack so the
        // recorded iPhone covered-board snapshots don't churn. The theme spacing
        // scale (#298 #11) is applied to the NEW Mac layout below; migrating the
        // compact literal would re-record baselines and is deferred to #11.
        // #762 PR3 re-tier: structural (top-level screen scaffold — mirrors
        // `macLayout`'s analogous outer `VStack` below, both separating the
        // board's major regions from the banner slot). Structural spacing MUST
        // route through a token or named constant, never a bare literal, so
        // this off-scale value (12 — no matching `SpacingTokens` tier) moves
        // into `compactStackGap` unchanged; zero pixel/snapshot diff.
        VStack(spacing: Self.compactStackGap) {
            // Chrome keeps its screen margin; the board below does not.
            statusBar
                .padding(.horizontal, theme.spacing.medium)
            // #1022: full-bleed — no horizontal padding between the grid and
            // the screen edge (design.md §3.4). `.layoutPriority(1)` gives the
            // board first claim on the leftover height, so when the cluster
            // unmounts on pause/completion the freed space goes to the board's
            // own band instead of resizing the grid.
            //
            // Deliberately no `Spacer` between the board and the chrome below,
            // and never has been on this stack: `boardGrid` already expands
            // into the slack, so one would resolve to zero height while still
            // costing a `compactStackGap` — dead weight that only shrinks the
            // board. (An earlier revision of #1022 added one here and then
            // removed it; this note is why it should not come back, not a
            // record of something main ever had.)
            // #1101 round 2: compact (iPhone) always centers its fitted
            // board — only regular `.fillsColumn` (iPad) top-aligns.
            boardGrid()
                .layoutPriority(1)
            bannerSlot(horizontalPadding: theme.spacing.medium)
            controlCluster
                .padding(.horizontal, theme.spacing.medium)
        }
        // #1022: vertical screen margin only — the horizontal half of the old
        // blanket padding is what used to inset the board; it is per-child now.
        .padding(.vertical, theme.spacing.medium)
    }

    // #1022 scene exclusivity (design.md §4.3): when Completion's G6 panel
    // rises, board-scene G4 must LEAVE — "不是被蓋住,是真的 unmount" — and it
    // must equally be gone while paused. Both come off the ONE value that
    // already drives every board modal, `modalOverlayPresentation` above, nil
    // exactly when no completion / pause / leave-confirmation surface is up.
    // Deliberately NO new observer and NO preference key — see Sudoku's
    // BoardView+Layout.swift for the #1019 / #1020 history behind that.
    @ViewBuilder
    private var controlCluster: some View {
        if modalOverlayPresentation == nil {
            MinesweeperControlClusterView(
                interactionMode: interactionMode,
                onToggleMode: toggleInteractionMode
            )
        }
    }

    /// Flip reveal ↔ flag and persist the new mode. #720 G3: the next board
    /// open reopens in it. #796: through this instance's injected store, not
    /// the shared `.standard` domain.
    private func toggleInteractionMode() {
        interactionMode = interactionMode == .reveal ? .flag : .reveal
        Self.tapModeStore(defaults: tapModeDefaults).save(Self.rawValue(for: interactionMode))
    }

    // spacing-exempt: 12pt predates the 5-tier `SpacingTokens` scale — see the
    // re-tier comment on `compactLayout` above for why this stays a fixed
    // named constant instead of `theme.spacing.*` (#762 PR3).
    private static let compactStackGap: CGFloat = 12

    // MARK: - Mac (regular) 2-column layout (#298 #6)
    //
    // Mirrors Sudoku's BoardView.macLayout (locked 2026-05-30): outer maxWidth
    // capped + centered, board on the left capped to a square, a ~260 pt control
    // rail on the right. MS's rail carries the status bar + the Reveal/Flag mode
    // toggle (MS has no digit pad), keeping the iPhone grid out of the wide Mac
    // detail pane (#298 critique: the board currently renders the iPhone stack
    // in the Mac detail).
    //
    // #1101: this VStack/HStack shape is shared by BOTH iPad and Mac (both are
    // `.regular`); `regularBoardContainer` decides whether the outer column
    // and the board viewport are capped (Mac detail pane) or fill the column
    // (iPad — see `macOuterFrameMaxWidth` / `macBoardFrameMaxSide` below).
    private var macLayout: some View {
        // #762 PR3 re-tier: all three `theme.spacing.*` uses below are
        // structural — the outer `VStack` gap is the chrome seam to the
        // banner slot (mirrors `compactLayout`'s equivalent seam above), the
        // `HStack` gap is the board-vs-control-rail column split (a
        // structural layout division, not text/icon-adjacent content), and
        // the trailing `.padding` is the Mac screen edge inset
        // (design-system.md §Spacing scale pairing table). Correctly
        // `theme.spacing.*` tokens already; no change.
        VStack(spacing: theme.spacing.medium) {
            HStack(alignment: .top, spacing: theme.spacing.large) {
                macBoardColumn
                controlRail
            }
            bannerSlot(horizontalPadding: 0)
        }
        .frame(maxWidth: macOuterFrameMaxWidth)
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.horizontal, theme.spacing.medium)
        // #1022: the screen margin `body` used to apply to BOTH layouts.
        // Full-bleed is an iPhone-board rule (§3.4's cell table is three iPhone
        // widths); the Mac board sits in a capped detail column and iPad fills
        // it (#1101), so both keep the margin it had and are unchanged by #1022.
        .padding(theme.spacing.medium)
    }

    private static let macOuterMaxWidth: CGFloat = 900
    private static let macBoardMaxSide: CGFloat = 600

    /// #1121: the height each layout spends outside the board viewport, for
    /// the shared narrow Mac fallback (`RegularBoardContainer.layoutSizeClass`).
    /// Measured platform facts, not derived: SwiftPM render of a Beginner
    /// board on macOS 27.0, 2026-12-22, board viewport height subtracted from
    /// the host height at 700 and 500 pt tall (both gave the same number).
    /// - compact 152: status bar, mode toggle and screen margins.
    /// - regular 32: the side-by-side layout's top and bottom screen margins
    ///   (the status bar sits in the rail).
    /// The rail is a fixed `BoardControlRail.width`, so it never narrows.
    /// Pinned by `MinesweeperBoardNarrowFallbackTests`; re-measure if it fails.
    nonisolated static let screenChrome = BoardScreenChrome(
        compactHeight: 152,
        regularHeight: 32,
        regularRailMinimumWidth: BoardControlRail.width
    )

    // #1101: capped (Mac) keeps the locked 900pt outer column; fillsColumn
    // (iPad) removes the cap so the column takes the full width the parent
    // offers. `.infinity`, not `nil` — `.frame(maxWidth: nil)` logs a SwiftUI
    // runtime warning.
    private var macOuterFrameMaxWidth: CGFloat {
        regularBoardContainer == .cappedDetailPane ? Self.macOuterMaxWidth : .infinity
    }

    private var macBoardColumn: some View {
        boardGrid(fittedAlignment: Self.fittedAlignment(for: regularBoardContainer))
            .frame(maxWidth: macBoardFrameMaxSide, maxHeight: macBoardFrameMaxSide)
            .frame(maxWidth: .infinity, alignment: .center)
    }

    // #1101: capped (Mac) keeps the locked 600pt square; fillsColumn (iPad)
    // removes both axis caps so the board viewport is the full column (width
    // AND height), leaving cell size to the #764 `cellSizing` ladder.
    private var macBoardFrameMaxSide: CGFloat {
        regularBoardContainer == .cappedDetailPane ? Self.macBoardMaxSide : .infinity
    }

    // The Mac control rail: status read-out + the Reveal/Flag toggle, stacked
    // vertically in a fixed-width column. #724: the toggle is the same single
    // icon button as iPhone — only the placement changes.
    private var controlRail: some View {
        // #762 PR3 re-tier: content tier — this is the rail's own main
        // content stack (statusBar + modeToggle), mirroring GameShellUI's
        // `PracticeHubShellView` content-stack precedent (PR1), not a
        // screen-margin or card-outer gap. The fixed rail WIDTH is untouched
        // (this spacing only affects the vertical gap, which the trailing
        // `Spacer` absorbs), so scaling it carries no overflow risk.
        VStack(spacing: railContentGap) {
            statusBar
            controlCluster
            Spacer(minLength: 0)
        }
        .frame(width: BoardControlRail.width)
    }

    // MARK: - Banner slot
    //
    // Banner sits between the grid and the bottom edge. Mirrors Sudoku's
    // BoardView slot pattern. Suppressed during terminal states (win / lose) —
    // showing an ad on top of the Completion surface contradicts the moment's
    // tone, same way Sudoku suppresses banners during pause.
    //
    // #1058: the environment's session model decides whether the slot shows.
    // The slot is always built, so its identity and loaded banner survive a
    // pause, and a hidden slot adds no spacing.
    private func bannerSlot(horizontalPadding: CGFloat) -> some View {
        // #434: also suppress the banner while paused — mirrors Sudoku, which
        // suppresses its banner while paused so the paused board reads as a
        // deliberate quiet state.
        BannerSlotView(
            isSuppressed: viewModel.isTerminal || viewModel.isPaused,
            // #688 item 2: was `theme.surface.placeholder.resolved` — the
            // "card" placeholder tone reads as a mismatched seam against
            // the page background (audit-ms-01, dark mode). Match the
            // page background instead so an empty/loading slot is
            // invisible; mirrors the same fix in `GameAppKit.TodayTabHost`.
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

    // MARK: - Status bar

    // #540: mirror Sudoku's header fix — keep the status bar robust at large /
    // accessibility text sizes WITHOUT reading `@Environment(\.dynamicTypeSize)`
    // (unreliable inside the modal). `ViewThatFits(in: .horizontal)` picks the
    // single-row HStack when it fits the actual offered width and falls back to
    // a two-row VStack when the enlarged labels would overflow. At default
    // sizes the single row always fits → snapshot baselines unchanged.
    private var statusBar: some View {
        // #540: cap the status bar's Dynamic Type at `.xLarge` so the mine
        // count / status / elapsed fields can't scale tall enough to clip off
        // the leading edge at accessibility sizes (mirrors Sudoku's board
        // header + digit-pad cap). Clamps only ABOVE `.xLarge`, so default
        // `.large` — and the committed MS snapshots — are byte-identical.
        ViewThatFits(in: .horizontal) {
            singleRowStatusBar
            twoRowStatusBar
        }
        .font(.subheadline)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    // Single row — identical structure to the pre-#540 status bar, so the
    // recorded MS snapshots stay byte-identical when this branch is chosen.
    private var singleRowStatusBar: some View {
        // #298 #9: plain HStack — the elapsed/flag/status fields are read
        // straight off the @Observable view model, which republishes when the
        // ticker loop (`.task(id:)` on the body) refreshes the snapshot each
        // second. No TimelineView, no nested `.task`.
        HStack {
            mineCountLabel
            Spacer()
            statusLabel
            Spacer()
            clockLabel
            pauseToggle
        }
    }

    // Two-row fallback: row 1 = mine count + status; row 2 = clock + pause.
    private var twoRowStatusBar: some View {
        // #762 PR3 re-tier: content tier (gap between the two label rows) —
        // 4 matches `SpacingTokens.extraSmall`. Safe to scale: the parent
        // `statusBar` already clamps `dynamicTypeSize` to `.xLarge` (see
        // above), which caps `ScaledSpacing`'s own multiplier at 1.05×.
        VStack(alignment: .leading, spacing: twoRowStatusGap) {
            HStack { mineCountLabel; Spacer(); statusLabel }
            HStack { clockLabel; Spacer(); pauseToggle }
        }
    }

    private var mineCountLabel: some View {
        Label("\(viewModel.remainingMineCount)", systemImage: "flag.fill")
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    private var statusLabel: some View {
        Text(statusText)
            .font(.headline)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    // The in-board elapsed clock, shown in the status bar. Since the board now
    // fills the screen height (#F3), the modal's floating timer capsule would
    // overlap the top mine rows on Intermediate/Expert — so Minesweeper no
    // longer feeds that capsule (see the ticker below) and surfaces the clock
    // here instead. mm:ss to match the rest of the app / Sudoku.
    private var clockLabel: some View {
        Label(
            String(format: "%d:%02d", viewModel.elapsedSeconds / 60, viewModel.elapsedSeconds % 60),
            systemImage: "clock"
        )
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }

    // MARK: - Leave / pause toggle (#434, state-aware mapping #849)

    // #849: extracted to the shared `BoardLeaveOrPauseButton` (GameShellUI) so
    // Sudoku's mirror uses the SAME state→label/icon mapping instead of a
    // hand-copied one — this view only decides WHICH `BoardLeaveOrPauseState`
    // applies and what the tap does. Hidden only in terminal states (won/lost
    // — the Completion overlay owns the exit there). #681: `.idle`
    // (pre-first-tap) maps to `.leaveReady` — that state has no timer to
    // freeze, so tapping opens the same overlay as a leave-confirm rather than
    // calling `pause()` (which no-ops on `.idle` by design). The board-cover
    // overlay handles resume-by-tapping-the-board; this is the explicit header
    // control. `internal` (not `private`) so `MinesweeperLeaveOrPauseStateTests`
    // can pin the mapping directly, matching this file's existing
    // internal-for-testability convention (see `tapModeKey` below).
    var leaveOrPauseState: BoardLeaveOrPauseState {
        if viewModel.status == .idle {
            return .leaveReady
        }
        return viewModel.isPaused ? .resume : .pause
    }

    @ViewBuilder
    private var pauseToggle: some View {
        if viewModel.status == .playing || viewModel.isPaused || viewModel.status == .idle {
            BoardLeaveOrPauseButton(
                state: leaveOrPauseState,
                sizeClass: sizeClass,
                accessibilityIdentifier: "minesweeper.board.pauseToggle"
            ) {
                switch leaveOrPauseState {
                case .leaveReady:
                    showIdleLeaveOverlay = true
                case .pause:
                    Task { await viewModel.pause() }
                case .resume:
                    Task { await viewModel.resume() }
                }
            }
        }
    }

    private var statusText: String {
        // #741: this switch fed bare English literals straight into `Text`
        // (a runtime `String`, not a `LocalizedStringKey` literal, so it
        // bypassed the catalog entirely). "You won" / "Boom" reuse the keys
        // #421 already added for the Completion screen's hero title.
        switch viewModel.status {
        case .idle:    return String(localized: "Ready", bundle: .main)
        case .playing: return String(localized: "Playing", bundle: .main)
        case .paused:  return String(localized: "Paused", bundle: .main)
        case .won:     return String(localized: "You won", bundle: .main)
        case .lost:    return String(localized: "Boom", bundle: .main)
        }
    }

    // MARK: - Tap-mode persistence (#720 G3)

    // Reuses the same `LastSelectionStore` seam GameAppKit already provides
    // for the Practice-difficulty gaps (G1 Sudoku / G2 Minesweeper) rather
    // than inventing a bespoke UserDefaults wrapper — MinesweeperUI already
    // has the GameAppKit dependency (`GameRootViewModel`), so this needs no
    // new module edge. `tapModeKey` + `interactionMode(fromRawValue:)` /
    // `rawValue(for:)` are `internal` (not `private`) so
    // `MinesweeperBoardViewTapModeTests` can exercise the exact round trip
    // production uses without a live SwiftUI render tree.
    static let tapModeKey = "com.wei18.minesweeper.board.tapMode"

    // #796: parameterized over the injected `defaults` (was a fixed
    // `.standard` computed property) so both `init`s and `modeToggle` below
    // read/write through the SAME store this instance was constructed with,
    // instead of always touching the shared `UserDefaults.standard` domain.
    static func tapModeStore(defaults: UserDefaults) -> LastSelectionStore {
        LastSelectionStore(key: tapModeKey, fallback: "reveal", defaults: defaults)
    }

    static func interactionMode(fromRawValue rawValue: String) -> InteractionMode {
        rawValue == "flag" ? .flag : .reveal
    }

    static func rawValue(for mode: InteractionMode) -> String {
        mode == .flag ? "flag" : "reveal"
    }

    // MARK: - Grid

    // Cell-side floor (pt), per difficulty. Below this the board scrolls
    // rather than shrinking cells into an un-tappable size (#278 Tier-0 #2).
    // #764: Intermediate (16×16) and Expert (16×30) had inherited Beginner's
    // 32pt floor, below the 44pt HIG touch target — undocumented and, unlike
    // Beginner, not a deliberate reviewed trade-off. Beginner's floor stays
    // 32 because its 36pt-fitted exception (design-system.md §Touch/mouse
    // targets) already clears 32 on every supported width, so it never
    // touches this floor in practice — raising it would risk pushing that
    // documented case into a scroll branch it doesn't use today. Intermediate/
    // Expert already land in the pinned-floor scroll branch on any 375pt-wide
    // phone, so raising their floor to 44 only lengthens the scroll — it does
    // not change which branch fires. Flag taps are mode-driven so no
    // precision long-press is required on small cells.
    nonisolated static func minCellSide(for difficulty: Difficulty) -> CGFloat {
        switch difficulty {
        case .beginner: return 32
        case .intermediate, .expert: return 44
        }
    }
    private static let cellSpacing: CGFloat = 2

    // MARK: - Grid sizing ladder (pure, testable)

    // Extracted from `boardGrid` below so the three-branch decision can be
    // unit-tested without hosting a SwiftUI view (see
    // MinesweeperBoardCellSizingTests). Branches mirror the prior inline
    // comment 1:1:
    //   fitted: both axes fit at/above the floor — center the floored grid,
    //     mirrors Sudoku BoardView's centered frame, avoids top-leading
    //     ScrollView drift.
    //   heightFitScrollHorizontal: board is wider than the offered width but
    //     cells still clear the floor at the offered height; fill height and
    //     scroll horizontally rather than shrinking.
    //   pinnedFloorScrollBoth: cells would drop below the floor even at the
    //     offered height; fix cell side at the floor and scroll both axes
    //     (#278 Tier-0 #2).
    enum CellSizingBranch: Equatable {
        case fitted
        case heightFitScrollHorizontal
        case pinnedFloorScrollBoth
    }

    struct CellSizingResult: Equatable {
        let branch: CellSizingBranch
        let cellSide: CGFloat
    }

    nonisolated static func cellSizing(
        availW: CGFloat,
        availH: CGFloat,
        rows: Int,
        cols: Int,
        floor minCellSide: CGFloat
    ) -> CellSizingResult {
        let fitted = floor(min(availW / CGFloat(cols), availH / CGFloat(rows)))
        let heightFit = floor(availH / CGFloat(rows))
        if fitted >= minCellSide {
            return CellSizingResult(branch: .fitted, cellSide: fitted)
        } else if heightFit >= minCellSide {
            return CellSizingResult(branch: .heightFitScrollHorizontal, cellSide: heightFit)
        } else {
            return CellSizingResult(branch: .pinnedFloorScrollBoth, cellSide: minCellSide)
        }
    }

    // #1101 round 2: Beginner (9×9) is always width-bound and lands in
    // `.fitted`. Under `.fillsColumn` (iPad), `.fitted`'s frame is the WHOLE
    // column height, and a `.center` alignment there splits the leftover
    // space into a band above AND below the board — the ASC Beginner store
    // frame showed this as dead space sandwiched around a small board. "Fill
    // the column" should mean the board starts flush with the column's top
    // (level with the status bar/HUD above it), pushing all the leftover
    // space below instead of splitting it. `.cappedDetailPane` (Mac) keeps
    // `.center` — the 600pt square cap in `macBoardColumn` already prevents
    // `.fitted` from receiving a tall column in the first place, so this
    // never fires there in practice, but the mapping is total and explicit.
    nonisolated static func fittedAlignment(for container: RegularBoardContainer) -> Alignment {
        switch container {
        case .fillsColumn: return .top
        case .cappedDetailPane: return .center
        }
    }

    // MARK: - Pinch-to-zoom (#815, pure, testable)

    // Zoom composes ON TOP of `cellSizing` above: the ladder still picks the
    // branch + its floor/fitted cellSide exactly as #764 pinned it, and zoom
    // only rescales the RESULT. `zoomedCellSide` and `clampZoomScale` are
    // extracted as pure `nonisolated static` functions (same shape as
    // `cellSizing`) so the clamp/rounding behavior is unit-testable without a
    // hosted view — see `MinesweeperBoardZoomTests`.
    //
    // Range: 0.5×–2.0×, applied as a multiplier on the ladder's chosen
    // cellSide (NOT on the raw floor). 0.5× approximates a whole-board
    // overview for the boards that actually reach a scroll branch —
    // Intermediate/Expert's pinned 44pt floor runs roughly 1.3–2× their
    // natural "fits-in-viewport" size on a typical phone width (#764's own
    // 375pt fixtures: Intermediate/Expert's fitted cellSide before the floor
    // clamp lands well under 44). An exact fit-to-screen bound would need a
    // second geometry pass re-deriving the true fitted cellSide on every
    // gesture frame — more coupling than this pure helper should carry for a
    // user-triggered escape hatch. 2.0× is a conservative upper bound (HIG
    // targets are already met at 1×; zooming in past 2× has diminishing
    // value on a board this size and risks scrolling many screens to reveal
    // one enlarged corner). The 44pt HIG floor stays the DEFAULT (1.0×) —
    // zooming below it is an explicit, session-only user choice, matching
    // design-system.md's "MS BoardView cell" touch-target row (the ladder's
    // 44pt is a default-presentation floor, not a hard interaction minimum).
    nonisolated static let minZoomScale: CGFloat = 0.5
    nonisolated static let maxZoomScale: CGFloat = 2.0

    nonisolated static func clampZoomScale(_ scale: CGFloat) -> CGFloat {
        min(max(scale, minZoomScale), maxZoomScale)
    }

    /// The actual rendered cell side after applying a (clamped) zoom scale to
    /// the ladder's chosen `baseCellSide`. Floored, mirroring `cellSizing`'s
    /// own flooring, for crisp glyph rendering (`MinesweeperCellButton`
    /// derives its glyph size straight from `side`).
    nonisolated static func zoomedCellSide(baseCellSide: CGFloat, zoomScale: CGFloat) -> CGFloat {
        floor(baseCellSide * clampZoomScale(zoomScale))
    }

    // Mechanism decision (#815): `MagnifyGesture` driving a REAL cellSide
    // change (fed back through the same `gridStack` every other branch
    // already uses) — NOT `.scaleEffect`, and NOT a `UIScrollView`
    // representable.
    //   - vs `.scaleEffect`: a visual transform would leave
    //     `MinesweeperCellButton`'s actual `.frame(width:height:)` and
    //     glyph size (`side * 0.55`) at the pre-zoom size, so digits/mines
    //     would blur under magnification instead of re-rendering crisp, and
    //     the ScrollView's content size would need a second manual
    //     `.frame(width:height:)` override to stay scrollable to the
    //     enlarged extent. Recomputing the real cellSide gets both content
    //     size AND crisp rendering for free from the SAME layout pass the
    //     three-branch ladder already does.
    //   - vs a `UIScrollView`/`NSScrollView` representable: would fork the
    //     rendering path per-platform (no `UIScrollView` on macOS), breaking
    //     the shared SwiftUI code path this view otherwise keeps identical
    //     across iOS/iPadOS/macOS. `MagnifyGesture` is a cross-platform
    //     SwiftUI API (two-finger pinch on iOS/iPadOS, trackpad pinch on
    //     macOS) — one gesture, one code path.
    //   - Trade-off accepted: because the content size grows via real
    //     relayout rather than a UIScrollView's `zoomScale` +
    //     `contentOffset` pair, the pinch does NOT anchor to the gesture's
    //     centroid — SwiftUI's `ScrollView` keeps its current content
    //     offset as the content grows, so zoom visually grows from the
    //     content's current top-leading scroll position, not from under the
    //     player's fingers. Implementing true centroid-anchoring would mean
    //     hand-rolling scroll-offset adjustment every gesture frame — exactly
    //     the complexity a `UIScrollView` representable gives for free, at
    //     the cost of the cross-platform fork above. Given MS boards are
    //     modest in extent (≤16×30 cells) and the same two-finger drag pans
    //     immediately after a pinch, this is judged an acceptable
    //     simplification; revisit with a `ScrollViewReader`/`scrollPosition`
    //     offset correction if it reads as disorienting in practice.
    //   - Gesture disambiguation: `MagnifyGesture` requires two simultaneous
    //     touch points, which structurally cannot fire from the same
    //     single-finger touch that drives a cell's `Button` tap/long-press —
    //     touch count alone disambiguates pinch from tap, so no
    //     `.exclusively` combinator is needed against the cell buttons.
    //     Attachment is `.simultaneousGesture` (not bare `.gesture`) — the
    //     idiomatic pinch-inside-ScrollView form (CR round 2): it lets the
    //     magnify recognizer run alongside the ScrollView's own pan/drag
    //     recognizers instead of competing with them, where a bare
    //     `.gesture` risks losing recognition to the scroll drag entirely.
    //   - Fitted-branch policy: NOT applied to `.fitted` (Beginner in
    //     practice). Zoom exists to let the player inspect a board that
    //     doesn't fully fit on screen; the fitted branch by definition
    //     already shows the whole board at/above the floor, so there is
    //     nothing off-screen to reveal and wrapping it in a scrollable/
    //     zoomable container would only churn its long-settled centered
    //     presentation (design-system.md's documented 36pt Beginner
    //     exception) for no functional gain.
    private var pinchToZoomGesture: some Gesture {
        MagnifyGesture()
            .updating($pinchMagnification) { value, state, _ in
                state = value.magnification
            }
            .onEnded { value in
                zoomScale = Self.clampZoomScale(zoomScale * value.magnification)
            }
    }

    // #815: visible gap between the board's own content and the ScrollView's
    // native scroll-indicator bar in both scroll branches, via
    // `.contentMargins(_:for: .scrollContent)` (iOS 17+/macOS 14+, within
    // this repo's iOS 18/macOS 15 floor). `.scrollContent` — not
    // `.scrollIndicators` — is the correct lever (CR round 2): it insets the
    // CONTENT away from the container edge the indicator hugs, so the gap
    // opens between board and bar; margining the indicator placement instead
    // would push the bar INTO the content, the opposite of the ask. Edge
    // choice: `.all`, not just the bottom/trailing edges the indicators
    // occupy — the inset shows whenever the player scrolls the board to ANY
    // extreme, and clearing only two edges would read as the grid sitting
    // flush at top/leading but floating at bottom/trailing, an asymmetry
    // with no upside for a 4pt inset. Structural — board-geometry chrome,
    // not text/icon-adjacent content — so it stays a fixed `theme.spacing.*`
    // token rather than a `@ScaledSpacing` one, mirroring `cellSpacing`'s
    // own fixed-constant treatment just above.
    private var scrollIndicatorClearance: CGFloat { theme.spacing.extraSmall }

    // #1101 round 2: `fittedAlignment` defaults to `.center` (the pre-#1101
    // behavior, unchanged for every existing call site) and only affects the
    // `.fitted` branch's outer frame below; the two scroll branches are
    // untouched.
    private func boardGrid(fittedAlignment: Alignment = .center) -> some View {
        // GeometryReader reports the offered rectangle; we derive a single
        // square cell side that fits the NON-SQUARE board by its longer axis
        // (Expert is 16×30), then floor it for crisp glyphs. See
        // `cellSizing(availW:availH:rows:cols:floor:)` above for the branch logic.
        GeometryReader { geo in
            let rows = viewModel.rows
            let cols = viewModel.columns
            let spacing = Self.cellSpacing
            // Subtract the inter-cell gaps before dividing so the cells (not
            // the gaps) fill the offered box exactly.
            let availW = geo.size.width - spacing * CGFloat(cols - 1)
            let availH = geo.size.height - spacing * CGFloat(rows - 1)
            let sizing = Self.cellSizing(
                availW: availW,
                availH: availH,
                rows: rows,
                cols: cols,
                floor: Self.minCellSide(for: viewModel.session.difficulty)
            )
            // #815: zoom applies ONLY in the two scroll branches below — see
            // the design note on `pinchToZoomGesture` above for why `.fitted`
            // (this branch) is excluded. `sizing.cellSide` here is exactly
            // #764's ladder result, untouched.
            let effectiveCellSide = Self.zoomedCellSide(
                baseCellSide: sizing.cellSide,
                zoomScale: zoomScale * pinchMagnification
            )
            switch sizing.branch {
            case .fitted:
                gridStack(rows: rows, cols: cols, cellSide: sizing.cellSide, spacing: spacing)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: fittedAlignment)
            case .heightFitScrollHorizontal:
                ScrollView(.horizontal) {
                    gridStack(rows: rows, cols: cols, cellSide: effectiveCellSide, spacing: spacing)
                }
                .contentMargins(.all, scrollIndicatorClearance, for: .scrollContent)
                .frame(width: geo.size.width, height: geo.size.height)
                .simultaneousGesture(pinchToZoomGesture)
            case .pinnedFloorScrollBoth:
                ScrollView([.horizontal, .vertical]) {
                    gridStack(rows: rows, cols: cols, cellSide: effectiveCellSide, spacing: spacing)
                }
                .contentMargins(.all, scrollIndicatorClearance, for: .scrollContent)
                .frame(width: geo.size.width, height: geo.size.height)
                .simultaneousGesture(pinchToZoomGesture)
            }
        }
        // Fill all available height offered by the parent VStack so the board
        // expands into the space between the status bar and the mode toggle,
        // rather than reserving a square-ish aspect-ratio slot.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // #434 pause cover moved to the top-level body `.overlay` so the mask
        // covers the whole screen and the "Leave Game?" card is screen-centred.
    }

    private func gridStack(rows: Int, cols: Int, cellSide: CGFloat, spacing: CGFloat) -> some View {
        // #1018: read-only — the board never writes the feedback state.
        let regionReveal = cellFeedbackMotionPlan.regionReveal
        let waveEntries = viewModel.cellFeedback.activeEvents
        return VStack(spacing: spacing) {
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: spacing) {
                    ForEach(0..<cols, id: \.self) { col in
                        MinesweeperCellButton(
                            cell: viewModel.cell(row: row, col: col),
                            row: row,
                            column: col,
                            side: cellSide,
                            mode: interactionMode,
                            // #298 #7: on a loss, surface every mine. The detonated
                            // cell is already `.revealed`; the rest are still hidden
                            // and the cell button paints them from `cell.isMine`.
                            revealMines: viewModel.status == .lost,
                            onReveal: {
                                Task { await viewModel.reveal(row: row, col: col) }
                            },
                            onToggleFlag: {
                                Task { await viewModel.toggleFlag(row: row, col: col) }
                            },
                            revealWave: MinesweeperRevealWave.resolve(
                                form: regionReveal, entries: waveEntries, row: row, col: col
                            )
                        )
                    }
                }
            }
        }
        // #1121: tests pin the narrow Mac fallback's chrome against this.
        .preference(key: BoardCellSidePreferenceKey.self, value: cellSide)
    }

    // MARK: - Completion overlay (#292)

    /// Construct the post-game VM from the current terminal snapshot. Called
    /// once per terminal transition (see `.onChange` / `.task` above) so its
    /// state survives recomputes.
    private func makeCompletionViewModel() -> MinesweeperCompletionViewModel {
        MinesweeperCompletionViewModel(
            didWin: viewModel.status == .won,
            elapsedSeconds: viewModel.elapsedSeconds,
            leaderboardId: MinesweeperLeaderboardID.daily(
                for: viewModel.session.difficulty
            )
        )
    }

    // MARK: - Reminder primer gate (#814)

    /// Whether the completion surface should offer the daily-ready reminder
    /// primer. DAILY WIN only: a Practice game has no "tomorrow's boards"
    /// moment, and a loss is the wrong tone for a retention ask (Sudoku's
    /// equivalent gate is Daily-only by construction — a Sudoku completion is
    /// always a solve). `internal` + `nonisolated` so
    /// `MinesweeperReminderPrimerGatingTests` can table-test the rule without
    /// a live SwiftUI render tree — mirrors the `tapModeStore` test-seam
    /// precedent (#796).
    nonisolated static func shouldOfferReminderPrimer(mode: GameMode, didWin: Bool) -> Bool {
        mode == .daily && didWin
    }

    /// Build the optional Daily-win reminder primer (#814, mirrors Sudoku's
    /// `BoardView+Completion.makeReminderPrimer`). Returns non-nil only when
    /// `makeDailyReminderPrimer` was wired AND the gate above passes.
    private func makeReminderPrimer() -> ReminderPrimerCoordinator? {
        guard Self.shouldOfferReminderPrimer(mode: mode, didWin: viewModel.status == .won) else {
            return nil
        }
        return makeDailyReminderPrimer?()
    }

    // The themed post-game surface. Retry rebuilds the session in place at the
    // SAME difficulty + seed, and clears the Completion VM so the next terminal
    // state rebuilds a fresh slice. Note: mine placement is deferred to the
    // first reveal, so the layout is determined by seed + opening tap — an
    // identical first tap reproduces the same board, a different one does not.
    //
    // #518: Background/content split for safe-area correctness (swiftui-interaction-
    // footguns: `.ignoresSafeArea` must wrap only the background layer, not the
    // content, to avoid the hero icon bleeding under the Dynamic Island). The ZStack
    // lets the background colour fill behind the status bar and home indicator while
    // the CompletionView content stays within the top/bottom safe area, centering
    // the card in the visible screen region.
    // #518: the GameModalContent top-chrome row (timer chip + ✕) is hidden while
    // this overlay is visible. That signal is driven by overlay presence via
    // `.onChange(of: completionViewModel != nil)` above — NOT isTerminal — so the
    // Close action (which clears the VM but leaves the game terminal) restores the
    // chrome and the user can leave the revealed board (CR #518-R2).
    @ViewBuilder
    private func completionSurface(_ completionViewModel: MinesweeperCompletionViewModel) -> some View {
        // #615: now uses the shared `CompletionOverlayScaffold` (GameShellUI) so MS
        // matches Sudoku — full-height glass panel, board visible behind. Close
        // clears the overlay VM then dismisses the presenting fullScreenCover so
        // the player returns to the hub (mirrors Sudoku's close-to-hub).
        // #1023: the live overlay is ALWAYS `.liveSolve` (this is the one path
        // that fires right after the win/loss that just happened); outcome kind
        // follows `didWin`.
        let difficulty = viewModel.session.difficulty
        let closeAction: () -> Void = {
            self.completionViewModel = nil
            // #823: register before dismissing — synchronous, adds no
            // latency to Close — so the teardown-triggered hub refresh
            // waits (bounded) for this save to land.
            persistJoin?.register(viewModel.pendingTerminalPersistTask)
            dismiss()
        }
        CompletionOverlayScaffold(
            variant: .liveSolve,
            outcomeKind: completionViewModel.didWin ? .success : .failure,
            context: completionContext(closeAction: closeAction, difficulty: difficulty, didWin: completionViewModel.didWin),
            onClose: closeAction,
            streakAdvance: streakAdvance,
            card: {
                MinesweeperCompletionView(
                    viewModel: completionViewModel,
                    // #814: Daily-win reminder primer (nil on loss / practice —
                    // see makeReminderPrimer()); mirrors Sudoku's
                    // BoardView+Completion completionSurface.
                    reminderPrimer: completionReminderPrimer,
                    onClose: nil
                )
            }
        )
    }
}

// `InteractionMode` + `MinesweeperCellButton` were extracted to
// `MinesweeperCellButton.swift` (#292) to keep this file under the lint ceiling.

// MARK: - Preview

#Preview("Beginner 9x9") {
    MinesweeperBoardView(difficulty: .beginner, seed: 42)
        .environment(\.bannerSession, .disabled)
        .frame(minWidth: 360, minHeight: 480)
}
// swiftlint:enable file_length
