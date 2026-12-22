import CoreGraphics
import Testing
@testable import WindowCaptureCore

@Suite("WindowSelection.appWindow")
struct WindowSelectionTests {

    private func window(
        _ id: UInt32,
        pid: Int32 = 100,
        size: CGSize = CGSize(width: 1440, height: 928),
        layer: Int = 0
    ) -> WindowInfo {
        WindowInfo(id: id, pid: pid, frame: CGRect(origin: .zero, size: size), layer: layer)
    }

    @Test func picksTheLargestNormalLayerWindowOfThePid() throws {
        let windows = [
            window(1, size: CGSize(width: 400, height: 300)),
            window(2),
            window(3, pid: 999, size: CGSize(width: 3000, height: 2000)),
            window(4, size: CGSize(width: 3000, height: 2000), layer: 25),
        ]
        #expect(try WindowSelection.appWindow(pid: 100, in: windows).id == 2)
    }

    @Test func ignoresTinyHelperWindows() {
        let windows = [window(1, size: CGSize(width: 1, height: 1))]
        #expect(throws: WindowSelectionError.noWindow(pid: 100, windowsOfPid: 1)) {
            try WindowSelection.appWindow(pid: 100, in: windows)
        }
    }

    @Test func reportsWhenThePidHasNoWindowsAtAll() {
        #expect(throws: WindowSelectionError.noWindow(pid: 100, windowsOfPid: 0)) {
            try WindowSelection.appWindow(pid: 100, in: [window(1, pid: 5)])
        }
    }

    @Test func tieBreaksOnTheLowestWindowID() throws {
        #expect(try WindowSelection.appWindow(pid: 100, in: [window(9), window(4)]).id == 4)
    }
}
