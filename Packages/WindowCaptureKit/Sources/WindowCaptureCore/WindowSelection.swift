// WindowSelection — picks the app's main window out of the shareable-content
// list, so the ScreenCaptureKit side stays a thin adapter.

public import CoreGraphics

/// The fields of an `SCWindow` the selection needs, as a plain value.
public struct WindowInfo: Equatable, Sendable {
    public let id: UInt32
    public let pid: Int32
    public let frame: CGRect
    public let layer: Int

    public init(id: UInt32, pid: Int32, frame: CGRect, layer: Int) {
        self.id = id
        self.pid = pid
        self.frame = frame
        self.layer = layer
    }
}

public enum WindowSelection {
    /// Smallest side, in points, of a window that counts as the app window.
    /// Status items and helper windows are smaller.
    static let minimumSide: CGFloat = 200

    /// The largest normal-layer window owned by `pid`; ties go to the lowest id.
    public static func appWindow(pid: Int32, in windows: [WindowInfo]) throws(WindowSelectionError) -> WindowInfo {
        let owned = windows.filter { $0.pid == pid }
        let candidates = owned.filter {
            $0.layer == 0 && $0.frame.width >= minimumSide && $0.frame.height >= minimumSide
        }
        let best = candidates.min { lhs, rhs in
            let lhsArea = lhs.frame.width * lhs.frame.height
            let rhsArea = rhs.frame.width * rhs.frame.height
            return lhsArea != rhsArea ? lhsArea > rhsArea : lhs.id < rhs.id
        }
        guard let best else { throw .noWindow(pid: pid, windowsOfPid: owned.count) }
        return best
    }
}

public enum WindowSelectionError: Error, Equatable, Sendable, CustomStringConvertible {
    case noWindow(pid: Int32, windowsOfPid: Int)

    public var description: String {
        switch self {
        case .noWindow(let pid, let count):
            "no normal-layer window of at least \(Int(WindowSelection.minimumSide)) pt per side for pid \(pid) "
                + "(\(count) window(s) owned by that pid). Is the app running and past launch?"
        }
    }
}
