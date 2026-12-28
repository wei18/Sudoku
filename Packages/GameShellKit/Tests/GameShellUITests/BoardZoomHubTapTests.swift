// Which taps go through the board opener. What the root does with them is
// `GameAppKitTests/BoardZoomPresentationTests`.

import SwiftUI
import Testing
@testable import GameShellUI

private struct Card: Hashable, Sendable, Identifiable {
    let id: String
    let isCompleted: Bool
}

@Suite("Daily hub board-open gate (#1132)")
@MainActor
struct BoardZoomHubTapTests {

    @Test("only a tap that opens a board carries a zoom source", arguments: [false, true])
    func gate(isCompleted: Bool) {
        let origin = BoardZoomOrigin()
        var seen: [BoardZoomSourceID?] = []
        let shell = DailyHubShellView(
            title: "Today",
            backgroundColor: .clear,
            state: HubLoadState<Card>.idle,
            card: { _ in EmptyView() },
            onItemTap: { _ in seen.append(origin.current) },
            opensBoard: { !$0.isCompleted }
        )

        shell.tap(Card(id: "p1", isCompleted: isCompleted), opener: BoardZoomOpener(origin: origin))

        #expect(seen == [isCompleted ? nil : .daily("p1")])
    }
}
