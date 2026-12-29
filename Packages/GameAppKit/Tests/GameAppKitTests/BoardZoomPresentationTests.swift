// #1132: how a board opens from a hub card (with an origin, as on iOS: straight
// into the cover, path untouched) and which thumbnail the cover zooms from.

import Foundation
import Testing
import GameCenterClient
import GameShellUI
import SudokuGameState
import Persistence
import SudokuEngine
@testable import GameAppKit

private enum ZoomRoute: Hashable, Sendable {
    case board(puzzleId: String)
}

private actor ZoomStubPersistence: PersistenceProtocol {
    func bootstrap() async throws {}
    func latestInProgress() async throws -> SavedGameSummary? { nil }
    func loadOrCreate(
        puzzleId: String,
        mode: Mode,
        difficulty: Difficulty
    ) async throws -> GameSessionSnapshot {
        throw PersistenceError.zoneNotProvisioned
    }
    func save(
        _ snapshot: GameSessionSnapshot,
        puzzleId: String,
        mode: Mode,
        difficulty: Difficulty
    ) async throws {}
    func markCompleted(_ summary: SavedGameSummary) async throws {}
    func deleteAbandoned(recordName: String) async throws {}
    func fetchCompletedDailyIds(for date: Date) async throws -> Set<String> { [] }
    func fetchCompletedDailyIdsByDay() async throws -> [String: Set<String>] { [:] }
    func fetchPersonalRecord(mode: Mode, difficulty: Difficulty) async throws -> PersonalRecord {
        PersonalRecord(
            recordName: "",
            mode: .daily,
            difficulty: .easy,
            bestTimeSeconds: nil,
            totalTimeSeconds: 0,
            completedCount: 0,
            lastUpdatedAt: Date(timeIntervalSince1970: 0),
            completedPuzzleIds: []
        )
    }
    func upsertPersonalRecord(_ record: PersonalRecord) async throws {}
}

private struct ZoomStubGameCenter: GameCenterClient {
    func authenticate() async throws -> GameCenterAuthState { .unauthenticated }
    func authStateUpdates() async -> AsyncStream<GameCenterAuthState> {
        AsyncStream { $0.finish() }
    }
    func submitScore(
        puzzleId: String,
        elapsedSeconds: Int,
        leaderboardKind: LeaderboardKind
    ) async throws {}
    func submitScore(leaderboardId: String, elapsedSeconds: Int) async throws {}
    func reportAchievement(_ achievement: AchievementProgress) async throws {}
}

@MainActor
private func makeViewModel() -> GameRootViewModel<ZoomRoute> {
    GameRootViewModel<ZoomRoute>(
        gameCenter: ZoomStubGameCenter(),
        persistence: ZoomStubPersistence()
    )
}

/// A hub card tap with the opener `GameRoot` injects on iOS.
@MainActor
private func openFromCard(
    _ viewModel: GameRootViewModel<ZoomRoute>,
    _ route: ZoomRoute,
    card: String = "p1",
    tab: AppTab = .today
) {
    BoardZoomOpener(origin: viewModel.zoomOrigin)(from: .daily(card)) {
        viewModel.setPath(viewModel.path(for: tab) + [route], for: tab)
    }
}

@Suite("GameAppKit — board zoom presentation (#1132)")
@MainActor
struct BoardZoomPresentationTests {

    private let board = ZoomRoute.board(puzzleId: "p1")
    private let other = ZoomRoute.board(puzzleId: "p2")

    @Test("a card open presents at once and leaves the path alone")
    func cardOpenPresentsWithoutPushing() {
        let viewModel = makeViewModel()

        openFromCard(viewModel, board)

        #expect(viewModel.isGamePresented)
        #expect(viewModel.activeGameRoute == board)
        #expect(viewModel.boardZoomSource == .daily("p1"))
        #expect(viewModel.path(for: .today).isEmpty)
        #expect(viewModel.sessionTeardownCount == 0)
    }

    @Test("dismissal keeps the source to shrink into; the next board has none")
    func dismissKeepsSourceAndNextBoardHasNone() {
        let viewModel = makeViewModel()
        openFromCard(viewModel, board)

        viewModel.dismissGame()
        #expect(viewModel.boardZoomSource == .daily("p1"))

        viewModel.presentGame(route: other) // Next / Play Again
        #expect(viewModel.boardZoomSource == nil)
    }

    @Test("a second card open keeps the first board and source")
    func doubleOpenKeepsFirst() {
        let viewModel = makeViewModel()
        openFromCard(viewModel, board)

        openFromCard(viewModel, other, card: "p2")

        #expect(viewModel.activeGameRoute == board)
        #expect(viewModel.boardZoomSource == .daily("p1"))
        #expect(viewModel.path(for: .today).isEmpty)
    }

    @Test("a late card open does not replace a board presented another way")
    func openWhilePresentedChangesNothing() {
        let viewModel = makeViewModel()
        viewModel.presentGame(route: board)

        openFromCard(viewModel, other)

        #expect(viewModel.activeGameRoute == board)
        #expect(viewModel.boardZoomSource == nil)
        #expect(viewModel.path(for: .today).isEmpty)
    }

    @Test("an open on a tab the player left pushes, with no source")
    func unselectedTabPushes() {
        let viewModel = makeViewModel()

        openFromCard(viewModel, board, tab: .practice)

        #expect(viewModel.path(for: .practice) == [board])
        #expect(!viewModel.isGamePresented)
        #expect(viewModel.boardZoomSource == nil)
    }

    @Test("an open over a pushed screen pushes, with no source")
    func nonEmptyPathPushes() {
        let viewModel = makeViewModel()
        viewModel.setPath([other], for: .today)

        openFromCard(viewModel, board)

        #expect(viewModel.path(for: .today) == [other, board])
        #expect(!viewModel.isGamePresented)
        #expect(viewModel.boardZoomSource == nil)
    }

    @Test("the same route pushed without a card (resume pill) goes through the path, with no source")
    func resumePushesAndHasNoSource() {
        let viewModel = makeViewModel()
        openFromCard(viewModel, board)
        viewModel.dismissGame()

        viewModel.push(board)

        #expect(viewModel.path(for: .today) == [board])
        #expect(!viewModel.isGamePresented)

        viewModel.presentGame(route: board) // `GameBoardRedirect`
        #expect(viewModel.boardZoomSource == nil)
    }

    @Test("a path set directly (UI-test route, deep link) has no source")
    func directPathHasNoSource() {
        let viewModel = makeViewModel()

        viewModel.setPath([board], for: .today)
        #expect(viewModel.path(for: .today) == [board])

        viewModel.presentGame(route: board)
        #expect(viewModel.boardZoomSource == nil)
    }

    @Test("with the origin-less opener (macOS) a card open just pushes")
    func originlessOpenerPushes() {
        let viewModel = makeViewModel()

        BoardZoomOpener()(from: .daily("p1")) { viewModel.setPath([board], for: .today) }

        #expect(viewModel.path(for: .today) == [board])
        #expect(!viewModel.isGamePresented)
        #expect(viewModel.boardZoomSource == nil)
    }
}
