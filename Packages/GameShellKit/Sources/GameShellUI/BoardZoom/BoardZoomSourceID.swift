// BoardZoomSourceID — #1132 (design.md §6 M9): which hub thumbnail a board
// zooms out of. Daily and Practice are separate cases because both tabs stay
// alive, so their ids must not collide in the one shared namespace.

public enum BoardZoomSourceID: Hashable, Sendable {
    case daily(String)
    case practice(String)
    /// No view ever registers this. It replaces the source when the board on
    /// screen is swapped (Next / Play Again): dismissal must not shrink into
    /// the previous board's card, and the cover must keep its modifiers (a
    /// structural change would reset the board's view identity).
    case retired
}
