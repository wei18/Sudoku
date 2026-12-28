// GameRootViewModel+BoardZoom — #1132: opening a board from a hub card.
//
// The zoom needs the hub to stay on screen while the cover rises, so a card
// open never touches the tab's path: `setPath` hands the pushed route straight
// to the cover. Pushing and popping it (`GameBoardRedirect`) takes the source
// thumbnail off screen. The resume pill and deep links have no thumbnail and
// still go through the redirect.

import GameShellUI

extension GameRootViewModel {

    /// iOS presents boards as a cover. On macOS the push IS the board, so the
    /// path must be stored there.
    static var platformOpensBoardsInCover: Bool {
        #if os(iOS)
        true
        #else
        false
        #endif
    }

    /// `true` when `newPath` is a card's board open and the cover took it.
    func presentFromCard(_ newPath: [Route]) -> Bool {
        guard opensBoardsInCover, let source = zoomOrigin.current, let route = newPath.last else { return false }
        present(route, from: source)
        return true
    }

    /// Replacing the board on screen (Next / Play Again) retires its source:
    /// see `BoardZoomSourceID.retired`. The source outlives `dismissGame()` so
    /// the cover can shrink back into it.
    func present(_ route: Route, from source: BoardZoomSourceID?) {
        if isGamePresented {
            if boardZoomSource != nil { boardZoomSource = .retired }
        } else {
            boardZoomSource = source
        }
        activeGameRoute = route
        isGamePresented = true
    }
}
