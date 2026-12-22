// window-capture — the ScreenCaptureKit side of the #1054 R1 phase 1 glass probe.
//
// Consent rule: `CGPreflightScreenCaptureAccess()` runs before any
// ScreenCaptureKit call. Without consent the tool prints what is missing and
// exits 3. It never calls `CGRequestScreenCaptureAccess()` and never touches
// `SCShareableContent` without consent, because either would put up a prompt
// that nobody on this shared machine is there to answer.
//
// Window rule: the tool only reads windows. It never orders a window front or
// activates an app; `SCContentFilter(desktopIndependentWindow:)` captures a
// window wherever it is, including off screen (WWDC22 10155).
//
// Exit codes: 0 ok, 2 usage, 3 consent missing, 4 failure. When
// `WINDOW_CAPTURE_STATUS_FILE` is set, the code is also written there, because
// `open` (which launches the bundle so the grant belongs to it) does not pass
// the exit code back.

internal import CoreGraphics
internal import Foundation
internal import WindowCaptureCore

@main
enum WindowCaptureMain {
    static func main() async {
        let code = await run(Array(CommandLine.arguments.dropFirst()))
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
        case .capture(let pid, let outDir, let runs):
            guard preflight() else { return 3 }
            return await capture(pid: pid, outDir: outDir, runs: runs)
        case .compare(let reference, let capture, let outDir):
            return compare(reference: reference, capture: capture, outDir: outDir)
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

    static func capture(pid: Int32, outDir: String, runs: Int) async -> Int32 {
        do {
            try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
            let target = try await ScreenCapture.window(ofPid: pid)
            print(target.summary)
            for run in 1...runs {
                let image = try await ScreenCapture.screenshot(of: target)
                let path = (outDir as NSString).appendingPathComponent("capture-\(run).png")
                try PNGFile.write(image, to: path)
                print("capture-\(run).png \(image.width)x\(image.height) sha256=\(try PNGFile.sha256(of: path))")
            }
            return 0
        } catch {
            printError("error: capture failed: \(error)")
            return 4
        }
    }

    static func compare(reference: String, capture: String, outDir: String) -> Int32 {
        do {
            try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
            let referenceImage = try PNGFile.read(reference)
            let captureImage = try PNGFile.read(capture)
            let sideBySide = (outDir as NSString).appendingPathComponent("side-by-side.png")
            try PNGFile.write(try Composite.sideBySide(referenceImage, captureImage), to: sideBySide)
            print("side-by-side: \(sideBySide)")
            let lhs = try PNGFile.rgba(referenceImage)
            let rhs = try PNGFile.rgba(captureImage)
            for threshold in [0, 8] {
                let diff = try PixelComparison.compare(lhs, rhs, threshold: threshold)
                print(Report.line(diff, threshold: threshold))
            }
            let diff = try PixelComparison.compare(lhs, rhs, threshold: 8)
            let maskPath = (outDir as NSString).appendingPathComponent("diff-mask.png")
            try PNGFile.write(try Composite.diffMask(capture: rhs, diff: diff), to: maskPath)
            print("diff mask (red = channel delta > 8): \(maskPath)")
            return 0
        } catch {
            printError("error: compare failed: \(error)")
            return 4
        }
    }

    static func printError(_ text: String) {
        FileHandle.standardError.write(Data((text + "\n").utf8))
    }
}

enum Report {
    static func line(_ diff: PixelDiff, threshold: Int) -> String {
        let percent = Double(diff.differingPixels) / Double(max(diff.totalPixels, 1)) * 100
        let box = diff.boundingBox.map { "(\($0.minX),\($0.minY))-(\($0.maxX),\($0.maxY))" } ?? "none"
        return "delta > \(threshold): \(diff.differingPixels) of \(diff.totalPixels) px "
            + "(\(String(format: "%.3f", percent)) %), max channel delta \(diff.maxChannelDelta), bbox \(box)"
    }
}
