import Testing
@testable import WindowCaptureCore

@Suite("Command.parse")
struct CommandTests {

    @Test func preflight() throws {
        #expect(try Command.parse(["preflight"]) == .preflight)
    }

    @Test func capture() throws {
        #expect(try Command.parse(["capture", "4242", "/tmp/x"]) == .capture(pid: 4242, outDir: "/tmp/x"))
    }

    @Test(arguments: ["abc", "0", "-5"])
    func invalidPidIsAnError(pid: String) {
        #expect(throws: CommandError.invalidPid(pid)) {
            try Command.parse(["capture", pid, "o"])
        }
    }

    @Test(arguments: [["capture", "1"], ["capture", "1", "o", "extra"], ["preflight", "x"]])
    func wrongArgumentCountIsAnError(arguments: [String]) {
        #expect(throws: CommandError.wrongArgumentCount) {
            try Command.parse(arguments)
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
}
