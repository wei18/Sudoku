// UITestMacCaptureWindowTests — #1054 R1 phase 1 capture-window launch hook.
//
// The hook is DEBUG-only, so this suite is too.

#if DEBUG

import CoreGraphics
import Testing
@testable import GameAppKit

@Suite("UITestMacCaptureWindow.mode (#1054)")
struct UITestMacCaptureWindowModeTests {
    private let flag = UITestLaunchArg.macCaptureWindow

    @Test func absentFlagMeansNoCaptureMode() {
        #expect(UITestMacCaptureWindow.mode(in: ["App", "-uitest-route", "board:showcase"]) == nil)
    }

    @Test func parsesOffscreen() {
        #expect(UITestMacCaptureWindow.mode(in: ["App", flag, "offscreen"]) == .offscreen)
    }

    @Test func parsesOnscreen() {
        #expect(UITestMacCaptureWindow.mode(in: ["App", flag, "onscreen"]) == .onscreen)
    }

    /// A typo must not silently fall back to a mode that leaves the window on
    /// screen: an unknown value disables the hook entirely.
    @Test func unknownValueMeansNoCaptureMode() {
        #expect(UITestMacCaptureWindow.mode(in: ["App", flag, "offscren"]) == nil)
    }

    @Test func flagWithoutValueMeansNoCaptureMode() {
        #expect(UITestMacCaptureWindow.mode(in: ["App", flag]) == nil)
    }

    @Test func anotherFlagIsNotAValue() {
        #expect(UITestMacCaptureWindow.mode(in: ["App", flag, "-uitest-route", "board:showcase"]) == nil)
    }

    @Test func firstOccurrenceWins() {
        #expect(UITestMacCaptureWindow.mode(in: [flag, "onscreen", flag, "offscreen"]) == .onscreen)
    }
}

@Suite("UITestMacCaptureWindow.offscreenOrigin (#1054)")
struct UITestMacCaptureWindowOriginTests {

    /// Larger than any window the hook places (1440 × 900 pt content plus chrome).
    private let windowSize = CGSize(width: 4000, height: 3000)

    @Test(arguments: [
        [CGRect(x: 0, y: 0, width: 1512, height: 982)],
        [
            CGRect(x: 0, y: 0, width: 1512, height: 982),
            CGRect(x: -2560, y: 200, width: 2560, height: 1440),
            CGRect(x: 1512, y: -400, width: 1920, height: 1080),
        ],
        [CGRect(x: -3000, y: -2000, width: 1920, height: 1080)],
        [],
    ])
    func windowFrameIntersectsNoScreen(screens: [CGRect]) {
        let origin = UITestMacCaptureWindow.offscreenOrigin(screenFrames: screens)
        let frame = CGRect(origin: origin, size: windowSize)
        for screen in screens {
            #expect(!frame.intersects(screen), "window \(frame) overlaps screen \(screen)")
        }
    }
}

#endif
