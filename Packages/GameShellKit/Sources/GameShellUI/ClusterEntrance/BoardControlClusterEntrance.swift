// BoardControlClusterEntrance — #1133: the environment seams and modifiers for
// the G4 cluster's entrance fade (design.md §6 M11).
//
// Two pieces, because the cluster does not live as long as the board does:
// both boards unmount G4 while a modal overlay (pause, leave confirmation,
// completion) is up, and both swap cluster identity across the compact /
// regular size-class boundary. A latch held by the cluster itself would replay
// the fade on every resume and every resize. So the board's ROOT carries the
// latch (`boardControlClusterEntranceScope()`, outside every conditional) and
// publishes "entered" to whichever cluster is mounted; the cluster only
// renders that value. M11 is an entrance "as the board settles": at most once
// per board (zero times if the board opens with an overlay already up — the
// latch flips on the board's appear, not the cluster's).
//
// Why the board views and not the shared hosts (`GameModalContent`,
// `RootShellView`'s destination): the hosts wrap each game's board LOADER, so
// a scope there would latch while the loading state shows and the cluster
// would arrive already opaque. The board view is the first view that appears
// together with the cluster. Each game's board view therefore carries one
// `.boardControlClusterEntranceScope()` line.

public import SwiftUI

/// Whether boards play the cluster entrance fade.
///
/// DETERMINISM CONTRACT: the default is `.settled`, which renders the cluster
/// fully opaque from its first frame — exactly what shipped before #1133 — so
/// every leaf-view snapshot renders the settled cluster by construction, with
/// no wall-clock dependence. Only the app composition root (`makeGameApp`)
/// opts into `.live`; a live-simulator capture (`store:capture`) therefore
/// runs `.live` and relies on its settle wait, like any other app animation.
/// Same determinism contract as `ShimmerClock` (#1131).
public enum BoardControlClusterEntranceMode: Sendable, Equatable {
    case settled
    case live
}

private struct BoardControlClusterEntranceModeKey: EnvironmentKey {
    static let defaultValue = BoardControlClusterEntranceMode.settled
}

/// What the board's scope publishes to its cluster. Default `true`: a cluster
/// with no scope above it (a leaf snapshot of the cluster alone) is opaque.
private struct BoardControlClusterHasEnteredKey: EnvironmentKey {
    static let defaultValue = true
}

public extension EnvironmentValues {
    /// See `BoardControlClusterEntranceMode` for the determinism contract.
    /// Default `.settled`.
    var boardControlClusterEntranceMode: BoardControlClusterEntranceMode {
        get { self[BoardControlClusterEntranceModeKey.self] }
        set { self[BoardControlClusterEntranceModeKey.self] = newValue }
    }
}

extension EnvironmentValues {
    var boardControlClusterHasEntered: Bool {
        get { self[BoardControlClusterHasEnteredKey.self] }
        set { self[BoardControlClusterHasEnteredKey.self] = newValue }
    }
}

public extension View {
    /// Owns the board's cluster-entrance latch. Apply once, at the board
    /// view's root, outside the size-class branch and the overlay conditional,
    /// so the fade plays at most once per board and never on resume or resize.
    func boardControlClusterEntranceScope() -> some View {
        modifier(BoardControlClusterEntranceScope())
    }
}

extension View {
    /// The cluster's side: renders the scope's latch as opacity.
    ///
    /// Never gates input beyond the fade: opacity only, no
    /// `.allowsHitTesting`. From the scope's `onAppear` on, the model value is
    /// "entered" and the animation interpolates only the rendered opacity.
    /// Before that `onAppear` the cluster is at opacity 0, which SwiftUI does
    /// not hit-test, so any input dead zone is at most that first pass —
    /// inside the cover / push transition.
    func boardControlClusterEntrance() -> some View {
        modifier(BoardControlClusterEntranceOpacity())
    }
}

private struct BoardControlClusterEntranceScope: ViewModifier {
    @Environment(\.boardControlClusterEntranceMode) private var mode
    // Read even though M11 ignores it today, so a future Reduce Motion form in
    // the plan reaches the view without touching this call.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasEntered = false

    func body(content: Content) -> some View {
        content
            .environment(\.boardControlClusterHasEntered, mode == .settled || hasEntered)
            .onAppear {
                guard mode == .live, !hasEntered else { return }
                let plan = BoardControlClusterMotionPlan.plan(reduceMotion: reduceMotion)
                withAnimation(.easeOut(duration: plan.fadeDuration)) { hasEntered = true }
            }
    }
}

private struct BoardControlClusterEntranceOpacity: ViewModifier {
    @Environment(\.boardControlClusterHasEntered) private var hasEntered

    func body(content: Content) -> some View {
        content.opacity(hasEntered ? 1 : 0)
    }
}
