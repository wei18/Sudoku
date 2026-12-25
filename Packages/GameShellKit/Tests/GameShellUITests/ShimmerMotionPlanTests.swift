// ShimmerMotionPlanTests — #1131: the M7 shimmer plan as a pure value.

import Testing
@testable import GameShellUI

@Suite("ShimmerMotionPlan (#1131)")
struct ShimmerMotionPlanTests {

    @Test("default plan sweeps with the design period")
    func defaultPlanSweeps() {
        #expect(ShimmerMotionPlan.plan(reduceMotion: false).placeholder == .sweep(period: 1.2))
    }

    @Test("Reduce Motion plan is the static placeholder")
    func reduceMotionIsStatic() {
        #expect(ShimmerMotionPlan.plan(reduceMotion: true).placeholder == .staticPlaceholder)
    }

    @Test("design timing is pinned: 100 ms delay, 500 ms crossover, 1.2 s sweep")
    func designTimingPinned() {
        #expect(ShimmerMotionPlan.Timing.design.delay == .milliseconds(100))
        #expect(ShimmerMotionPlan.Timing.design.crossover == .milliseconds(500))
        #expect(ShimmerMotionPlan.Timing.design.sweepPeriod == 1.2)
    }

    @Test("a custom timing flows into the plan")
    func customTimingFlowsThrough() {
        let slow = ShimmerMotionPlan.Timing(delay: .seconds(1), crossover: .seconds(2), sweepPeriod: 9)
        #expect(ShimmerMotionPlan.plan(reduceMotion: false, timing: slow).placeholder == .sweep(period: 9))
        #expect(ShimmerMotionPlan.plan(reduceMotion: true, timing: slow).placeholder == .staticPlaceholder)
    }

    @Test("sweepProgress is elapsed mod period over period")
    func sweepProgressArithmetic() {
        #expect(ShimmerMotionPlan.sweepProgress(elapsed: 0, period: 2) == 0)
        #expect(ShimmerMotionPlan.sweepProgress(elapsed: 1, period: 2) == 0.5)
        #expect(ShimmerMotionPlan.sweepProgress(elapsed: 2, period: 2) == 0)
        #expect(ShimmerMotionPlan.sweepProgress(elapsed: 5, period: 2) == 0.5)
    }

    @Test("sweepProgress wraps negative elapsed forward and tolerates a bad period")
    func sweepProgressEdges() {
        #expect(ShimmerMotionPlan.sweepProgress(elapsed: -0.5, period: 2) == 0.75)
        #expect(ShimmerMotionPlan.sweepProgress(elapsed: 3, period: 0) == 0)
        #expect(ShimmerMotionPlan.sweepProgress(elapsed: 3, period: -1) == 0)
    }

    @Test("override wins over the system setting, nil falls through")
    func resolvedOverrideOrSystem() {
        #expect(ShimmerMotionPlan.effectiveReduceMotion(override: nil, system: true) == true)
        #expect(ShimmerMotionPlan.effectiveReduceMotion(override: nil, system: false) == false)
        #expect(ShimmerMotionPlan.effectiveReduceMotion(override: true, system: false) == true)
        #expect(ShimmerMotionPlan.effectiveReduceMotion(override: false, system: true) == false)
    }
}
