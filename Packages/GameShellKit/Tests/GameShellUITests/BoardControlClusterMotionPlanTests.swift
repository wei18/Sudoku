// BoardControlClusterMotionPlanTests — #1133: the M11 cluster entrance plan as
// a pure value, plus its environment seam's determinism-contract default.

import SwiftUI
import Testing
@testable import GameShellUI

@Suite("BoardControlClusterMotionPlan (#1133)")
struct BoardControlClusterMotionPlanTests {

    @Test("default plan fades in over 0.25 s")
    func defaultPlanFades() {
        #expect(BoardControlClusterMotionPlan.plan(reduceMotion: false).entrance == .fade(duration: 0.25))
    }

    @Test("Reduce Motion plan is the identical fade (§6 M11 reads 同)")
    func reduceMotionIsIdentical() {
        #expect(
            BoardControlClusterMotionPlan.plan(reduceMotion: true)
                == BoardControlClusterMotionPlan.plan(reduceMotion: false)
        )
    }

    @Test("design timing is pinned: 0.25 s fade")
    func designTimingPinned() {
        #expect(BoardControlClusterMotionPlan.Timing.design.fade == 0.25)
    }

    @Test("a custom timing flows into the plan under both settings")
    func customTimingFlowsThrough() {
        let slow = BoardControlClusterMotionPlan.Timing(fade: 3)
        #expect(BoardControlClusterMotionPlan.plan(reduceMotion: false, timing: slow).entrance == .fade(duration: 3))
        #expect(BoardControlClusterMotionPlan.plan(reduceMotion: true, timing: slow).entrance == .fade(duration: 3))
    }

    @Test("environment default is settled; an injected value reads back")
    func environmentDefaultIsSettled() {
        var values = EnvironmentValues()
        #expect(values.boardControlClusterEntrance == .settled)
        values.boardControlClusterEntrance = .live
        #expect(values.boardControlClusterEntrance == .live)
    }
}
