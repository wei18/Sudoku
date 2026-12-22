import Testing
@testable import WindowCaptureCore

@Suite("Command.parse")
struct CommandTests {

    @Test func preflight() throws {
        #expect(try Command.parse(["preflight"]) == .preflight)
    }

    @Test func captureWithDefaults() throws {
        #expect(
            try Command.parse(["capture", "--pid", "4242", "--out-dir", "/tmp/x"])
                == .capture(pid: 4242, outDir: "/tmp/x", runs: 1)
        )
    }

    @Test func captureWithRuns() throws {
        #expect(
            try Command.parse(["capture", "--runs", "3", "--pid", "7", "--out-dir", "o"])
                == .capture(pid: 7, outDir: "o", runs: 3)
        )
    }

    @Test func compare() throws {
        #expect(
            try Command.parse(["compare", "--reference", "r.png", "--capture", "c.png", "--out-dir", "o"])
                == .compare(reference: "r.png", capture: "c.png", outDir: "o")
        )
    }

    @Test func captureWithoutPidIsAnError() {
        #expect(throws: CommandError.missingOption("--pid")) {
            try Command.parse(["capture", "--out-dir", "o"])
        }
    }

    @Test func nonNumericPidIsAnError() {
        #expect(throws: CommandError.invalidValue(option: "--pid", value: "abc")) {
            try Command.parse(["capture", "--pid", "abc", "--out-dir", "o"])
        }
    }

    @Test func zeroRunsIsAnError() {
        #expect(throws: CommandError.invalidValue(option: "--runs", value: "0")) {
            try Command.parse(["capture", "--pid", "1", "--out-dir", "o", "--runs", "0"])
        }
    }

    @Test func unknownSubcommandIsAnError() {
        #expect(throws: CommandError.unknownSubcommand("shoot")) {
            try Command.parse(["shoot"])
        }
    }

    @Test func noArgumentsIsAnError() {
        #expect(throws: CommandError.missingSubcommand) {
            try Command.parse([])
        }
    }

    @Test func unknownOptionIsAnError() {
        #expect(throws: CommandError.unknownOption("--fast")) {
            try Command.parse(["capture", "--pid", "1", "--out-dir", "o", "--fast", "1"])
        }
    }

    @Test func optionWithoutValueIsAnError() {
        #expect(throws: CommandError.missingValue("--out-dir")) {
            try Command.parse(["capture", "--pid", "1", "--out-dir"])
        }
    }
}
