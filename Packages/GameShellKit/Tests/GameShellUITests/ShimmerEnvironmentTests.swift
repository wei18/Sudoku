// ShimmerEnvironmentTests — #1131: the shimmer's environment seams and their
// determinism-contract defaults.

import SwiftUI
import Testing
@testable import GameShellUI

@Suite("Shimmer environment seams (#1131)")
struct ShimmerEnvironmentTests {

    @Test("defaults: frozen clock, no override, design timing")
    func defaults() {
        let values = EnvironmentValues()
        #expect(values.shimmerClock == .frozen)
        #expect(values.shimmerReduceMotionOverride == nil)
        #expect(values.shimmerTiming == .design)
    }

    @Test("the resolved plan follows the override and the timing")
    func resolvedPlan() {
        var values = EnvironmentValues()
        #expect(values.shimmerMotionPlan == ShimmerMotionPlan.plan(reduceMotion: false))

        values.shimmerReduceMotionOverride = true
        #expect(values.shimmerMotionPlan == ShimmerMotionPlan.plan(reduceMotion: true))

        let slow = ShimmerMotionPlan.Timing(delay: .seconds(1), crossover: .seconds(2), sweepPeriod: 9)
        values.shimmerReduceMotionOverride = false
        values.shimmerTiming = slow
        #expect(values.shimmerMotionPlan == ShimmerMotionPlan.plan(reduceMotion: false, timing: slow))
    }

    @Test("an injected clock reads back")
    func clockReadsBack() {
        var values = EnvironmentValues()
        values.shimmerClock = .pinned(progress: 0.25)
        #expect(values.shimmerClock == .pinned(progress: 0.25))
        values.shimmerClock = .live
        #expect(values.shimmerClock == .live)
    }
}
