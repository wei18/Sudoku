# Navigation Flows — Sudoku & Minesweeper (AS-BUILT)

**Status:** as-built at `9d6bf71` (2026-07-05) · partially superseded by 3.0 (see the note below) · anchored by `mise run scan:design_contracts`

> ⚠️ **Partially superseded by 3.0 (#1020 / #1038, 2026-08-25).** `HOME` is
> retired: the root is a 3-tab `sidebarAdaptable` shell with one path per tab
> (`GameShellUI/RootShellView.swift`, `GameAppKit/GameRootViewModel.swift`),
> the Today tab is the landing screen, and the `home` / `stats` routes no
> longer exist (`scripts/design/contracts.py` N-A / N-D / N-E). Every
> remaining `HOME` mention below — the §1 route enums, the §2 hub list and
> resume-refresh prose (#679, redefined by design.md §3.6.2 / N-C), the §3
> diagrams and chains S1–S3 / M1–M3, and negative flow N4 — is the pre-3.0
> record, superseded by the 3.0 spec PR (those anchored BREAK rows own the
> rewrite) and kept until this doc is regenerated for 3.0. The GC entry
> points (S5 / M6 / N14) were re-pointed to the Progress tab by #1081.

**Scope:** iOS iPhone (board = `fullScreenCover` modal; everything else =
`NavigationStack` push) and macOS (everything, including the board, is a
`NavigationStack` push). iPad regular size class uses the same route table
via `NavigationSplitView` — see `GameShellUI/NavigationStackHost.swift`; it is
not a third contract.

**This doc supersedes the flow claims in** `docs/v1/design.md` §How.5 and
`docs/designs/01-root.md` … `08-settings.md` (a scoped AS-BUILT-UPDATE banner
was added to each rather than rewriting the frozen v1 content — see those
files for the pointer back here).

Per-screen detail (element inventories, exact copy, a11y ids, covering
behavior, state variants) lives in **`docs/screen-contracts.md`**; this doc
holds the navigation **model** and the **chains** between screens (§3) plus
the **negative flows** (§4). Screen IDs (`PROGRESS`, `SUD-BOARD`, `MS-DAILY-HUB`,
…) are defined there and referenced here without re-deriving them.

DEBUG-only hooks (`-uitest-*` launch-arg routes, `UITestRouteModifier`,
`UITestLaunchArg`) are excluded from every flow below — they exist only to
seed E2E fixture state (see `Packages/GameAppKit/Sources/GameAppKit/
UITestLaunchArg.swift` / `UITestRouteModifier.swift`) and have no product
entry point.

---

## 1. Route enums (source of truth)

**Sudoku** (`SudokuUI/Navigation/AppRoute.swift`) — `Codable` for deep-link
round-tripping:

```swift
public enum AppRoute: Hashable, Sendable, Codable {
    case home
    case daily
    case practice
    case board(puzzleId: String)
    case completion(puzzleId: String, elapsedSeconds: Int, mistakeCount: Int)
    case settings
    case stats   // #773: Statistics screen, pushed from HOME's secondary entry (see STATS in screen-contracts.md)
}
```

**Minesweeper** (`MinesweeperUI/AppRoute.swift`) — not `Codable` (no MS
deep-link spec yet); one extra case per Epic 8 (SDD-003) daily-failure UX and
one for resume:

```swift
public enum AppRoute: Hashable, Sendable {
    case board(difficulty: Difficulty, seed: UInt64, mode: GameMode)
    case replayDailyBoard(difficulty: Difficulty, seed: UInt64)   // unscored free replay of a failed daily
    case completion(difficulty: Difficulty, mode: GameMode, day: String?)  // re-view a solved daily (#386); `day` widened by #826 (week-strip past-day review), required since #1130; nil = untitled overlay layout (#1049)
    case resumeBoard(recordName: String, mode: GameMode)           // #455 resume from CloudKit save
    case daily
    case practice
    case settings
    case stats   // #773: Statistics screen, pushed from HOME's secondary entry (see STATS in screen-contracts.md)
}
```

Neither enum has a `.home` case that is ever pushed in Minesweeper, and
Sudoku's `.home` is likewise never pushed (`LiveRouteFactory.view(for:.home)`
returns `EmptyView()` — root content renders `HOME` directly). Neither enum
has a `.leaderboard` case — full leaderboard browsing is a Game Center modal
side-effect, not a route (issue #49, 2026-05-20; see `GC-DASHBOARD` in
`screen-contracts.md`).

---

## 2. Shared navigation model

**Two presentation contexts, one route table:**

- **iOS (compact):** hubs (`HOME`/`SUD-DAILY-HUB`/`MS-DAILY-HUB`/etc.) push
  routes onto a `NavigationStack`. A board opened from a card on the visible
  hub skips the stack: `GameRootViewModel.setPath` presents it directly, so the card's
  thumbnail stays on screen as the zoom source (#1132). Every other board
  route (resume pill, deep link) is intercepted by `GameBoardRedirect`
  (`GameAppKit/GameBoardRedirect.swift`): the redirect
  view pops itself off the stack in `.onAppear` and instead calls
  `GameRootViewModel.presentGame(route:)`, which flips `activeGameRoute` +
  `isGamePresented` → `GameRoot` renders the board inside a
  `.fullScreenCover`. The decision is centralized in the shared
  `boardDestination(route:path:onPresentBoard:buildInline:)` helper so every
  game's `LiveRouteFactory` shares one two-context contract instead of
  re-deriving it.
- **macOS:** `onPresentBoard` is wired to `nil` (`#if os(iOS) … #else nil
  #endif` at both apps' `Live.swift`), so `boardDestination` always falls
  through to `buildInline()` — every route, including the board, is a plain
  `NavigationStack` push. There is no macOS `fullScreenCover` path at all
  (SwiftUI's `.fullScreenCover` is iOS-only).

**The unified pause menu** (`PauseOverlayView`, shared component, #660): a
full-screen `.ultraThinMaterial` mask + centred card with Resume (primary)
and Leave (destructive, when wired — both boards always wire it). Leave calls
the SwiftUI `dismiss()` environment action directly, which pops a push OR
collapses a `fullScreenCover` depending on context — **no branching code is
needed at the call site** because `dismiss()` is context-polymorphic. See
`PAUSE-OVERLAY` in `screen-contracts.md`.

**#681 (2026-07-05) — MS `.idle` had no reachable exit:** MS defers session
start to the first reveal/flag (first-click-safe mine placement), so a
just-mounted board sits in `.idle` before any tap. The pause toggle was
gated to `.playing || isPaused`, so the pre-first-tap board rendered with NO
back, no pause control, and edge-swipe already a no-op (#660) — a
fat-fingered difficulty pick (e.g. Expert 16×30) stranded the player with
force-quit as the only escape. Fixed by widening the gate to also render in
`.idle`; tapping it there sets a view-local `showIdleLeaveOverlay` flag and
mounts the same `PAUSE-OVERLAY` WITHOUT calling `viewModel.pause()` (which
deliberately no-ops on `.idle` — there is no running clock to freeze).
Sudoku never had this gap: `BoardLoaderView.startOrResume()` drives the
session to `.playing` at mount (`SudokuUI/Board/BoardLoaderView.swift:189`),
so `SUD-BOARD` is never rendered in `.idle`.

**#849/#868 (2026-07-19) — Sudoku adopted the same state-aware toolbar
mapping, via a narrower trigger:** Sudoku's pause toggle now branches on the
same shared `BoardLeaveOrPauseState` enum MS already used
(`GameShellUI/BoardLeaveOrPauseControl.swift:26-34`). While a session is
`.playing` with `elapsedSeconds == 0` AND `!canUndo` (freshly opened,
nothing accrued to freeze — narrower than MS's `.idle` status check, since
Sudoku always starts a session `.playing`), tapping the toggle sets a
view-local `showReadyLeaveOverlay` flag and opens the same `PAUSE-OVERLAY`
directly, WITHOUT calling `viewModel.pause()` — Sudoku's analogue of MS's
`.idle`-pre-first-tap gap above, just gated on time+undo instead of session
status (`SudokuUI/Board/BoardView+AccessibilityHeader.swift:132-137`,
`SudokuUI/Board/BoardView.swift:106-119`). See `SUD-BOARD` in
`screen-contracts.md` for the full per-interaction branch.

**The in-board `CompletionOverlayScaffold` is the ONE terminal completion
surface** (#669) on every platform. Prior to #667 the macOS push path pushed
a *separate* `.completion` route whose Close only popped that one route,
stranding the player on the solved board underneath (audit P1). Since #667,
`BoardView+Completion.exitToHub(dismiss:)` picks `dismiss()` (iOS modal) vs.
one `path` pop (macOS push) so Close always lands back on the hub that
pushed the board, on both platforms. The pushed `.completion` route still
exists in both apps' `AppRoute`, but it now serves ONLY the daily re-view
flow (Sudoku #379, MS #386) — see `SUD-COMPLETION-REVIEW` /
`MS-COMPLETION-REVIEW` in `screen-contracts.md`; it is never reachable from a
live board solve.

**Resume-pill refresh triggers (#679):** `GameRootViewModel.bootstrap()`
fetches the resume candidate exactly once per launch (idempotent gate), so a
game ending and returning to `HOME` needs an explicit re-fetch to clear a
stale pill:
- `dismissGame()` (iOS modal collapse) always calls
  `refreshResumeCandidate()`.
- `GameRoot.shellContent`'s `path` setter treats any **shrink** of the push
  path (macOS pop, of any depth, board or not) as "a route just went away"
  and refreshes too — one cheap CK query, harmless to run for non-board pops.

---

## 3. Flow chains

### 3.1 Sudoku

```mermaid
flowchart TD
    HOME
    SDH[SUD-DAILY-HUB]
    SPH[SUD-PRACTICE-HUB]
    SB[SUD-BOARD]
    SBF[SUD-BOARD-LOAD-FAILED]
    SPO[PAUSE-OVERLAY]
    SCO[SUD-COMPLETION-OVERLAY]
    SCR[SUD-COMPLETION-REVIEW]
    SET[SETTINGS]
    GCD[GC-DASHBOARD]
    GCA[GC-SIGNED-OUT-ALERT]

    HOME -->|Daily card, push .daily| SDH
    HOME -->|Practice card, push .practice| SPH
    HOME -->|resume pill| SBF
    HOME -.->|Leaderboard, authenticated| GCD
    HOME -.->|Leaderboard, signed out| GCA
    HOME -->|Settings card, push .settings| SET

    SDH -->|uncompleted card, push .board| SBF
    SDH -->|completed card, push .completion| SCR
    SCR -->|Close, pop| SDH

    SPH -->|Draw new puzzle, push .board| SBF

    SBF -->|.loaded| SB
    SBF -->|Retry, in place| SBF

    SB -->|pause| SPO
    SPO -->|Resume| SB
    SPO -->|Leave, dismiss/pop| HOME

    SB -->|solve, in-board overlay| SCO
    SCO -->|Close, exitToHub| HOME
    SCO -->|Play Again, practice-only iOS-only| SB
```

| # | Chain | Notes |
|---|---|---|
| S1 | `HOME → SUD-DAILY-HUB → SUD-BOARD-LOAD-FAILED(.loaded) → SUD-BOARD → SUD-COMPLETION-OVERLAY → Close → SUD-DAILY-HUB` | `exitToHub` pops one push entry on macOS; dismisses the cover on iOS — both land the player back on the hub, never the solved board (#667). |
| S2 | `HOME → SUD-PRACTICE-HUB → (draw+play in one tap) → SUD-BOARD-LOAD-FAILED → SUD-BOARD → SUD-COMPLETION-OVERLAY → Play Again → new SUD-BOARD` | Play Again only exists when `onPresentBoard` is wired (iOS only); macOS Practice completion is Close-only. |
| S3 | `HOME(resume pill) → SUD-BOARD-LOAD-FAILED → SUD-BOARD` | Same loader as S1/S2 — the resume pill routes to `.board(puzzleId:)`, not a distinct resume route. |
| S4 | `SUD-DAILY-HUB(completed card) → SUD-COMPLETION-REVIEW → Close → SUD-DAILY-HUB` | #379. Pop, not dismiss — this is always a push (never modal) since it targets the hub's own stack. |
| S5 | `PROGRESS(Leaderboards or Achievements row, authenticated) → GC-DASHBOARD(external)` / `PROGRESS(either row, signed out) → GC-SIGNED-OUT-ALERT → OK → PROGRESS` | Side-effect, never a route. Re-pointed from the retired HOME leaderboard card by #1081 (#1020 C-15 / C-36, N-F); the `SETTINGS` GC row is the other entry — see N14. |
| S6 | reminder notification tap → `.daily` pushed (if not already on top) → `SUD-DAILY-HUB` | `Live.swift` `reminderTapRoute`; Sudoku only (see §4 negative flows for the MS gap). |
| S7 | `SETTINGS` + sheets — see `screen-contracts.md` `REMINDER-PRIMER` / `REMINDER-DENIED` / `CLEAR-CACHE-DIALOG` / acknowledgements deep-link | All hang off `SETTINGS`; none is a pushed `AppRoute`. |

### 3.2 Minesweeper

```mermaid
flowchart TD
    HOME
    MDH[MS-DAILY-HUB]
    MPH[MS-PRACTICE-HUB]
    MB[MS-BOARD]
    MBF[MS-BOARD-LOAD-FAILED]
    MPO[PAUSE-OVERLAY]
    MCO[MS-COMPLETION-OVERLAY]
    MCR[MS-COMPLETION-REVIEW]
    SET[SETTINGS]
    GCD[GC-DASHBOARD]
    GCA[GC-SIGNED-OUT-ALERT]

    HOME -->|Daily card, push .daily| MDH
    HOME -->|Practice card, push .practice| MPH
    HOME -->|resume pill, push .resumeBoard| MBF
    HOME -.->|Leaderboard, authenticated| GCD
    HOME -.->|Leaderboard, signed out| GCA
    HOME -->|Settings card, push .settings| SET

    MDH -->|unplayed card, push .board| MB
    MDH -->|failed card, push .replayDailyBoard| MB
    MDH -->|completed card, push .completion| MCR
    MCR -->|Close, path.removeLast| MDH

    MPH -->|Start, push .board| MB

    MBF -->|.loaded| MB
    MBF -->|Retry, in place| MBF

    MB -->|pause| MPO
    MPO -->|Resume| MB
    MPO -->|Leave, dismiss/pop| HOME

    MB -->|win or loss, in-board overlay| MCO
    MCO -->|Close, dismiss| HOME
    MCO -->|Play Again, practice-only iOS-only| MB
```

| # | Chain | Notes |
|---|---|---|
| M1 | `HOME → MS-DAILY-HUB → MS-BOARD → MS-COMPLETION-OVERLAY → Close → dismiss()` | MS's board overlay Close always calls `dismiss()` — never branches on `path` (unlike Sudoku's `exitToHub`), because `dismiss()` is already context-polymorphic (push pop OR cover collapse). |
| M2 | `HOME → MS-PRACTICE-HUB → (Start, synchronous, no draw step) → MS-BOARD → MS-COMPLETION-OVERLAY → Play Again → new MS-BOARD (fresh random seed)` | No shimmer/draw state exists in MS Practice — CODE CONTRADICTED vs. a naive Sudoku-mirror assumption (see `screen-contracts.md` `MS-PRACTICE-HUB`). |
| M3 | `HOME(resume pill) → MS-BOARD-LOAD-FAILED(.resumeBoard) → MS-BOARD` | Only `.resumeBoard` uses the async loader; fresh `.board`/`.replayDailyBoard` mount `MS-BOARD` inline (no persistence fetch needed). |
| M4 | `MS-DAILY-HUB(failed card) → MS-BOARD(.replayDailyBoard, unscored)` | Epic 8 (SDD-003). No persistence, no GC submit; the original Failed record is untouched. |
| M5 | `MS-DAILY-HUB(completed card) → MS-COMPLETION-REVIEW → Close → MS-DAILY-HUB` | **#386, Close fixed by #697: pops one `path` entry** (`path?.wrappedValue.removeLast()`), landing back on `MS-DAILY-HUB` — now symmetric with Sudoku's S4. |
| M6 | `PROGRESS(Leaderboards or Achievements row, authenticated) → GC-DASHBOARD(external)` / signed-out → alert | Same shared mechanism as Sudoku S5 (N-F2). |
| M7 | reminder notification tap → push `.daily` | Fixed by #696: MS's `GameConfig.reminderTapRoute` now mirrors Sudoku's — a tapped MS daily-ready notification pushes `.daily` (`MDH`) unless already on top. |
| M8 | `SETTINGS` + sheets | Same shared components as Sudoku §3.1 S7. |

---

## 4. Negative flows

Every exit / cancel / error / degraded path, both apps unless noted.

| # | Flow | Behavior | Code anchor |
|---|---|---|---|
| N1 | Board load failure (fresh `.board`) | `BoardLoaderView`/`MinesweeperBoardLoaderView` → `.failed(UserFacingError)` block with Retry (re-runs `load()` in place, no navigation) | `SudokuUI/Board/BoardLoaderView.swift:129-150`, `MinesweeperUI/MinesweeperBoardLoaderView.swift:93-112` |
| N2 | Resume load failure (`.resumeBoard`) | MS only reachable this way; missing record → **honest `.failed(.unknown)`**, never a silent fresh board | `MinesweeperUI/MinesweeperBoardLoaderView.swift:114-123` |
| N3 | Sudoku Practice draw failure | `.failed(reason)` inline caption on `SUD-PRACTICE-HUB`; CTA re-enabled, no navigation | `SudokuUI/Practice/PracticeHubViewModel.swift:94-96` |
| N4 | Sudoku Daily `.exhausted` (generator defect) | Inline empty-state block (warning icon, same visual language as `.failed`) "Couldn't generate today's puzzle" / "Try a different difficulty, or come back tomorrow." — **"Practice"** swaps the last path entry `.daily` → `.practice` (→ `SUD-PRACTICE-HUB`, which has the picker); **"Cancel"** pops back to HOME (#686, fixes the prior dead-`{}`-closure + no-recovery trap; #768 replaced the prior system alert) | `SudokuUI/Daily/DailyHubView.swift` `empty:` builder; `DailyHubViewModel.swift` `tryPracticeInstead()` / `dismissExhausted()` |
| N5 | Sudoku Daily `.failed` (fetch error, not exhaustion) | **#1021**: renders the `degraded` presentation — the three cards stay on screen with seed-derived skeleton thumbnails and "Not started" status, streak hero as skeleton (design.md §3.1: a phase-1 failure must still render cards). No alert, no navigation. The prior inline warning block and the shell's `failure:` builder are retired | `SudokuUI/Daily/TodayMapper.swift` (`.failed` → `.degraded`), `SudokuUI/Daily/DailyHubView.swift` |
| N6 | MS Daily has no `.empty`/`.failed` state | `dailyTrio(date:)` is synchronous, non-throwing — this failure class is structurally unreachable in MS | `MinesweeperDailyHubViewModel.swift:109` `onPhase1Error` comment: "unreachable" |
| N7 | CK signed-out / offline degradation | Resume pill silently absent (`fetchResume` throws or returns nil → `resumeCandidate = nil`); Daily hubs' phase-2 completion/failure overlay fetch degrades to "no cards marked" without blocking phase-1 render; GC surfaces degrade to `GC-SIGNED-OUT-ALERT` path | `GameRootViewModel.swift:118-132`, `DailyHubViewModel.swift:125-142`, `MinesweeperDailyHubViewModel.swift:122-155` |
| N8 | Pause mask-tap | Tapping anywhere on the blur (not just the card) resumes — same as tapping Resume | `GameShellUI/PauseOverlayView.swift:51` `.onTapGesture { onResume() }` |
| N9 | Pause → Leave | `dismiss()` — iOS collapses the `fullScreenCover` back to whatever hub presented the board; macOS pops one `NavigationStack` entry back to that hub. Same call, both contexts. | `SudokuUI/Board/BoardView.swift:90-95`, `MinesweeperUI/MinesweeperBoardView.swift:205-210` |
| N10 | Completion Close — Sudoku | `exitToHub(dismiss:)`: iOS `dismiss()`, macOS pops exactly one `path` entry (the board itself — there is no separate `.completion` push to pop post-#667) | `SudokuUI/Board/BoardView+Completion.swift:162-169` |
| N11 | Completion Close — MS (in-board overlay) | Always `dismiss()`, no `path` branch at all (MS's board never receives a `path` parameter — the board is either modally presented or pushed inline, and `dismiss()` covers both) | `MinesweeperUI/MinesweeperBoardView.swift:657-661` |
| N12 | Completion Close — re-view route, Sudoku | One `path` pop → back to `SUD-DAILY-HUB` | `SudokuAppComposition/LiveRouteFactory.swift:260` — E2E: `App/SudokuE2ETests/SudokuE2ETests.swift` `test_completionReviewCloseLandsOnDailyHub_N12` (#935 batch 3) |
| N13 | Completion Close — re-view route, MS | One `path` pop (`closePath?.wrappedValue.removeLast()`) → back to `MS-DAILY-HUB` — fixed by #697, now symmetric with N12 | `MinesweeperAppComposition/LiveRouteFactory.swift:326` — E2E: `App/MinesweeperE2ETests/MinesweeperE2ETests.swift` `test_completionReviewCloseLandsOnDailyHub_N13` (#935 batch 3) |
| N14 | GC signed-out alert | `.alert` OK → dismiss, origin screen unchanged (reachable from the `PROGRESS` tab's `Leaderboards` / `Achievements` rows — N-Q / N-AA, the Achievements row shares the same guard — OR the `SETTINGS` GC row, #685/#714 — see `GC-SIGNED-OUT-ALERT` in `screen-contracts.md`) | `GameAppKit/GameRoot.swift:113-123` (moved from `MakeGameApp+Modifiers.swift` by #685 — see that contract's dated note) — E2E: `App/SudokuE2ETests/SudokuE2ETests.swift` / `App/MinesweeperE2ETests/MinesweeperE2ETests.swift` `test_gcSignedOutAlertDismissesInPlace_N14` (#935 batch 4) |
| N15 | ATT primer decline | "Not now" → dismiss sheet, latched for the session (no re-offer), no system prompt fired; Home unaffected throughout | `AppMonetizationKit/ATTPrimerCoordinator.swift:79-81` — E2E: `App/SudokuE2ETests/SudokuE2ETests+MonetizationFlows.swift` / `App/MinesweeperE2ETests/MinesweeperE2ETests.swift` `test_attPrimerDeclineDismissesAndLatches_N15` (#935 batch 5) |
| N16 | UMP/ATT boot sequence | Runs concurrently with first-frame render (`.onAppear { Task {…} }`), **never gates Home interaction**; a failing step does not skip later steps (every step attempted, outcome logged) | `GameAppKit/MakeGameApp+Helpers.swift:16-42`, `MonetizationBootCoordinator` header comment — **OUT of E2E scope** (#935 batch 5): "never gates Home" is covered by the existing launch smoke test; step ordering / no-ATT-at-boot is unit-covered (`BootDoesNotRequestATTTests`); the UMP consent form is Google-owned + EEA/UK-only, structurally unreachable on CI sims |
| N17 | AdMob banner unresolved / degraded | Banner slot degrades to a `.failed` placeholder rather than blocking its host screen (Home / Daily / Practice / Board all keep working) | referenced by `MonetizationBootCoordinator` contract note; `BannerSlotView` — **OUT of E2E scope** (batch 4 adjudication): pure-appearance assertion with no dedicated a11y id to discriminate loaded vs. failed; snapshot/unit is the right layer |
| N18 | Reminder tap deep-link — MS | Fixed by #696 (see M7 above) — was a no-op, now pushes `.daily` like Sudoku; kept as a row here for historical negative-flow tracking | `MinesweeperAppComposition/Live.swift` `reminderTapRoute:` — **OUT of E2E scope** (#935 batch 5): no URL scheme exists anywhere in the repo (no `CFBundleURLTypes`, no `.onOpenURL`); the delegate→closure tap-routing hop is 3 lines and unit-scope, and the landing it produces is already exercised by `-uitest-route daily` |
| N19 | Clear-cache Cancel + failure | Cancel → dialog dismisses, no-op, no toast. Failure: a throwing `deleteAbandoned` (both apps, unified by #832) raises "Couldn't clear cache" failure toast, `resumeCandidate` cleared, stays on `SETTINGS` — **#687 fixed 2026-07-05 by `ca21ca9`/#690**; the prior "bug #687 / to be re-verified" note and both code anchors below were stale | `GameAppKit/SettingsViewModel.swift:93-106` (unified path; the old `MinesweeperAppComposition/LiveRouteFactory+Helpers.swift:52-85` / `SudokuUI/Settings/SettingsViewModel.swift:74-94` split no longer exists post-#832) — E2E: `App/SudokuE2ETests/SudokuE2ETests+MonetizationFlows.swift` / `App/MinesweeperE2ETests/MinesweeperE2ETests.swift` `test_clearCacheCancelAndFailureToast_N19` (#935 batch 5) |
| N20 | GC signed-out — Completion entry point | **Documentation-only row** — #698 deleted the dead leaderboard-fetch state machine (Completion VMs no longer compute `.unauthenticated` at all — the popup never had a leaderboard zone since v2.6). Any future GC signed-out feedback on Completion is a new-feature decision, not this gap; the surviving GC entry points (`PROGRESS` GC rows / Settings row; the pre-3.0 Home card is retired, #1020) are #685's scope; nothing to test | — |
| N21 | ATT system-level denied | `ATTPresenter.requestIfNeeded()` result (`.denied/.authorized/.restricted`) is discarded — no branch changes ad behavior on denial; AdMob serves non-personalized per its own SDK handling. Distinct from N15 (primer-stage "Not now") | `GameAppKit/MakeGameApp+Helpers.swift:101` (result `_ =` discarded — moved from `MakeGameApp.swift:209-210` by #935 batch 5's `makeATTPrimerCoordinator()` extraction) — **OUT of E2E scope** (#935 batch 5): the row itself documents the result is discarded with no behavioral branch to assert; the sim's ATT authorization isn't simctl-settable; unit coverage exists (`ATTPresenterTests`) |
| N22 | IAP purchase cancel / fail / pending | Each has an explicit branch: cancel → no toast, no state change; fail → failure toast; pending → no entitlement until transaction resolves via `purchaseUpdates()` | `AppMonetizationKit/.../LiveStoreKit2IAPClient.swift:77-113`, `MonetizationUI/MonetizationStateController.swift:181-213` — E2E: `App/SudokuE2ETests/SudokuE2ETests+MonetizationFlows.swift` / `App/MinesweeperE2ETests/MinesweeperE2ETests.swift` `test_iapPurchaseCancelFailPendingStayInPlace_N22` (#935 batch 5), scripted via `-uitest-iap-script` (`UITestScriptedIAPClient`) — never the real StoreKit 2 payment sheet |
| N23 | Restore Purchases — empty result | **Fixed by #950**: `restorePurchases()` now branches on the same entitlement check that already gated `markPurchased()` — a real restore shows the "Purchases restored" success toast (`monetization.toast.success`); an empty/non-matching result shows an info-style toast (`monetization.toast.info`, "No purchases to restore") instead of the previous unconditional false-success claim | `LiveStoreKit2IAPClient.swift:117-127`, `MonetizationStateController.swift:293-334` — unit: `PurchaseFlowStateTests.restoreWithNothingRestorable_showsInfoMessage_notRestored` / `restoreWithEntitlement_showsRestoredMessage_success`. E2E: `App/SudokuE2ETests/SudokuE2ETests+MonetizationFlows.swift` / `App/MinesweeperE2ETests/MinesweeperE2ETests.swift` `test_restoreWithNothingToRestoreShowsInfoNotSuccess` (#950), scripted via `-uitest-iap-script` (`UITestScriptedIAPClient.restorePurchases()` always returns `[]`) |
