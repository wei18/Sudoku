// Behavior pins for the two helpers this package ships: the offscreen test
// window factory (#1103) and the rendered-preference probe (#1121).

#if canImport(AppKit)
import AppKit
import GameTestSupportKit
import SwiftUI
import Testing

@MainActor
@Suite("makeOffscreenTestWindow")
struct OffscreenTestWindowTests {
    @Test("window is not released on close, so close() cannot over-release it")
    func notReleasedWhenClosed() {
        let window = makeOffscreenTestWindow(size: CGSize(width: 120, height: 80))
        #expect(window.isReleasedWhenClosed == false)
        // Closing a release-when-closed window would crash the test runner
        // (#1103) before the failed expectation above is reported.
        if !window.isReleasedWhenClosed {
            window.close()
        }
    }

    @Test("content rect has the requested size and the window is never shown")
    func sizeAndVisibility() {
        let window = makeOffscreenTestWindow(size: CGSize(width: 120, height: 80))
        #expect(window.contentRect(forFrameRect: window.frame).size == CGSize(width: 120, height: 80))
        #expect(window.isVisible == false)
        #expect(window.isKeyWindow == false)
        window.close()
    }

    @Test("appearance is applied only when given")
    func appearance() {
        let plain = makeOffscreenTestWindow(size: CGSize(width: 10, height: 10))
        #expect(plain.appearance == nil)
        plain.close()

        let dark = makeOffscreenTestWindow(
            size: CGSize(width: 10, height: 10),
            appearance: NSAppearance(named: .darkAqua)
        )
        #expect(dark.appearance?.name == .darkAqua)
        dark.close()
    }
}

private struct ProbeWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = -1
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

@MainActor
@Suite("renderedPreference")
struct RenderedPreferenceTests {
    @Test("returns the value the view publishes from its laid-out geometry")
    func publishedGeometry() {
        let view = GeometryReader { proxy in
            Color.clear.preference(key: ProbeWidthKey.self, value: proxy.size.width)
        }
        let value = renderedPreference(ProbeWidthKey.self, of: view, size: CGSize(width: 240, height: 100))
        #expect(value == 240)
    }

    @Test("returns the key's default when nothing publishes")
    func defaultWhenUnpublished() {
        let value = renderedPreference(ProbeWidthKey.self, of: Color.clear, size: CGSize(width: 50, height: 50))
        #expect(value == ProbeWidthKey.defaultValue)
    }
}
#endif
