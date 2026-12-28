import Testing
@testable import GameShellUI

@Suite("BoardZoomMotionPlan (#1132)")
struct BoardZoomMotionPlanTests {

    @Test("a live open with a source zooms from that source", arguments: [false, true])
    func liveSourceZooms(reduceMotion: Bool) {
        let plan = BoardZoomMotionPlan.plan(source: .daily("p1"), mode: .live, reduceMotion: reduceMotion)
        #expect(plan.form == .systemZoom(.daily("p1")))
    }

    @Test("no source keeps the plain cover", arguments: [false, true])
    func noSourceIsCover(reduceMotion: Bool) {
        let plan = BoardZoomMotionPlan.plan(source: nil, mode: .live, reduceMotion: reduceMotion)
        #expect(plan.form == .systemCover)
    }

    @Test("inert mode keeps the plain cover even with a source", arguments: [false, true])
    func inertIsCover(reduceMotion: Bool) {
        let plan = BoardZoomMotionPlan.plan(source: .practice("easy"), mode: .inert, reduceMotion: reduceMotion)
        #expect(plan.form == .systemCover)
    }

    @Test("a retired source still zooms, so the cover keeps its view identity")
    func retiredStaysZoom() {
        let plan = BoardZoomMotionPlan.plan(source: .retired, mode: .live, reduceMotion: false)
        #expect(plan.form == .systemZoom(.retired))
    }

    @Test(
        "no form allows interactive dismiss",
        arguments: [BoardZoomSourceID.daily("p1"), .practice("easy"), .retired, nil]
    )
    func neverInteractivelyDismissible(source: BoardZoomSourceID?) {
        for mode in [BoardZoomMode.inert, .live] {
            let plan = BoardZoomMotionPlan.plan(source: source, mode: mode, reduceMotion: false)
            #expect(!plan.allowsInteractiveDismiss)
        }
    }
}
