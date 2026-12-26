// BoardControlClusterEntrance — #1133: the environment seam and modifier for
// the G4 cluster's entrance fade (design.md §6 M11).

public import SwiftUI

/// Whether the cluster plays its entrance fade.
///
/// DETERMINISM CONTRACT: the default is `.settled`, which renders the cluster
/// fully opaque from its first frame — exactly what shipped before #1133 — so
/// every leaf-view snapshot / store capture renders the settled cluster by
/// construction, with no wall-clock dependence. Only the app composition root
/// (`makeGameApp`) opts into `.live`. Same shape as `ShimmerClock` (#1131).
public enum BoardControlClusterEntrance: Sendable, Equatable {
    case settled
    case live
}

private struct BoardControlClusterEntranceKey: EnvironmentKey {
    static let defaultValue = BoardControlClusterEntrance.settled
}

public extension EnvironmentValues {
    /// See `BoardControlClusterEntrance` for the determinism contract.
    /// Default `.settled`.
    var boardControlClusterEntrance: BoardControlClusterEntrance {
        get { self[BoardControlClusterEntranceKey.self] }
        set { self[BoardControlClusterEntranceKey.self] = newValue }
    }
}

/// Fades the cluster in once per view identity when the entrance is `.live`.
///
/// Never gates input: it changes opacity only, adds no `.allowsHitTesting`,
/// and `onAppear` sets the opaque MODEL value before the first frame is
/// committed — the animation interpolates only the rendered value, and
/// SwiftUI hit-tests against the model.
struct BoardControlClusterEntranceModifier: ViewModifier {
    @Environment(\.boardControlClusterEntrance) private var entrance
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasEntered = false

    func body(content: Content) -> some View {
        content
            .opacity(entrance == .live && !hasEntered ? 0 : 1)
            .onAppear {
                guard entrance == .live, !hasEntered else { return }
                switch BoardControlClusterMotionPlan.plan(reduceMotion: reduceMotion).entrance {
                case let .fade(duration):
                    withAnimation(.easeOut(duration: duration)) { hasEntered = true }
                }
            }
    }
}
