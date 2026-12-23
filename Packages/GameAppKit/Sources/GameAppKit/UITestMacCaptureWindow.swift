// UITestMacCaptureWindow — DEBUG-only macOS window setup for the
// ScreenCaptureKit glass probe (#1054 R1 phase 1, `mise run probe:mac_glass`).
//
// The probe captures the app window with `SCContentFilter(desktopIndependentWindow:)`
// while the app runs in the background, so nothing is ever ordered front on
// this shared machine. The hook does three things:
//
// - Forces `appearsActive = true`. A background-launched app never has a key
//   window, and Apple documents that views in a non-key window should render
//   their inactive look (`EnvironmentValues.appearsActive`). Limit: this
//   reaches SwiftUI views only. AppKit-drawn chrome (title bar, toolbar)
//   follows the window's real key state, which stays inactive. The probe
//   therefore compares the capture against a reference taken in the same
//   background state, and separately against an active reference.
// - In `offscreen` mode, moves the window past every screen. WWDC22 10155
//   documents that ScreenCaptureKit still captures an off-screen window.
//   SwiftUI orders the window in before this view is attached, so it is
//   visible (not key, not active) for a moment at launch before it moves.
// - Pins the content size, so the capture and the owner's manual reference
//   (`onscreen` mode) have the same pixel size.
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

    /// How many frame changes the hook makes after AppKit or SwiftUI moves the
    /// window (ordering, restoration). A bound, so a system that keeps
    /// constraining the frame cannot loop forever; exhausting it is logged.
    static let maxPlacements = 8

    static func mode(in arguments: [String]) -> Mode? {
        UITestLaunchArg.value(after: UITestLaunchArg.macCaptureWindow, in: arguments)
            .flatMap(Mode.init(rawValue:))
    }

    /// An origin to the right of the union of `screenFrames`, so a window
    /// there intersects no screen whatever its size. The y stays inside the
    /// union's vertical range: AppKit's frame constraining works on keeping the
    /// title bar below the menu bar, so a window above the screens invites it
    /// to pull the window back.
    static func offscreenOrigin(screenFrames: [CGRect]) -> CGPoint {
        let union = screenFrames.reduce(CGRect.null) { $0.union($1) }
        let bounds = union.isNull ? CGRect.zero : union
        return CGPoint(x: bounds.maxX + offscreenGap, y: bounds.minY)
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

    isolated deinit {
        removeObservers()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        removeObservers()
        guard let window else { return }
        // Keep the probe's frame out of the app's saved state, so a later
        // normal launch does not open off screen. `mac_glass` also launches
        // with `-ApplePersistenceIgnoreState YES`.
        window.isRestorable = false
        window.setFrameAutosaveName("")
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

    private func removeObservers() {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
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
            origin = UITestMacCaptureWindow.offscreenOrigin(screenFrames: NSScreen.screens.map(\.frame))
        case .onscreen:
            let visible = window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
            origin = CGPoint(x: visible.midX - frameSize.width / 2, y: visible.midY - frameSize.height / 2)
        }
        let target = NSRect(origin: origin, size: frameSize)
        guard window.frame != target else { return }
        guard placements < UITestMacCaptureWindow.maxPlacements else {
            NSLog("uitest-mac-capture-window: placement budget exhausted; window frame %@ is not the target %@",
                  NSStringFromRect(window.frame), NSStringFromRect(target))
            return
        }
        placements += 1
        window.setFrame(target, display: false)
    }
}

#endif

#endif
