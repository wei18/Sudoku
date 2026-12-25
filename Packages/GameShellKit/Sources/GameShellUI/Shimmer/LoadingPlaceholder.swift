// LoadingPlaceholder — #1131: `.redacted(reason: .placeholder)` plus the M7
// shimmer band, as one shared modifier (design.md §6 M7).
//
// The view chain is identical whether active or not: only the overlay's
// CONTENT varies, so loading → loaded never resets the content's identity or
// @State. Reduce Motion and the default `.frozen` clock draw no band, which
// is exactly the static redaction that shipped before.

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
                if isActive, case let .sweep(period) = plan.placeholder, clock != .frozen {
                    ShimmerSweepBand(period: period, clock: clock, colorScheme: colorScheme)
                }
            }
    }
}

private struct ShimmerSweepBand: View {
    let period: Double
    let clock: ShimmerClock
    let colorScheme: ColorScheme

    var body: some View {
        switch clock {
        case .frozen:
            EmptyView()
        case let .pinned(progress):
            band(progress: progress)
        case .live:
            TimelineView(.animation) { context in
                band(
                    progress: ShimmerMotionPlan.sweepProgress(
                        elapsed: context.date.timeIntervalSinceReferenceDate,
                        period: period
                    )
                )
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
