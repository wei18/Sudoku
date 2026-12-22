// UITestMacCaptureWindow — DEBUG-only macOS window setup for the
// ScreenCaptureKit glass probe (#1054 R1 phase 1).
//
// The probe captures the app window with `SCContentFilter(desktopIndependentWindow:)`
// while the app runs in the background, so nothing is ever ordered front on
// this shared machine. Two things would otherwise void that measurement:
//
// - A window that is not key renders its inactive look (Apple documents this
//   for `EnvironmentValues.appearsActive`). A background-launched app never
//   has a key window, so the hook forces `appearsActive = true`.
// - A background window can still sit on screen above another session's
//   windows. `offscreen` moves it past every screen; WWDC22 10155 documents
//   that ScreenCaptureKit still captures the full content of an off-screen
//   window.
//
// Both modes also pin the content size, so the probe capture and the owner's
// manual reference screenshot (`onscreen`) have the same pixel size and can be
// compared pixel for pixel.
//
// Nothing here calls `orderFront`, `makeKey` or `NSApp.activate`. The whole
// file is `#if DEBUG`, and its only call site (`universalRootModifiers`) is
// `#if DEBUG && os(macOS)`, so Release binaries carry none of it.

#if DEBUG

internal import CoreGraphics
internal import Foundation

enum UITestMacCaptureWindow {
    enum Mode: String, Sendable, Equatable {
        case offscreen
        case onscreen
    }

    /// Content size in points: 2880 × 1800 px at 2x, the App Store Connect
    /// preferred Mac screenshot size.
    static let contentSize = CGSize(width: 1440, height: 900)

    /// Gap between the window and the union of all screens in `offscreen` mode.
    static let offscreenGap: CGFloat = 1000

    /// How many times the window frame is re-asserted after AppKit or SwiftUI
    /// moves it (window ordering, state restoration). A bound, so a system that
    /// keeps constraining the frame cannot loop forever.
    static let maxPlacements = 8

    static func mode(in arguments: [String]) -> Mode? {
        guard let index = arguments.firstIndex(of: UITestLaunchArg.macCaptureWindow),
              index + 1 < arguments.count else { return nil }
        return Mode(rawValue: arguments[index + 1])
    }

    /// An origin that puts a window of `windowSize` beyond the top-right corner
    /// of the union of `screenFrames`, so it intersects no screen.
    static func offscreenOrigin(screenFrames: [CGRect], windowSize: CGSize) -> CGPoint {
        let union = screenFrames.reduce(CGRect.null) { $0.union($1) }
        let bounds = union.isNull ? CGRect.zero : union
        return CGPoint(x: bounds.maxX + offscreenGap, y: bounds.maxY + offscreenGap)
    }
}

#if os(macOS)

internal import AppKit
internal import SwiftUI

extension View {
    /// Applies the capture-window setup when `-uitest-mac-capture-window` is
    /// present; a transparent no-op otherwise.
    @MainActor
    func uitestMacCaptureWindow() -> some View {
        modifier(
            UITestMacCaptureWindowModifier(
                mode: UITestMacCaptureWindow.mode(in: ProcessInfo.processInfo.arguments)
            )
        )
    }
}

private struct UITestMacCaptureWindowModifier: ViewModifier {
    let mode: UITestMacCaptureWindow.Mode?

    func body(content: Content) -> some View {
        if let mode {
            content
                .environment(\.appearsActive, true)
                .background(UITestCaptureWindowPlacer(mode: mode))
        } else {
            content
        }
    }
}

private struct UITestCaptureWindowPlacer: NSViewRepresentable {
    let mode: UITestMacCaptureWindow.Mode

    func makeNSView(context: Context) -> UITestCaptureWindowPlacerView {
        UITestCaptureWindowPlacerView(mode: mode)
    }

    func updateNSView(_ nsView: UITestCaptureWindowPlacerView, context: Context) {}
}

private final class UITestCaptureWindowPlacerView: NSView {
    private let mode: UITestMacCaptureWindow.Mode
    private var observers: [any NSObjectProtocol] = []
    private var placements = 0

    init(mode: UITestMacCaptureWindow.Mode) {
        self.mode = mode
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
        guard let window else { return }
        // A restored off-screen frame must not leak into a later normal launch.
        window.isRestorable = false
        place(window)
        let names: [Notification.Name] = [
            NSWindow.didMoveNotification,
            NSWindow.didResizeNotification,
            NSWindow.didChangeScreenNotification,
        ]
        for name in names {
            observers.append(
                NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.replace() }
                }
            )
        }
    }

    private func replace() {
        guard let window else { return }
        place(window)
    }

    private func place(_ window: NSWindow) {
        let contentRect = NSRect(origin: .zero, size: UITestMacCaptureWindow.contentSize)
        let frameSize = window.frameRect(forContentRect: contentRect).size
        let origin: CGPoint
        switch mode {
        case .offscreen:
            origin = UITestMacCaptureWindow.offscreenOrigin(
                screenFrames: NSScreen.screens.map(\.frame),
                windowSize: frameSize
            )
        case .onscreen:
            let visible = window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
            origin = CGPoint(x: visible.midX - frameSize.width / 2, y: visible.midY - frameSize.height / 2)
        }
        let target = NSRect(origin: origin, size: frameSize)
        guard window.frame != target, placements < UITestMacCaptureWindow.maxPlacements else { return }
        placements += 1
        window.setFrame(target, display: false)
    }
}

#endif

#endif
