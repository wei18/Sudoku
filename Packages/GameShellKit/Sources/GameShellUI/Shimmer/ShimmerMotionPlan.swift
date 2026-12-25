// ShimmerMotionPlan — #1131: the loading-placeholder shimmer (design.md §6 M7)
// as a pure value, so Sudoku and Minesweeper read the SAME timings and the
// SAME Reduce Motion choice instead of each re-deriving them (mirror
// principle). Same shape as `CellFeedbackMotionPlan` / `CompletionMotionPlan`.
//
// Reduce Motion: the static `.redacted(reason: .placeholder)` that shipped
// before this plan IS M7's Reduce Motion form, so `.staticPlaceholder` draws
// nothing extra — the view renders exactly what it rendered before.

public struct ShimmerMotionPlan: Sendable, Equatable {
    public var placeholder: PlaceholderForm

    public init(placeholder: PlaceholderForm) {
        self.placeholder = placeholder
    }

    /// The shimmer's numbers. Injectable so a rendered test can supply a
    /// different period; production always uses `.design`.
    public struct Timing: Sendable, Equatable {
        /// design-system.md §Loading & Placeholder `motion.shimmer.delay`:
        /// work finishing sooner than this shows no placeholder at all (no flash).
        public var delay: Duration
        /// `motion.shimmer.crossover`: past this the spec would swap the
        /// shimmer for a `ProgressView`. Carried for the M7 "100–500 ms"
        /// window; nothing switches today (generator p95 < 300 ms).
        public var crossover: Duration
        /// Seconds for one band sweep. An implementation choice: the design
        /// leaves the sweep speed open.
        public var sweepPeriod: Double

        public init(delay: Duration, crossover: Duration, sweepPeriod: Double) {
            self.delay = delay
            self.crossover = crossover
            self.sweepPeriod = sweepPeriod
        }

        /// Each number lives here exactly once.
        public static let design = Timing(
            delay: .milliseconds(100),
            crossover: .milliseconds(500),
            sweepPeriod: 1.2
        )
    }

    /// Default: a soft highlight band sweeps across the redacted content.
    /// RM: the static redaction alone, no highlight.
    public enum PlaceholderForm: Sendable, Equatable {
        case sweep(period: Double)
        case staticPlaceholder
    }

    /// Peak opacity of the white highlight band, per color scheme (a white
    /// band reads stronger on a light surface than it needs to on a dark one).
    enum Appearance {
        static let peakOpacityLight = 0.55
        static let peakOpacityDark = 0.18
        /// Band width as a fraction of the content width.
        static let bandWidthFraction = 0.5
    }
}

public extension ShimmerMotionPlan {
    /// Derive the plan. Pure function — no environment reads.
    static func plan(reduceMotion: Bool, timing: Timing = .design) -> ShimmerMotionPlan {
        ShimmerMotionPlan(
            placeholder: reduceMotion ? .staticPlaceholder : .sweep(period: timing.sweepPeriod)
        )
    }

    /// Sweep phase in `[0, 1)` for `elapsed` seconds. Negative elapsed wraps
    /// forward; a non-positive period has no phase and returns 0.
    static func sweepProgress(elapsed: Double, period: Double) -> Double {
        guard period > 0 else { return 0 }
        let phase = elapsed.truncatingRemainder(dividingBy: period) / period
        return phase < 0 ? phase + 1 : phase
    }

    /// Resolve the system Reduce Motion setting against a test override.
    static func effectiveReduceMotion(override: Bool?, system: Bool) -> Bool {
        override ?? system
    }
}
