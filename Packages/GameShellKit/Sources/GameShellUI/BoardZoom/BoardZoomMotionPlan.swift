// BoardZoomMotionPlan — #1132: how a board cover presents (design.md §6 M9),
// as a pure value shared by Sudoku and Minesweeper.
//
// Reduce Motion does not change the plan: the system already degrades a zoom
// to a full-screen crossfade, so a crossfade of our own would double it.
//
// No duration constant: no public API sets the zoom's duration.

public enum BoardZoomMotionPlan: Sendable, Equatable {
    case systemCover
    case systemZoom(BoardZoomSourceID)

    /// Derive the plan. Pure function — no environment reads.
    ///
    /// A `nil` source stays a plain cover: a zoom with no matching source
    /// grows out of the screen centre. `reduceMotion` is taken so callers read
    /// every motion plan the same way (see the file header).
    public static func plan(
        source: BoardZoomSourceID?,
        mode: BoardZoomMode,
        reduceMotion _: Bool
    ) -> BoardZoomMotionPlan {
        guard let source, mode == .live else { return .systemCover }
        return .systemZoom(source)
    }
}
