import CoreGraphics
import Testing
@testable import WindowCaptureCore

@Suite("DisplayGeometry.overlapsAnyDisplay")
struct DisplayGeometryTests {
    private let displays = [
        CGRect(x: 0, y: 0, width: 1512, height: 982),
        CGRect(x: -2560, y: -200, width: 2560, height: 1440),
    ]

    @Test func windowRightOfEveryDisplayIsOffScreen() {
        let frame = CGRect(x: 2512, y: -200, width: 1440, height: 928)
        #expect(!DisplayGeometry.overlapsAnyDisplay(frame, displayBounds: displays))
    }

    @Test func windowOnASecondaryDisplayIsOnScreen() {
        let frame = CGRect(x: -1500, y: 100, width: 1440, height: 928)
        #expect(DisplayGeometry.overlapsAnyDisplay(frame, displayBounds: displays))
    }

    @Test func windowTouchingAnEdgeOnlyIsOffScreen() {
        let frame = CGRect(x: 1512, y: 0, width: 1440, height: 928)
        #expect(!DisplayGeometry.overlapsAnyDisplay(frame, displayBounds: displays))
    }

    @Test func noDisplaysMeansOffScreen() {
        #expect(!DisplayGeometry.overlapsAnyDisplay(CGRect(x: 0, y: 0, width: 10, height: 10), displayBounds: []))
    }
}
