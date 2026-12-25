// PlaceholderThreshold — #1131: the "no placeholder for work shorter than the
// delay" seam (design-system.md §Loading & Placeholder), extracted from
// Sudoku's `PracticeHubViewModel.drawPuzzle` so Minesweeper Practice shares it.

@MainActor
public enum PlaceholderThreshold {
    /// Runs `operation`. If it is still running after `delay`, calls
    /// `onCrossed` once. The timer is cancelled when `operation` returns or
    /// throws, so work that finishes inside the window never calls it.
    public static func run<T>(
        after delay: Duration,
        onCrossed: @escaping @MainActor () -> Void,
        operation: () async throws -> T
    ) async rethrows -> T {
        let timer = Task { @MainActor in
            // try?: Task.sleep cancellation is normal control flow (the
            // defer below cancels this timer once the operation resolves) —
            // not an error path.
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            onCrossed()
        }
        defer { timer.cancel() }
        return try await operation()
    }
}
