// ScreenCapture — the only file that talks to ScreenCaptureKit. Callers must
// have checked consent with `CGPreflightScreenCaptureAccess()` first: an
// `SCShareableContent` call without consent puts up the system prompt.

internal import CoreGraphics
internal import CoreVideo
@preconcurrency internal import ScreenCaptureKit
internal import WindowCaptureCore

struct CaptureTarget {
    let window: SCWindow
    let filter: SCContentFilter

    /// Whether the window overlaps any active display, by geometry.
    var overlapsDisplay: Bool {
        var count: UInt32 = 0
        _ = CGGetActiveDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        _ = CGGetActiveDisplayList(count, &ids, &count)
        return DisplayGeometry.overlapsAnyDisplay(window.frame, displayBounds: ids.map(CGDisplayBounds))
    }

    /// `overlapsDisplay=false` is what the probe expects. `isOnScreen` only
    /// says the window is ordered in; `isActive` reports whether the window
    /// server considers it active.
    var summary: String {
        let frame = window.frame
        return "window \(window.windowID) of pid \(window.owningApplication?.processID ?? -1) "
            + "(\(window.owningApplication?.bundleIdentifier ?? "?")): "
            + "frame (\(Int(frame.minX)),\(Int(frame.minY))) \(Int(frame.width))x\(Int(frame.height)) pt, "
            + "overlapsDisplay=\(overlapsDisplay), isOnScreen=\(window.isOnScreen), isActive=\(window.isActive), "
            + "pointPixelScale=\(filter.pointPixelScale)"
    }
}

enum ScreenCapture {
    static func window(ofPid pid: Int32) async throws -> CaptureTarget {
        let windows = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false).windows
        let infos = windows.map {
            WindowInfo(
                id: $0.windowID,
                pid: $0.owningApplication?.processID ?? -1,
                frame: $0.frame,
                layer: $0.windowLayer,
                bundleIdentifier: $0.owningApplication?.bundleIdentifier
            )
        }
        let window = windows[try WindowSelection.appWindowIndex(pid: pid, in: infos)]
        return CaptureTarget(window: window, filter: SCContentFilter(desktopIndependentWindow: window))
    }

    /// One screenshot of the window at its native pixel scale, in Display P3
    /// (the space a manual macOS screenshot uses), without the window shadow
    /// or the cursor.
    static func screenshot(of target: CaptureTarget) async throws -> CGImage {
        let scale = CGFloat(target.filter.pointPixelScale)
        let config = SCStreamConfiguration()
        config.width = Int((target.filter.contentRect.width * scale).rounded())
        config.height = Int((target.filter.contentRect.height * scale).rounded())
        config.scalesToFit = false
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.colorSpaceName = CGColorSpace.displayP3
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        config.captureResolution = .best
        return try await SCScreenshotManager.captureImage(contentFilter: target.filter, configuration: config)
    }
}
