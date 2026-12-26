// BoardControlClusterMotionPlan — #1133: the G4 control cluster's entrance
// (design.md §6 M11) as a pure value, so Sudoku and Minesweeper read the SAME
// timing and the SAME Reduce Motion choice (mirror principle). Same call shape
// as `CellFeedbackMotionPlan` / `CompletionMotionPlan` / `ShimmerMotionPlan`.
//
// Reduce Motion: M11's Reduce Motion column reads 同 ("identical"), so the
// plan is the same 0.25 s fade either way. A fade has no x/y/z travel, which
// is what the HIG asks Reduce Motion to replace ("Replacing transitions in x-,
// y-, and z-axes with fades"), so there is nothing to degrade. One form only,
// so no form enum: add one if M11 ever gains a Reduce Motion variant.

public struct BoardControlClusterMotionPlan: Sendable, Equatable {
    /// Seconds the cluster takes to fade from transparent to opaque.
    public var fadeDuration: Double

    public init(fadeDuration: Double) {
        self.fadeDuration = fadeDuration
    }

    /// design.md §6 M11: fade in 0.25 s. The number lives here exactly once.
    public static let designFadeDuration = 0.25
}

public extension BoardControlClusterMotionPlan {
    /// Derive the plan. Pure function — no environment reads.
    ///
    /// `reduceMotion` is taken so callers read every motion plan the same way,
    /// and ignored on purpose: §6 M11's Reduce Motion column is 同.
    static func plan(reduceMotion _: Bool) -> BoardControlClusterMotionPlan {
        BoardControlClusterMotionPlan(fadeDuration: designFadeDuration)
    }
}
