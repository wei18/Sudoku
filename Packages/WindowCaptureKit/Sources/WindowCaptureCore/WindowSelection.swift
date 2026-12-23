// WindowSelection — picks the app's main window out of the shareable-content
// list, so the ScreenCaptureKit side stays a thin adapter.

public import CoreGraphics

/// The fields of an `SCWindow` the selection needs, as a plain value.
public struct WindowInfo: Equatable, Sendable {
    public let id: UInt32
    public let pid: Int32
    public let frame: CGRect
    public let layer: Int
    public let bundleIdentifier: String?

    public init(id: UInt32, pid: Int32, frame: CGRect, layer: Int, bundleIdentifier: String?) {
        self.id = id
        self.pid = pid
        self.frame = frame
        self.layer = layer
        self.bundleIdentifier = bundleIdentifier
    }
}

public enum WindowSelection {
    /// Smallest side, in points, of a window that counts as the app window.
    /// Status items and helper windows are smaller.
    static let minimumSide: CGFloat = 200

    /// The only apps the tool captures. Once the owner grants Screen Recording,
    /// any local process could run the bundle; this keeps it from writing other
    /// apps' windows (a browser, a password manager) to disk. Compiled in on
    /// purpose, never read from input; add a new game here and in
    /// `app_bundle_for` (`mise-tasks/lib/sim-app.sh`).
    public static let allowedBundleIdentifiers: Set<String> = ["com.wei18.sudoku", "com.wei18.minesweeper"]

    /// Index in `windows` of the largest normal-layer window owned by `pid`;
    /// ties go to the lowest window id.
    public static func appWindowIndex(pid: Int32, in windows: [WindowInfo]) throws(WindowSelectionError) -> Int {
        let owned = windows.indices.filter { windows[$0].pid == pid }
        let candidates = owned.filter {
            let window = windows[$0]
            return window.layer == 0 && window.frame.width >= minimumSide && window.frame.height >= minimumSide
        }
        let best = candidates.min { lhs, rhs in
            let lhsArea = windows[lhs].frame.width * windows[lhs].frame.height
            let rhsArea = windows[rhs].frame.width * windows[rhs].frame.height
            return lhsArea != rhsArea ? lhsArea > rhsArea : windows[lhs].id < windows[rhs].id
        }
        guard let best else { throw .noWindow(pid: pid, windowsOfPid: owned.count) }
        let bundle = windows[best].bundleIdentifier
        guard let bundle, allowedBundleIdentifiers.contains(bundle) else {
            throw .notAllowed(pid: pid, bundleIdentifier: bundle ?? "unknown")
        }
        return best
    }
}

public enum WindowSelectionError: Error, Equatable, Sendable, CustomStringConvertible {
    case noWindow(pid: Int32, windowsOfPid: Int)
    case notAllowed(pid: Int32, bundleIdentifier: String)

    public var description: String {
        switch self {
        case .noWindow(let pid, let count):
            "no normal-layer window of at least \(Int(WindowSelection.minimumSide)) pt per side for pid \(pid) "
                + "(\(count) window(s) owned by that pid). Is the app running and past launch?"
        case .notAllowed(let pid, let bundle):
            "pid \(pid) belongs to \(bundle); this tool only captures "
                + WindowSelection.allowedBundleIdentifiers.sorted().joined(separator: " and ")
        }
    }
}
