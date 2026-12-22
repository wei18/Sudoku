// ScreenCapture — the only file that talks to ScreenCaptureKit. Callers must
// have checked consent with `CGPreflightScreenCaptureAccess()` first: an
// `SCShareableContent` call without consent puts up the system prompt.

internal import CoreGraphics
@preconcurrency internal import ScreenCaptureKit
internal import WindowCaptureCore

struct CaptureTarget: @unchecked Sendable {
    let window: SCWindow
    let filter: SCContentFilter

    var summary: String {
        let frame = window.frame
        return "window \(window.windowID) of pid \(window.owningApplication?.processID ?? -1) "
            + "(\(window.owningApplication?.bundleIdentifier ?? "?")): "
            + "frame (\(Int(frame.minX)),\(Int(frame.minY))) \(Int(frame.width))x\(Int(frame.height)) pt, "
            + "isOnScreen=\(window.isOnScreen), isActive=\(window.isActive), "
            + "pointPixelScale=\(filter.pointPixelScale)"
    }
}

enum ScreenCapture {
    static func window(ofPid pid: Int32) async throws -> CaptureTarget {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        let infos = content.windows.map {
            WindowInfo(
                id: $0.windowID,
                pid: $0.owningApplication?.processID ?? -1,
                frame: $0.frame,
                layer: $0.windowLayer
            )
        }
        let chosen = try WindowSelection.appWindow(pid: pid, in: infos)
        guard let window = content.windows.first(where: { $0.windowID == chosen.id }) else {
            throw WindowSelectionError.noWindow(pid: pid, windowsOfPid: 0)
        }
        return CaptureTarget(window: window, filter: SCContentFilter(desktopIndependentWindow: window))
    }

    /// One screenshot of the window at its native pixel scale, without the
    /// window shadow or the cursor.
    static func screenshot(of target: CaptureTarget) async throws -> CGImage {
        let scale = CGFloat(target.filter.pointPixelScale)
        let config = SCStreamConfiguration()
        config.width = Int((target.filter.contentRect.width * scale).rounded())
        config.height = Int((target.filter.contentRect.height * scale).rounded())
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        config.captureResolution = .best
        return try await SCScreenshotManager.captureImage(contentFilter: target.filter, configuration: config)
    }
}
