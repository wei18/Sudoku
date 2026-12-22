// MinesweeperRevealRaceTests (#1123) — the reveal audio cue and the
// win-transition flag must be decided from the state this reveal changed, not
// from a baseline read before the session await. Two reveals interleaved
// across that await (two `Task`s created before either is awaited, the shape
// of a two-finger tap) previously each compared against the pre-await mirror.
//
// Real `MinesweeperSession` actor, fixed mine layout, public `reveal` only.

import Foundation
import GameAudio
import GameAudioTesting
import MinesweeperEngine
import MinesweeperGameState
import Testing
@testable import MinesweeperUI

/// 9x9 Beginner, 10 mines: three corners each hold one safe cell walled in by
/// three mines, plus a mine at (8,8). A tap at (4,4) floods every other safe
/// cell, leaving exactly the three isolated pockets (0,0), (0,8), (8,0) hidden.
/// Each pocket is a numbered cell, so revealing one opens exactly itself.
@MainActor
private struct PocketBoard {
    static let mines: Set<Int> = {
        let columns = Difficulty.beginner.columns
        let cells: [(row: Int, col: Int)] = [
            (0, 1), (1, 0), (1, 1), (0, 7), (1, 7), (1, 8), (7, 0), (7, 1), (8, 1), (8, 8),
        ]
        return Set(cells.map { $0.row * columns + $0.col })
    }()

    let viewModel: MinesweeperGameViewModel
    let sound = FakeSoundPlaying()
    let winCount: MinesweeperWinCountStore

    init() throws {
        // swiftlint:disable:next force_unwrapping
        let defaults = UserDefaults(suiteName: "test.\(UUID().uuidString)")!
        winCount = MinesweeperWinCountStore(defaults: defaults)
        let session = try MinesweeperSession(difficulty: .beginner, seed: 0, fixedMineIndices: Self.mines)
        viewModel = MinesweeperGameViewModel(session: session, soundPlayer: sound, winCountStore: winCount)
    }

    /// Open the board so only the three pockets stay hidden; returns the
    /// number of sound events played so far, to slice the ones under test.
    func open() async throws -> Int {
        await viewModel.reveal(row: 4, col: 4)
        let hiddenSafe = viewModel.cells.filter { $0.state == .hidden && !$0.isMine }.count
        try #require(hiddenSafe == 3, "expected the three pockets hidden, got \(hiddenSafe)")
        try #require(viewModel.status == .playing)
        return sound.playedEvents.count
    }

    func events(after count: Int) -> [AudioEvent] {
        Array(sound.playedEvents.dropFirst(count))
    }

    /// Two reveals whose tasks both start before either is awaited.
    func interleaved(_ first: (row: Int, col: Int), _ second: (row: Int, col: Int)) async {
        let viewModel = viewModel
        let taskA = Task { await viewModel.reveal(row: first.row, col: first.col) }
        let taskB = Task { await viewModel.reveal(row: second.row, col: second.col) }
        await taskA.value
        await taskB.value
    }
}

@MainActor
@Suite("MinesweeperGameViewModel — #1123 reveal cues under interleaved reveals")
struct MinesweeperRevealRaceTests {

    // MARK: Serial controls (the ordinary paths keep firing)

    @Test("serial: two single-cell reveals each play reveal")
    func serialSingleReveals() async throws {
        let board = try PocketBoard()
        let mark = try await board.open()
        await board.viewModel.reveal(row: 0, col: 0)
        await board.viewModel.reveal(row: 0, col: 8)
        #expect(board.events(after: mark) == [.minesweeperReveal, .minesweeperReveal])
    }

    @Test("serial: the winning reveal plays win once; a tap after the win is silent")
    func serialWinThenTap() async throws {
        let board = try PocketBoard()
        let mark = try await board.open()
        await board.viewModel.reveal(row: 0, col: 0)
        await board.viewModel.reveal(row: 0, col: 8)
        await board.viewModel.reveal(row: 8, col: 0)
        #expect(board.viewModel.status == .won)
        await board.viewModel.reveal(row: 8, col: 8)
        #expect(board.events(after: mark) == [.minesweeperReveal, .minesweeperReveal, .minesweeperWin])
        #expect(board.winCount.currentCount == 1)
    }

    // MARK: Interleaved

    @Test("interleaved: two single-cell reveals play reveal twice, not reveal then flood-clear")
    func interleavedSingleReveals() async throws {
        let board = try PocketBoard()
        let mark = try await board.open()
        await board.interleaved((0, 0), (0, 8))
        #expect(board.viewModel.cells.filter { $0.state == .hidden && !$0.isMine }.count == 1)
        #expect(board.events(after: mark) == [.minesweeperReveal, .minesweeperReveal])
    }

    @Test("interleaved: the winning reveal and a tap on a mine play win once")
    func interleavedWinThenMineTap() async throws {
        let board = try PocketBoard()
        let mark = try await board.open()
        await board.viewModel.reveal(row: 0, col: 0)
        await board.viewModel.reveal(row: 0, col: 8)
        await board.interleaved((8, 0), (8, 8))
        #expect(board.viewModel.status == .won)
        #expect(board.events(after: mark) == [.minesweeperReveal, .minesweeperReveal, .minesweeperWin])
        #expect(board.winCount.currentCount == 1)
    }

    @Test("interleaved: a mine hit and a safe tap play the explosion once")
    func interleavedMineThenSafeTap() async throws {
        let board = try PocketBoard()
        let mark = try await board.open()
        await board.interleaved((8, 8), (0, 0))
        #expect(board.viewModel.status == .lost)
        #expect(board.events(after: mark) == [.minesweeperExplosion])
    }
}
