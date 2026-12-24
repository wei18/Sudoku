// AppRouteTests — pure enum semantics for Minesweeper's navigation route
// (payload mechanics: distinctness + equality of route cases).

import Testing
import MinesweeperUI
import MinesweeperEngine

@Suite struct AppRouteTests {

    @Test func boardCarriesDifficultyAndSeed() {
        let route = AppRoute.board(difficulty: .expert, seed: 1234, mode: .daily)
        guard case .board(let difficulty, let seed, let mode) = route else {
            Issue.record("expected .board case")
            return
        }
        #expect(difficulty == .expert)
        #expect(seed == 1234)
        #expect(mode == .daily)
    }

    @Test func settingsIsDistinctFromBoard() {
        let settings = AppRoute.settings
        let board = AppRoute.board(difficulty: .beginner, seed: 0, mode: .practice)
        #expect(settings != board)
    }

    @Test func boardEqualityUsesPayload() {
        let lhs = AppRoute.board(difficulty: .beginner, seed: 1, mode: .practice)
        let rhs = AppRoute.board(difficulty: .beginner, seed: 1, mode: .practice)
        let other = AppRoute.board(difficulty: .beginner, seed: 2, mode: .practice)
        #expect(lhs == rhs)
        #expect(lhs != other)
    }

    // #329: mode is part of the payload — same difficulty + seed but different
    // mode are distinct routes (a Practice board must not collide with a Daily
    // board in the navigation stack).
    @Test func boardEqualityDistinguishesMode() {
        let daily = AppRoute.board(difficulty: .beginner, seed: 1, mode: .daily)
        let practice = AppRoute.board(difficulty: .beginner, seed: 1, mode: .practice)
        #expect(daily != practice)
    }

    // #1020 (design.md §2.1–§2.2): `.daily` / `.practice` / `.stats` are gone
    // — they are tab identities now (`GameShellUI.AppTab`), not `AppRoute`
    // cases. `.settings` is the only payload-free route left; its
    // distinctness from a payload-bearing route is covered by
    // `settingsIsDistinctFromBoard` above.
    @Test func settingsEqualsItself() {
        #expect(AppRoute.settings == .settings)
    }

    // #386: the solved-daily re-view route carries difficulty + mode (no seed /
    // elapsed — MS has no stored snapshot). Payload drives equality, and it is
    // distinct from a `.board` with the same difficulty.
    // #826: widened with `day`. #1130: `day` has no default, so a `nil` day
    // (the untitled overlay layout, #1049) must be passed explicitly.
    @Test func completionCarriesDifficultyAndMode() {
        let route = AppRoute.completion(difficulty: .intermediate, mode: .daily, day: nil)
        guard case .completion(let difficulty, let mode, let day) = route else {
            Issue.record("expected .completion case")
            return
        }
        #expect(difficulty == .intermediate)
        #expect(mode == .daily)
        #expect(day == nil)
    }

    // #826: a past-day review carries its UTC day-string.
    @Test func completionCarriesPastDay() {
        let route = AppRoute.completion(difficulty: .expert, mode: .daily, day: "2026-07-14")
        guard case .completion(let difficulty, let mode, let day) = route else {
            Issue.record("expected .completion case")
            return
        }
        #expect(difficulty == .expert)
        #expect(mode == .daily)
        #expect(day == "2026-07-14")
    }

    @Test func completionIsDistinctFromBoard() {
        let completion = AppRoute.completion(difficulty: .beginner, mode: .daily, day: "2026-07-14")
        let board = AppRoute.board(difficulty: .beginner, seed: 0, mode: .daily)
        #expect(completion != board)
    }

    @Test func completionEqualityUsesPayload() {
        let lhs = AppRoute.completion(difficulty: .expert, mode: .daily, day: "2026-07-14")
        let rhs = AppRoute.completion(difficulty: .expert, mode: .daily, day: "2026-07-14")
        let other = AppRoute.completion(difficulty: .beginner, mode: .daily, day: "2026-07-14")
        #expect(lhs == rhs)
        #expect(lhs != other)
    }

    // #826: same difficulty/mode but different day are distinct routes — a
    // past-day review must not collide with today's re-view in the stack.
    @Test func completionEqualityDistinguishesDay() {
        let today = AppRoute.completion(difficulty: .expert, mode: .daily, day: nil)
        let past = AppRoute.completion(difficulty: .expert, mode: .daily, day: "2026-07-14")
        let otherPast = AppRoute.completion(difficulty: .expert, mode: .daily, day: "2026-07-13")
        #expect(today != past)
        #expect(past != otherPast)
    }

    // Epic 8 (SDD-003): .replayDailyBoard carries difficulty + seed and is
    // distinct from a scored .board with the same payload.
    @Test func replayDailyBoardCarriesDifficultyAndSeed() {
        let route = AppRoute.replayDailyBoard(difficulty: .beginner, seed: 42)
        guard case .replayDailyBoard(let difficulty, let seed) = route else {
            Issue.record("expected .replayDailyBoard case")
            return
        }
        #expect(difficulty == .beginner)
        #expect(seed == 42)
    }

    @Test func replayDailyBoardIsDistinctFromScoredBoard() {
        let replay = AppRoute.replayDailyBoard(difficulty: .beginner, seed: 42)
        let scored = AppRoute.board(difficulty: .beginner, seed: 42, mode: .daily)
        #expect(replay != scored)
    }
}
