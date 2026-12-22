// Command — the `window-capture` command line.
//
//   window-capture preflight
//   window-capture capture <pid> <out-dir>

public enum Command: Equatable, Sendable {
    /// Report whether Screen Recording consent is present, without prompting.
    case preflight
    /// Capture the main window of `pid` into `outDir`.
    case capture(pid: Int32, outDir: String)

    public static let usage = """
        usage:
          window-capture preflight
          window-capture capture <pid> <out-dir>
        """

    public static func parse(_ arguments: [String]) throws(CommandError) -> Self {
        switch arguments.first {
        case nil:
            throw .missingSubcommand
        case "preflight" where arguments.count == 1:
            return .preflight
        case "capture" where arguments.count == 3:
            guard let pid = Int32(arguments[1]), pid > 0 else { throw .invalidPid(arguments[1]) }
            return .capture(pid: pid, outDir: arguments[2])
        case "preflight", "capture":
            throw .wrongArgumentCount
        case let other?:
            throw .unknownSubcommand(other)
        }
    }
}

public enum CommandError: Error, Equatable, Sendable, CustomStringConvertible {
    case missingSubcommand
    case unknownSubcommand(String)
    case wrongArgumentCount
    case invalidPid(String)

    public var description: String {
        switch self {
        case .missingSubcommand: "missing subcommand"
        case .unknownSubcommand(let name): "unknown subcommand: \(name)"
        case .wrongArgumentCount: "wrong number of arguments"
        case .invalidPid(let value): "invalid pid: \(value)"
        }
    }
}
