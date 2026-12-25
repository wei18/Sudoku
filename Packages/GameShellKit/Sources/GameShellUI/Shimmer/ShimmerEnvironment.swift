// ShimmerEnvironment — #1131: environment seams for the loading shimmer.

public import SwiftUI

/// Where the shimmer band's phase comes from.
///
/// DETERMINISM CONTRACT: the default is `.frozen`, which draws no highlight
/// at all, so every leaf-view snapshot / store capture renders exactly the
/// static placeholder by construction, with no wall-clock dependence. Only
/// the app composition root (`makeGameApp`) opts into `.live`. `.pinned`
/// lets a rendered test draw the band at a fixed phase.
public enum ShimmerClock: Sendable, Equatable {
    case frozen
    case live
    case pinned(progress: Double)
}

private struct ShimmerReduceMotionOverrideKey: EnvironmentKey {
    static let defaultValue: Bool? = nil
}

private struct ShimmerTimingKey: EnvironmentKey {
    static let defaultValue = ShimmerMotionPlan.Timing.design
}

private struct ShimmerClockKey: EnvironmentKey {
    static let defaultValue = ShimmerClock.frozen
}

public extension EnvironmentValues {
    /// Test seam: `accessibilityReduceMotion` is read-only. `nil` (default)
    /// means "use the system setting".
    var shimmerReduceMotionOverride: Bool? {
        get { self[ShimmerReduceMotionOverrideKey.self] }
        set { self[ShimmerReduceMotionOverrideKey.self] = newValue }
    }

    /// Test seam; production never sets it, so the design values apply.
    var shimmerTiming: ShimmerMotionPlan.Timing {
        get { self[ShimmerTimingKey.self] }
        set { self[ShimmerTimingKey.self] = newValue }
    }

    /// See `ShimmerClock` for the determinism contract. Default `.frozen`.
    var shimmerClock: ShimmerClock {
        get { self[ShimmerClockKey.self] }
        set { self[ShimmerClockKey.self] = newValue }
    }

    /// The plan the placeholder draws from: override ?? system Reduce Motion,
    /// plus `shimmerTiming`. Read-only.
    var shimmerMotionPlan: ShimmerMotionPlan {
        ShimmerMotionPlan.plan(
            reduceMotion: ShimmerMotionPlan.effectiveReduceMotion(
                override: shimmerReduceMotionOverride,
                system: accessibilityReduceMotion
            ),
            timing: shimmerTiming
        )
    }
}
