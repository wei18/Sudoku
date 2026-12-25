// PracticeHubViewModel — difficulty picker + draw + shimmer threshold.
//
// Per docs/designs/04-practice-hub.md. Shimmer (.loadingPlaceholder) is reserved for
// generator latencies > 100ms (design-system.md §Loading & Placeholder).
// Sub-100ms operations skip any animation to avoid flash; > 500 ms would
// switch to ProgressView but the generator p95 is already < 300 ms.

public import Foundation
public import SwiftUI
import GameShellUI
public import SudokuPersistence
public import SudokuEngine

public enum PracticeHubLoadingState: Sendable, Equatable {
    case idle
    /// Drawing started < 100 ms ago — no UI indicator (no flash).
    case drawingQuiet
    /// Drawing has crossed 100 ms — show shimmer.
    case drawingShimmer
    case drawn(PuzzleEnvelope)
    case failed(String)
}

@MainActor
@Observable
public final class PracticeHubViewModel {
    public var difficulty: Difficulty
    public private(set) var loadingState: PracticeHubLoadingState = .idle

    /// Navigation path store (issue #240): routes through an injected
    /// `Binding<[AppRoute]>` when `RouteFactory` hoists `RootViewModel.path`
    /// via `init(path:)`, otherwise a local stub (previews / unit tests).
    /// Mirrors `HomeViewModel`'s pattern (issue #197).
    private var routePath: RoutePath<AppRoute>

    /// Single public view of the navigation path. Callers do not need to know
    /// which mode (injected binding / local stub) is active.
    public var path: [AppRoute] {
        get { routePath.effectivePath }
        set { routePath.effectivePath = newValue }
    }

    private let provider: any PuzzleProviderProtocol
    private let shimmerDelayNanos: UInt64
    /// `motion.shimmer.delay` (100 ms) from the shared plan, in nanoseconds.
    public static let designShimmerDelayNanos: UInt64 = {
        let parts = ShimmerMotionPlan.Timing.design.delay.components
        return UInt64(parts.seconds) * 1_000_000_000 + UInt64(parts.attoseconds / 1_000_000_000)
    }()
    // #720 G1: fires when the player picks a new difficulty segment so the
    // composition root can persist it (mirrors `AudioSettingsModel`'s
    // injected setter closures). `nil` (previews / most unit tests) makes
    // this a no-op.
    private let persistDifficulty: ((Difficulty) -> Void)?

    public init(
        provider: any PuzzleProviderProtocol,
        shimmerDelayNanos: UInt64 = PracticeHubViewModel.designShimmerDelayNanos,
        initialDifficulty: Difficulty = .medium,
        persistDifficulty: ((Difficulty) -> Void)? = nil,
        path: Binding<[AppRoute]>? = nil
    ) {
        self.provider = provider
        self.shimmerDelayNanos = shimmerDelayNanos
        self.difficulty = initialDifficulty
        self.persistDifficulty = persistDifficulty
        self.routePath = RoutePath(path)
    }

    /// Internal flip used by the >100 ms shimmer task so tests can assert
    /// the transition without timing flakiness.
    public func promoteToShimmer() {
        if case .drawingQuiet = loadingState {
            loadingState = .drawingShimmer
        }
    }

    /// Snapshot-test seam: set the loading state directly for deterministic
    /// rendering of intermediate states without spinning a real generator.
    public func setLoadingStateForTesting(_ state: PracticeHubLoadingState) {
        self.loadingState = state
    }

    public func drawPuzzle() async {
        loadingState = .drawingQuiet
        // The 100 ms no-flash threshold is the shared `PlaceholderThreshold`
        // (#1131); Minesweeper Practice runs the same seam.
        await PlaceholderThreshold.run(
            after: .nanoseconds(shimmerDelayNanos),
            onCrossed: { [weak self] in self?.promoteToShimmer() },
            operation: { [self] in
                do {
                    let envelope = try await provider.fetchPracticePool(difficulty: difficulty)
                    loadingState = .drawn(envelope)
                } catch {
                    loadingState = .failed(String(describing: error))
                }
            }
        )
    }

    public func playTapped() {
        guard case .drawn(let envelope) = loadingState else { return }
        path.append(.board(puzzleId: envelope.identity.puzzleId))
    }

    /// User switched difficulty segment — clear any drawn puzzle so the
    /// "New Game" CTA reads as primary again. (#885: CTA wording unified
    /// from "Draw new puzzle" to "New Game" across both apps.)
    public func selectDifficulty(_ next: Difficulty) {
        difficulty = next
        loadingState = .idle
        persistDifficulty?(next)
    }
}
