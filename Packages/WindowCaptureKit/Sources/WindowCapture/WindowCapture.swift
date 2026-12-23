// window-capture — the ScreenCaptureKit side of the #1054 R1 phase 1 glass probe.
//
// Consent rule: `CGPreflightScreenCaptureAccess()` runs before any
// ScreenCaptureKit call. Without consent the tool prints what is missing and
// exits 3. It never calls `CGRequestScreenCaptureAccess()` and never touches
// `SCShareableContent` without consent. Limit: macOS can still hold a periodic
// re-confirmation alert after the preflight passes; a watchdog then exits 3
// instead of waiting on it.
//
// Window rule: the tool only reads windows. It never orders a window front or
// activates an app; `SCContentFilter(desktopIndependentWindow:)` captures a
// window wherever it is, including off screen (WWDC22 10155).
//
// Exit codes: 0 ok, 2 usage, 3 consent missing or alert pending, 4 failure,
// 5 the window is on screen (the off-screen placement failed).
// When `WINDOW_CAPTURE_STATUS_FILE` is set, the code is also written there,
// because `open` (which launches the bundle so the grant belongs to it) does
// not pass the exit code back.

internal import CoreGraphics
internal import Foundation
internal import WindowCaptureCore

@main
enum WindowCaptureMain {
    /// How long finding the window and the first screenshot may take before
    /// an unanswered alert is assumed. Covers the window-lookup retries.
    static let windowListTimeout = 45
    /// Window-lookup attempts, one second apart, while the app finishes launching.
    static let maxWindowLookups = 20
    /// Captures taken while waiting for two identical frames in a row.
    static let maxSettleCaptures = 15

    static func main() async {
        exitWithStatus(await run(Array(CommandLine.arguments.dropFirst())))
    }

    static func exitWithStatus(_ code: Int32) -> Never {
        // The status file tells the wrapper the run is over, so the log must be
        // complete before it appears.
        fflush(stdout)
        if let statusPath = ProcessInfo.processInfo.environment["WINDOW_CAPTURE_STATUS_FILE"] {
            try? "\(code)\n".write(toFile: statusPath, atomically: true, encoding: .utf8)
        }
        exit(code)
    }

    static func run(_ arguments: [String]) async -> Int32 {
        let command: Command
        do {
            command = try Command.parse(arguments)
        } catch {
            printError("error: \(error)\n\(Command.usage)")
            return 2
        }
        switch command {
        case .preflight:
            return preflight() ? 0 : 3
        case .capture(let pid, let outDir):
            guard preflight() else { return 3 }
            return await capture(pid: pid, outDir: outDir)
        }
    }

    /// True when consent is present. Never prompts.
    static func preflight() -> Bool {
        if CGPreflightScreenCaptureAccess() {
            print("Screen Recording consent: present (\(Bundle.main.bundleIdentifier ?? Bundle.main.bundlePath))")
            return true
        }
        printError(
            ConsentMessage.missing(
                bundleIdentifier: Bundle.main.bundleIdentifier,
                bundlePath: Bundle.main.bundlePath
            )
        )
        return false
    }

    /// Waits until two consecutive captures are identical (first paint and
    /// launch animations are over), saves that frame as capture-1, then two
    /// more captures, and prints every file's SHA-256.
    static func capture(pid: Int32, outDir: String) async -> Int32 {
        let watchdog = Task {
            try await Task.sleep(for: .seconds(windowListTimeout))
            printError(ConsentMessage.alertPending(seconds: windowListTimeout))
            exitWithStatus(3)
        }
        do {
            try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
            let target = try await findWindow(pid: pid)
            print(target.summary)
            guard !target.overlapsDisplay else {
                watchdog.cancel()
                printError("error: the window is on screen; the off-screen placement failed. Nothing was captured.")
                return 5
            }
            // The first screenshot is the other call a pending alert can hold.
            var previous = try PNGFile.encode(try await ScreenCapture.screenshot(of: target))
            watchdog.cancel()
            var settled = false
            for attempt in 2...maxSettleCaptures {
                try await Task.sleep(for: .seconds(1))
                let next = try PNGFile.encode(try await ScreenCapture.screenshot(of: target))
                defer { previous = next }
                if next.data == previous.data {
                    print("settled: captures \(attempt - 1) and \(attempt) are identical")
                    settled = true
                    break
                }
            }
            var frames = [previous]
            for _ in 2...3 {
                try await Task.sleep(for: .seconds(1))
                frames.append(try PNGFile.encode(try await ScreenCapture.screenshot(of: target)))
            }
            for (index, frame) in frames.enumerated() {
                let name = "capture-\(index + 1).png"
                try frame.data.write(to: URL(fileURLWithPath: (outDir as NSString).appendingPathComponent(name)))
                print("\(name) \(frame.width)x\(frame.height) sha256=\(PNGFile.sha256(frame.data))")
            }
            print("capture-2 and capture-3 identical to capture-1: \(frames.allSatisfy { $0.data == frames[0].data })")
            guard settled else {
                printError("error: the window did not settle within \(maxSettleCaptures) captures (still animating?)")
                return 4
            }
            return 0
        } catch {
            watchdog.cancel()
            printError("error: capture failed: \(error)")
            return 4
        }
    }

    /// Retries while the app has not created its window yet.
    static func findWindow(pid: Int32) async throws -> CaptureTarget {
        var attempt = 1
        while true {
            do {
                return try await ScreenCapture.window(ofPid: pid)
            } catch WindowSelectionError.noWindow where attempt < maxWindowLookups {
                attempt += 1
                try await Task.sleep(for: .seconds(1))
            }
        }
    }

    static func printError(_ text: String) {
        FileHandle.standardError.write(Data((text + "\n").utf8))
    }
}
