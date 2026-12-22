// UITestMacCaptureWindowTests — #1054 R1 phase 1 capture-window launch hook.
//
// The hook is DEBUG-only, so this suite is too.

#if DEBUG

import CoreGraphics
import Testing
@testable import GameAppKit

@Suite("UITestMacCaptureWindow.mode (#1054)")
struct UITestMacCaptureWindowModeTests {

    @Test func absentFlagMeansNoCaptureMode() {
        #expect(UITestMacCaptureWindow.mode(in: ["App", "-uitest-route", "board:showcase"]) == nil)
    }

    @Test func parsesOffscreen() {
        #expect(
            UITestMacCaptureWindow.mode(in: ["App", "-uitest-mac-capture-window", "offscreen"]) == .offscreen
        )
    }

    @Test func parsesOnscreen() {
        #expect(
            UITestMacCaptureWindow.mode(in: ["App", "-uitest-mac-capture-window", "onscreen"]) == .onscreen
        )
    }

    /// A typo must not silently fall back to a mode that orders the window on
    /// screen: an unknown value disables the hook entirely.
    @Test func unknownValueMeansNoCaptureMode() {
        #expect(UITestMacCaptureWindow.mode(in: ["App", "-uitest-mac-capture-window", "offscren"]) == nil)
    }

    @Test func flagWithoutValueMeansNoCaptureMode() {
        #expect(UITestMacCaptureWindow.mode(in: ["App", "-uitest-mac-capture-window"]) == nil)
    }
}

@Suite("UITestMacCaptureWindow.offscreenOrigin (#1054)")
struct UITestMacCaptureWindowOriginTests {

    private let size = CGSize(width: 1440, height: 928)

    @Test func windowFrameIntersectsNoScreen() {
        let screens = [
            CGRect(x: 0, y: 0, width: 1512, height: 982),
            CGRect(x: -2560, y: 200, width: 2560, height: 1440),
            CGRect(x: 1512, y: -400, width: 1920, height: 1080),
        ]
        let origin = UITestMacCaptureWindow.offscreenOrigin(screenFrames: screens, windowSize: size)
        let frame = CGRect(origin: origin, size: size)
        for screen in screens {
            #expect(!frame.intersects(screen), "window \(frame) overlaps screen \(screen)")
        }
    }

    @Test func flagMatchesTheSharedConstant() {
        #expect(UITestLaunchArg.macCaptureWindow == "-uitest-mac-capture-window")
    }
}

#endif
