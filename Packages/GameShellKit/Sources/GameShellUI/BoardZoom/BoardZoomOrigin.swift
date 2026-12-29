// BoardZoomOrigin — #1132: tells the app root which card a board open came
// from, without threading an argument through every hub view model.

/// The source is set only while the tap's synchronous action runs. That scope
/// is the point: a stale value can never reach a later resume-pill or
/// deep-link open.
@MainActor
public final class BoardZoomOrigin {
    public private(set) var current: BoardZoomSourceID?

    public init() {}

    public func open(from source: BoardZoomSourceID, _ action: () -> Void) {
        current = source
        defer { current = nil }
        action()
    }
}

/// What hub views call. Without an origin (macOS, previews, snapshots) it just
/// runs the action.
///
/// Only for taps that push a BOARD: on iOS the root presents whatever is pushed
/// inside `action` as the board cover. `GameRoot` injects an origin on iOS only.
public struct BoardZoomOpener: Sendable {
    private let origin: BoardZoomOrigin?

    public init(origin: BoardZoomOrigin? = nil) {
        self.origin = origin
    }

    /// `action` must push the board before it returns: see `BoardZoomOrigin`.
    @MainActor
    public func callAsFunction(from source: BoardZoomSourceID, _ action: () -> Void) {
        guard let origin else { return action() }
        origin.open(from: source, action)
    }
}
