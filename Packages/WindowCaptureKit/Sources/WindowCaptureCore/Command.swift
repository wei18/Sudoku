// Command — the `window-capture` command line.
//
//   window-capture preflight
//   window-capture capture --pid <pid> --out-dir <dir> [--runs <n>]
//   window-capture compare --reference <png> --capture <png> --out-dir <dir>

public enum Command: Equatable, Sendable {
    /// Report whether Screen Recording consent is present, without prompting.
    case preflight
    /// Capture the main window of `pid` `runs` times into `outDir`.
    case capture(pid: Int32, outDir: String, runs: Int)
    /// Compare a manual reference screenshot with a capture. Needs no consent.
    case compare(reference: String, capture: String, outDir: String)

    public static let usage = """
        usage:
          window-capture preflight
          window-capture capture --pid <pid> --out-dir <dir> [--runs <n>]
          window-capture compare --reference <png> --capture <png> --out-dir <dir>
        """

    public static func parse(_ arguments: [String]) throws(CommandError) -> Self {
        guard let subcommand = arguments.first else { throw .missingSubcommand }
        let options = try parseOptions(Array(arguments.dropFirst()))
        switch subcommand {
        case "preflight":
            try options.allow([])
            return .preflight
        case "capture":
            try options.allow(["--pid", "--out-dir", "--runs"])
            let pidText = try options.require("--pid")
            guard let pid = Int32(pidText), pid > 0 else {
                throw .invalidValue(option: "--pid", value: pidText)
            }
            let runsText = options.values["--runs"] ?? "1"
            guard let runs = Int(runsText), runs > 0 else {
                throw .invalidValue(option: "--runs", value: runsText)
            }
            return .capture(pid: pid, outDir: try options.require("--out-dir"), runs: runs)
        case "compare":
            try options.allow(["--reference", "--capture", "--out-dir"])
            return .compare(
                reference: try options.require("--reference"),
                capture: try options.require("--capture"),
                outDir: try options.require("--out-dir")
            )
        default:
            throw .unknownSubcommand(subcommand)
        }
    }

    private struct Options {
        var values: [String: String] = [:]

        func allow(_ names: Set<String>) throws(CommandError) {
            if let unknown = values.keys.sorted().first(where: { !names.contains($0) }) {
                throw .unknownOption(unknown)
            }
        }

        func require(_ name: String) throws(CommandError) -> String {
            guard let value = values[name] else { throw .missingOption(name) }
            return value
        }
    }

    private static func parseOptions(_ arguments: [String]) throws(CommandError) -> Options {
        var options = Options()
        var index = 0
        while index < arguments.count {
            let name = arguments[index]
            guard name.hasPrefix("--") else { throw .unknownOption(name) }
            guard index + 1 < arguments.count else { throw .missingValue(name) }
            options.values[name] = arguments[index + 1]
            index += 2
        }
        return options
    }
}

public enum CommandError: Error, Equatable, Sendable, CustomStringConvertible {
    case missingSubcommand
    case unknownSubcommand(String)
    case unknownOption(String)
    case missingOption(String)
    case missingValue(String)
    case invalidValue(option: String, value: String)

    public var description: String {
        switch self {
        case .missingSubcommand: "missing subcommand"
        case .unknownSubcommand(let name): "unknown subcommand: \(name)"
        case .unknownOption(let name): "unknown option: \(name)"
        case .missingOption(let name): "missing required option: \(name)"
        case .missingValue(let name): "option \(name) needs a value"
        case .invalidValue(let option, let value): "invalid value for \(option): \(value)"
        }
    }
}
