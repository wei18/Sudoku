import Testing
@testable import GameShellUI

@Suite("BoardZoomOrigin (#1132)")
@MainActor
struct BoardZoomOriginTests {

    @Test("the source is current only while the open runs")
    func currentIsScopedToTheCall() {
        let origin = BoardZoomOrigin()
        var seen: BoardZoomSourceID?

        BoardZoomOpener(origin: origin)(from: .daily("p1")) { seen = origin.current }

        #expect(seen == .daily("p1"))
        #expect(origin.current == nil)
    }

    @Test("an opener with no origin still runs the action")
    func noOriginRunsAction() {
        var ran = false

        BoardZoomOpener()(from: .practice("easy")) { ran = true }

        #expect(ran)
    }
}
