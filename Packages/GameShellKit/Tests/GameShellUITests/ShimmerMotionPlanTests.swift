// ShimmerMotionPlanTests — #1131: the M7 shimmer plan as a pure value.

import Testing
@testable import GameShellUI

@Suite("ShimmerMotionPlan (#1131)")
struct ShimmerMotionPlanTests {

    @Test("default plan sweeps one pass per M7 window")
    func defaultPlanSweeps() {
        #expect(ShimmerMotionPlan.plan(reduceMotion: false).placeholder == .sweep(period: 0.5, window: 0.5))
    }

    @Test("Reduce Motion plan is the static placeholder")
    func reduceMotionIsStatic() {
        #expect(ShimmerMotionPlan.plan(reduceMotion: true).placeholder == .staticPlaceholder)
    }

    @Test("design timing is pinned: 100 ms delay, 500 ms crossover, 0.5 s sweep")
    func designTimingPinned() {
        #expect(ShimmerMotionPlan.Timing.design.delay == .milliseconds(100))
        #expect(ShimmerMotionPlan.Timing.design.crossover == .milliseconds(500))
        #expect(ShimmerMotionPlan.Timing.design.sweepPeriod == 0.5)
        // One full pass fits the window exactly.
        #expect(ShimmerMotionPlan.Timing.design.sweepPeriod == ShimmerMotionPlan.Timing.design.crossover.seconds)
    }

    @Test("a custom timing flows into the plan")
    func customTimingFlowsThrough() {
        let slow = ShimmerMotionPlan.Timing(delay: .seconds(1), crossover: .seconds(2), sweepPeriod: 9)
        #expect(ShimmerMotionPlan.plan(reduceMotion: false, timing: slow).placeholder == .sweep(period: 9, window: 2))
        #expect(ShimmerMotionPlan.plan(reduceMotion: true, timing: slow).placeholder == .staticPlaceholder)
    }

    @Test("sweepProgress(sinceAppear:) maps time inside the window to a phase")
    func sweepProgressInsideWindow() {
        #expect(ShimmerMotionPlan.sweepProgress(sinceAppear: 0, period: 0.5, window: 0.5) == 0)
        #expect(ShimmerMotionPlan.sweepProgress(sinceAppear: 0.25, period: 0.5, window: 0.5) == 0.5)
        // A period shorter than the window repeats inside it.
        #expect(ShimmerMotionPlan.sweepProgress(sinceAppear: 1.5, period: 1, window: 4) == 0.5)
    }

    @Test("sweepProgress is nil at and after the window, before appearing, and for a bad period")
    func sweepProgressOutsideWindow() {
        #expect(ShimmerMotionPlan.sweepProgress(sinceAppear: 0.5, period: 0.5, window: 0.5) == nil)
        #expect(ShimmerMotionPlan.sweepProgress(sinceAppear: 9, period: 0.5, window: 0.5) == nil)
        #expect(ShimmerMotionPlan.sweepProgress(sinceAppear: -0.1, period: 0.5, window: 0.5) == nil)
        #expect(ShimmerMotionPlan.sweepProgress(sinceAppear: 0.1, period: 0, window: 0.5) == nil)
    }

    @Test("Duration.seconds converts whole and fractional seconds")
    func durationSeconds() {
        #expect(Duration.milliseconds(500).seconds == 0.5)
        #expect(Duration.seconds(2).seconds == 2)
    }
}
