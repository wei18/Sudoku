// #1132: how a board opens from a hub card (iOS: straight into the cover, path
// untouched) and which thumbnail, if any, the cover zooms from.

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
private func makeViewModel(opensBoardsInCover: Bool = true) -> GameRootViewModel<ZoomRoute> {
    let viewModel = GameRootViewModel<ZoomRoute>(
        gameCenter: ZoomStubGameCenter(),
        persistence: ZoomStubPersistence()
    )
    viewModel.opensBoardsInCover = opensBoardsInCover
    return viewModel
}

@MainActor
private func openFromCard(_ viewModel: GameRootViewModel<ZoomRoute>, _ route: ZoomRoute) {
    BoardZoomOpener(origin: viewModel.zoomOrigin)(from: .daily("p1")) {
        viewModel.setPath([route], for: .today)
    }
}

@Suite("GameAppKit — board zoom presentation (#1132)")
@MainActor
struct BoardZoomPresentationTests {

    private let board = ZoomRoute.board(puzzleId: "p1")

    @Test("in cover mode a card open presents at once and leaves the path alone")
    func cardOpenPresentsWithoutPushing() {
        let viewModel = makeViewModel()

        openFromCard(viewModel, board)

        #expect(viewModel.isGamePresented)
        #expect(viewModel.activeGameRoute == board)
        #expect(viewModel.boardZoomSource == .daily("p1"))
        #expect(viewModel.path(for: .today).isEmpty)
        #expect(viewModel.sessionTeardownCount == 0)

        viewModel.dismissGame()
        #expect(viewModel.boardZoomSource == .daily("p1"), "the cover shrinks back into it")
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

    @Test("replacing the board on screen retires its source")
    func replacementRetiresSource() {
        let viewModel = makeViewModel()
        openFromCard(viewModel, board)

        viewModel.presentGame(route: .board(puzzleId: "p2"))
        #expect(viewModel.activeGameRoute == .board(puzzleId: "p2"))
        #expect(viewModel.boardZoomSource == .retired)

        viewModel.presentGame(route: .board(puzzleId: "p3"))
        #expect(viewModel.boardZoomSource == .retired)
    }

    @Test("replacing a board that had no source leaves it without one")
    func replacementOfSourcelessBoardStaysNil() {
        let viewModel = makeViewModel()
        viewModel.presentGame(route: board)

        viewModel.presentGame(route: .board(puzzleId: "p2"))

        #expect(viewModel.boardZoomSource == nil)
    }

    @Test("where the push is the board (macOS) a card open just pushes")
    func pushModeStoresThePath() {
        let viewModel = makeViewModel(opensBoardsInCover: false)

        openFromCard(viewModel, board)

        #expect(viewModel.path(for: .today) == [board])
        #expect(!viewModel.isGamePresented)
        #expect(viewModel.boardZoomSource == nil)
    }
}
