// BoardControlClusterMotionPlan — #1133: the G4 control cluster's entrance
// (design.md §6 M11) as a pure value, so Sudoku and Minesweeper read the SAME
// timing and the SAME Reduce Motion choice (mirror principle). Same shape as
// `CellFeedbackMotionPlan` / `CompletionMotionPlan` / `ShimmerMotionPlan`.
//
// Reduce Motion: M11's Reduce Motion column reads 同 ("identical"), so the
// plan is the same 0.25 s fade either way. A fade has no x/y/z travel, which
// is what the HIG asks Reduce Motion to replace ("Replacing transitions in x-,
// y-, and z-axes with fades"), so there is nothing to degrade.

public struct BoardControlClusterMotionPlan: Sendable, Equatable {
    public var entrance: EntranceForm

    public init(entrance: EntranceForm) {
        self.entrance = entrance
    }

    /// The entrance's numbers. Injectable for tests; production always uses
    /// `.design`.
    public struct Timing: Sendable, Equatable {
        /// Seconds the cluster takes to fade from transparent to opaque.
        public var fade: Double

        public init(fade: Double) {
            self.fade = fade
        }

        /// design.md §6 M11: fade in 0.25 s. Each number lives here exactly once.
        public static let design = Timing(fade: 0.25)
    }

    /// How the cluster arrives on screen.
    public enum EntranceForm: Sendable, Equatable {
        /// Opacity 0 → 1 over `duration` seconds.
        case fade(duration: Double)
    }
}

public extension BoardControlClusterMotionPlan {
    /// Derive the plan. Pure function — no environment reads.
    ///
    /// `reduceMotion` is accepted so callers read every motion plan the same
    /// way, and ignored on purpose: §6 M11's Reduce Motion column is 同.
    static func plan(reduceMotion _: Bool, timing: Timing = .design) -> BoardControlClusterMotionPlan {
        BoardControlClusterMotionPlan(entrance: .fade(duration: timing.fade))
    }
}
