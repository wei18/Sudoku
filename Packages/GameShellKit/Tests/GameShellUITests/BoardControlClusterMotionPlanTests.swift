// BoardControlClusterMotionPlanTests — #1133: the M11 cluster entrance plan as
// a pure value, and its environment seam's determinism-contract default.

import SwiftUI
import Testing
@testable import GameShellUI

@Suite("BoardControlClusterMotionPlan (#1133)")
struct BoardControlClusterMotionPlanTests {

    @Test("default plan fades in over 0.25 s")
    func defaultPlanFades() {
        #expect(BoardControlClusterMotionPlan.plan(reduceMotion: false).fadeDuration == 0.25)
    }

    @Test("Reduce Motion plan is the identical fade (§6 M11 reads 同)")
    func reduceMotionIsIdentical() {
        #expect(
            BoardControlClusterMotionPlan.plan(reduceMotion: true)
                == BoardControlClusterMotionPlan.plan(reduceMotion: false)
        )
    }
}

@Suite("BoardControlClusterEntranceMode environment seam (#1133)")
struct BoardControlClusterEntranceModeTests {

    @Test("default is settled; an injected value reads back")
    func defaultIsSettled() {
        var values = EnvironmentValues()
        #expect(values.boardControlClusterEntranceMode == .settled)
        values.boardControlClusterEntranceMode = .live
        #expect(values.boardControlClusterEntranceMode == .live)
    }
}
