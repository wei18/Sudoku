// LoadingPlaceholder — #1131: `.redacted(reason: .placeholder)` plus the M7
// shimmer band, as one shared modifier (design.md §6 M7).
//
// The view chain is identical whether active or not: only the overlay's
// CONTENT varies, so loading → loaded never resets the content's identity or
// @State. Reduce Motion and the default `.frozen` clock draw no band, which
// is exactly the static redaction that shipped before.
//
// The band sweeps only inside the M7 window (`Timing.crossover`, counted from
// when the band appeared). Past it the band and its timeline are removed and
// the placeholder rests static, so a skeleton that never resolves (degraded
// CloudKit) costs nothing per frame.

public import SwiftUI

public extension View {
    /// Redact as a placeholder while `isActive`, with the animated shimmer
    /// band when the environment's plan and clock allow it.
    func loadingPlaceholder(_ isActive: Bool) -> some View {
        modifier(LoadingPlaceholderModifier(isActive: isActive))
    }
}

private struct LoadingPlaceholderModifier: ViewModifier {
    let isActive: Bool
    @Environment(\.shimmerMotionPlan) private var plan
    @Environment(\.shimmerClock) private var clock
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .redacted(reason: isActive ? .placeholder : [])
            .overlay {
                // The masked copy of `content` exists for the whole active,
                // non-frozen episode (also after the sweep window ends). Safe
                // only because no call site's content carries `.task`,
                // `.onAppear` or `@State` that a second instance would repeat.
                if isActive, case let .sweep(period, window) = plan.placeholder,
                   let source = bandSource {
                    ShimmerSweepBand(source: source, period: period, window: window, colorScheme: colorScheme)
                        .mask { content.redacted(reason: .placeholder) }
                }
            }
    }

    /// `.frozen` is resolved here, once: the band only ever sees a source that draws.
    private var bandSource: ShimmerSweepBand.Source? {
        switch clock {
        case .frozen: nil
        case .live: .live
        case let .pinned(progress): .pinned(progress)
        }
    }
}

private struct ShimmerSweepBand: View {
    enum Source {
        case live
        case pinned(Double)
    }

    let source: Source
    let period: Double
    let window: Double
    let colorScheme: ColorScheme

    /// Set when the band appears; the overlay's `if` re-creates this view on
    /// each activation, so every loading episode starts a fresh window.
    @State private var appeared = Date()
    @State private var windowElapsed = false

    var body: some View {
        switch source {
        case let .pinned(progress):
            band(progress: progress)
        case .live:
            if !windowElapsed {
                TimelineView(.animation) { context in
                    if let progress = ShimmerMotionPlan.sweepProgress(
                        sinceAppear: context.date.timeIntervalSince(appeared),
                        period: period,
                        window: window
                    ) {
                        band(progress: progress)
                    }
                }
                .task {
                    // try?: cancellation (loading ended first) is normal control flow.
                    try? await Task.sleep(for: .seconds(window))
                    windowElapsed = true
                }
            }
        }
    }

    private func band(progress: Double) -> some View {
        let peak = colorScheme == .dark
            ? ShimmerMotionPlan.Appearance.peakOpacityDark
            : ShimmerMotionPlan.Appearance.peakOpacityLight
        let fraction = ShimmerMotionPlan.Appearance.bandWidthFraction
        return GeometryReader { proxy in
            let bandWidth = proxy.size.width * fraction
            // Starts fully off the leading edge, ends fully off the trailing edge.
            let travel = proxy.size.width + bandWidth
            LinearGradient(
                colors: [.clear, .white.opacity(peak), .clear],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: bandWidth)
            .offset(x: -bandWidth + travel * progress)
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
