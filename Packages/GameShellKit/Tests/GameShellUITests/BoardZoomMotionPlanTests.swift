import Testing
@testable import GameShellUI

@Suite("BoardZoomMotionPlan (#1132)")
struct BoardZoomMotionPlanTests {

    @Test("a live open with a source zooms from that source", arguments: [false, true])
    func liveSourceZooms(reduceMotion: Bool) {
        let plan = BoardZoomMotionPlan.plan(source: .daily("p1"), mode: .live, reduceMotion: reduceMotion)
        #expect(plan == .systemZoom(.daily("p1")))
    }

    @Test("no source keeps the plain cover", arguments: [false, true])
    func noSourceIsCover(reduceMotion: Bool) {
        let plan = BoardZoomMotionPlan.plan(source: nil, mode: .live, reduceMotion: reduceMotion)
        #expect(plan == .systemCover)
    }

    @Test("inert mode keeps the plain cover even with a source", arguments: [false, true])
    func inertIsCover(reduceMotion: Bool) {
        let plan = BoardZoomMotionPlan.plan(source: .practice("easy"), mode: .inert, reduceMotion: reduceMotion)
        #expect(plan == .systemCover)
    }
}
