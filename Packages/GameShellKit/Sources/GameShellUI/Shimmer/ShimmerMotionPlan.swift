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
        /// `motion.shimmer.crossover`: the end of the M7 "100–500 ms" window.
        /// The band sweeps only inside it; past it the placeholder rests as
        /// the static redaction (the spec would swap in a `ProgressView`,
        /// which does not exist, so static is the honest "unknown" look).
        public var crossover: Duration
        /// Seconds for one band sweep. An implementation choice: the design
        /// leaves the sweep speed open. Chosen equal to `crossover` so exactly
        /// one pass fits the M7 window (see `sweepProgress(sinceAppear:...)`).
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
            sweepPeriod: 0.5
        )
    }

    /// Default: a soft highlight band sweeps across the redacted content.
    /// RM: the static redaction alone, no highlight.
    public enum PlaceholderForm: Sendable, Equatable {
        /// `window`: seconds after the band appears during which it sweeps.
        case sweep(period: Double, window: Double)
        case staticPlaceholder
    }

    /// Highlight band look: peak opacity of the white band per color scheme
    /// (a white band reads stronger on a light surface than it needs to on a
    /// dark one) and the band width as a fraction of the content width.
    enum Appearance {
        static let peakOpacityLight = 0.55
        static let peakOpacityDark = 0.18
        static let bandWidthFraction = 0.5
    }
}

public extension ShimmerMotionPlan {
    /// Derive the plan. Pure function — no environment reads.
    static func plan(reduceMotion: Bool, timing: Timing = .design) -> ShimmerMotionPlan {
        ShimmerMotionPlan(
            placeholder: reduceMotion
                ? .staticPlaceholder
                : .sweep(period: timing.sweepPeriod, window: timing.crossover.seconds)
        )
    }

    /// Sweep phase in `[0, 1)` for a band that appeared `sinceAppear` seconds
    /// ago, or nil once the `window` has elapsed (the band stops and the
    /// placeholder rests static) or before it appeared. A non-positive period
    /// has no phase and is nil.
    static func sweepProgress(sinceAppear: Double, period: Double, window: Double) -> Double? {
        guard period > 0, sinceAppear >= 0, sinceAppear < window else { return nil }
        return sinceAppear.truncatingRemainder(dividingBy: period) / period
    }
}

extension Duration {
    /// This duration in seconds.
    var seconds: Double {
        Double(components.seconds) + Double(components.attoseconds) / 1e18
    }
}
