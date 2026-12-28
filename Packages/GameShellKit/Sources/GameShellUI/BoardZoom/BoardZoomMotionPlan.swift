// BoardZoomMotionPlan — #1132: how a board cover presents (design.md §6 M9),
// as a pure value shared by Sudoku and Minesweeper.
//
// Reduce Motion does not change the form: the system already degrades a zoom
// to a full-screen crossfade, so a crossfade of our own would double it.
//
// No duration constant: no public API sets the zoom's duration.

public struct BoardZoomMotionPlan: Sendable, Equatable {
    public enum Form: Sendable, Equatable {
        case systemCover
        case systemZoom(BoardZoomSourceID)
    }

    public var form: Form

    /// Always `false`: the zoom transition adds swipe-to-dismiss, which would
    /// close a running game around the pause / leave flow.
    public var allowsInteractiveDismiss: Bool

    public init(form: Form, allowsInteractiveDismiss: Bool = false) {
        self.form = form
        self.allowsInteractiveDismiss = allowsInteractiveDismiss
    }
}

public extension BoardZoomMotionPlan {
    /// Derive the plan. Pure function — no environment reads.
    ///
    /// A `nil` source stays a plain cover: a zoom with no matching source
    /// grows out of the screen centre. `reduceMotion` is taken so callers read
    /// every motion plan the same way (see the file header).
    static func plan(
        source: BoardZoomSourceID?,
        mode: BoardZoomMode,
        reduceMotion _: Bool
    ) -> BoardZoomMotionPlan {
        guard let source, mode == .live else { return BoardZoomMotionPlan(form: .systemCover) }
        return BoardZoomMotionPlan(form: .systemZoom(source))
    }
}
