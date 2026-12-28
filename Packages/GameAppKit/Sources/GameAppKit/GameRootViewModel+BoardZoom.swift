// GameRootViewModel+BoardZoom — #1132: opening a board from a hub card.
//
// The zoom needs the hub to stay on screen while the cover rises, so a card
// open does not touch the tab's path: `setPath` hands the pushed route straight
// to the cover. Pushing and popping it (`GameBoardRedirect`) takes the source
// thumbnail off screen. The resume pill and deep links have no thumbnail and
// still go through the redirect. macOS injects no origin, so there the push,
// which IS the board, is stored.

import GameShellUI

extension GameRootViewModel {

    /// `true` when `newPath` is a card's board open that must not be stored:
    /// it was presented, or dropped because a board is already up.
    func consumeCardOpen(_ newPath: [Route], for tab: AppTab) -> Bool {
        guard let source = zoomOrigin.current, let route = newPath.last else { return false }
        // A double tap, or a Practice draw that lands late, must not replace a
        // running board.
        guard !isGamePresented else { return true }
        // A hub the player left, or that is covered, has no thumbnail on screen.
        guard tab == selectedTab, path(for: tab).isEmpty else { return false }
        present(route, from: source)
        return true
    }
}
