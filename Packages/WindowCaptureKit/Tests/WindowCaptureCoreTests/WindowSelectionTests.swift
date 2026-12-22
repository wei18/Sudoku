import CoreGraphics
import Testing
@testable import WindowCaptureCore

@Suite("WindowSelection.appWindowIndex")
struct WindowSelectionTests {

    private func window(
        _ id: UInt32,
        pid: Int32 = 100,
        size: CGSize = CGSize(width: 1440, height: 928),
        layer: Int = 0,
        bundle: String? = "com.wei18.sudoku"
    ) -> WindowInfo {
        WindowInfo(id: id, pid: pid, frame: CGRect(origin: .zero, size: size), layer: layer, bundleIdentifier: bundle)
    }

    @Test func picksTheLargestNormalLayerWindowOfThePid() throws {
        let windows = [
            window(1, size: CGSize(width: 400, height: 300)),
            window(2),
            window(3, pid: 999, size: CGSize(width: 3000, height: 2000)),
            window(4, size: CGSize(width: 3000, height: 2000), layer: 25),
        ]
        #expect(try WindowSelection.appWindowIndex(pid: 100, in: windows) == 1)
    }

    @Test func acceptsAWindowExactlyAtTheMinimumSide() throws {
        let windows = [window(1, size: CGSize(width: 200, height: 200))]
        #expect(try WindowSelection.appWindowIndex(pid: 100, in: windows) == 0)
    }

    @Test func ignoresWindowsBelowTheMinimumSide() {
        let windows = [window(1, size: CGSize(width: 199, height: 900))]
        #expect(throws: WindowSelectionError.noWindow(pid: 100, windowsOfPid: 1)) {
            try WindowSelection.appWindowIndex(pid: 100, in: windows)
        }
    }

    @Test func reportsWhenThePidHasNoWindowsAtAll() {
        #expect(throws: WindowSelectionError.noWindow(pid: 100, windowsOfPid: 0)) {
            try WindowSelection.appWindowIndex(pid: 100, in: [window(1, pid: 5)])
        }
    }

    @Test func tieBreaksOnTheLowestWindowID() throws {
        #expect(try WindowSelection.appWindowIndex(pid: 100, in: [window(9), window(4)]) == 1)
    }

    @Test func acceptsMinesweeper() throws {
        #expect(try WindowSelection.appWindowIndex(pid: 100, in: [window(1, bundle: "com.wei18.minesweeper")]) == 0)
    }

    @Test(arguments: ["com.apple.Safari", nil] as [String?])
    func refusesAnyOtherApp(bundle: String?) {
        #expect(throws: WindowSelectionError.notAllowed(pid: 100, bundleIdentifier: bundle ?? "unknown")) {
            try WindowSelection.appWindowIndex(pid: 100, in: [window(1, bundle: bundle)])
        }
    }
}
