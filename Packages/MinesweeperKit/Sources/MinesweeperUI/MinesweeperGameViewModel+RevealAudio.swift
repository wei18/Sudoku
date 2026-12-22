// MinesweeperGameViewModel+RevealAudio — the reveal-outcome → audio-event
// classification (#330 P2). Split out of MinesweeperGameViewModel.swift to keep
// that file under the 400-line lint ceiling (bodies unchanged); `soundPlayer`
// is internal rather than private so this file can reach it, the same
// file-split treatment as `isSeeded`.

import MinesweeperEngine
import MinesweeperGameState

extension MinesweeperGameViewModel {
    // MARK: - Audio classification (#330 P2)

    /// Number of currently-revealed cells in a snapshot — used to tell a single
    /// reveal (delta 1) from a flood-clear (delta > 1).
    func revealedCount(in snapshot: MinesweeperSessionSnapshot) -> Int {
        var count = 0
        for cell in snapshot.cells where cell.state == .revealed { count += 1 }
        return count
    }

    /// Map the outcome of a `reveal` onto exactly one audio event:
    ///   - crossed into `.lost`  → explosion (mine hit)
    ///   - crossed into `.won`   → win
    ///   - revealed > 1 new cell → floodClear
    ///   - revealed exactly 1    → reveal (SFX only)
    ///   - revealed 0            → silent (tap on an already-revealed/flagged cell)
    /// Win/lose take precedence over the cell-delta so a winning flood-clear plays
    /// the win cue, not the flood cue. Judged only from the `before` / `after`
    /// pair of that reveal (#1123).
    func fireRevealAudio(from before: MinesweeperSessionSnapshot, to after: MinesweeperSessionSnapshot) {
        let status = after.status
        let previousStatus = before.status
        if status == .lost, previousStatus != .lost {
            soundPlayer.play(.minesweeperExplosion)
            return
        }
        if status == .won, previousStatus != .won {
            soundPlayer.play(.minesweeperWin)
            return
        }
        let delta = revealedCount(in: after) - revealedCount(in: before)
        if delta > 1 {
            soundPlayer.play(.minesweeperFloodClear)
        } else if delta == 1 {
            soundPlayer.play(.minesweeperReveal)
        }
    }
}
