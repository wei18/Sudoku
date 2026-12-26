// PlaceholderThresholdTests — #1131: the shared "no placeholder under the
// delay" seam. Gates, not wall-clock races: the fast case uses a huge delay,
// the slow case a tiny delay with an operation parked on a gate.

import Testing
@testable import GameShellUI

@Suite("PlaceholderThreshold (#1131)")
@MainActor
struct PlaceholderThresholdTests {

    @MainActor private final class Counter {
        var crossed = 0
    }

    /// One-shot async gate the test opens by hand.
    @MainActor private final class Gate {
        private var continuation: CheckedContinuation<Void, Never>?
        private var isOpen = false
        func wait() async {
            if isOpen { return }
            await withCheckedContinuation { continuation = $0 }
        }
        func open() {
            isOpen = true
            continuation?.resume()
            continuation = nil
        }
    }

    @Test func operationFasterThanTheDelayNeverCrosses() async {
        let counter = Counter()
        let value = await PlaceholderThreshold.run(
            after: .seconds(3600),
            onCrossed: { counter.crossed += 1 },
            operation: { 42 }
        )
        #expect(value == 42)
        #expect(counter.crossed == 0)
    }

    @Test func operationPastTheDelayCrossesOnce() async {
        let counter = Counter()
        let gate = Gate()
        let crossedSignal = Gate()
        let task = Task { @MainActor in
            await PlaceholderThreshold.run(
                after: .milliseconds(1),
                onCrossed: {
                    counter.crossed += 1
                    crossedSignal.open()
                },
                operation: { await gate.wait(); return "done" }
            )
        }
        await crossedSignal.wait()
        #expect(counter.crossed == 1)
        gate.open()
        #expect(await task.value == "done")
        #expect(counter.crossed == 1)
    }

    @Test func throwingOperationRethrowsWithoutCrossing() async {
        struct Boom: Error {}
        let counter = Counter()
        await #expect(throws: Boom.self) {
            try await PlaceholderThreshold.run(
                after: .seconds(3600),
                onCrossed: { counter.crossed += 1 },
                operation: { throw Boom() }
            )
        }
        #expect(counter.crossed == 0)
    }
}
