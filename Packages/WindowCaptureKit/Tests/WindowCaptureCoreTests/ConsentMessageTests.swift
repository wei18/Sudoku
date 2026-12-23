import Testing
@testable import WindowCaptureCore

@Suite("ConsentMessage")
struct ConsentMessageTests {

    @Test func namesTheBundleToGrantAndTheSettingsPane() {
        let text = ConsentMessage.missing(
            bundleIdentifier: "com.wei18.glass-probe-capture",
            bundlePath: "/repo/build/mac-glass-probe/GlassProbeCapture.app"
        )
        #expect(text.contains("Screen Recording"))
        #expect(text.contains("com.wei18.glass-probe-capture"))
        #expect(text.contains("/repo/build/mac-glass-probe/GlassProbeCapture.app"))
        #expect(text.contains("Privacy & Security"))
        #expect(text.contains("not to Terminal"))
        #expect(!text.contains("not running from the dedicated app bundle"))
    }

    /// Outside an app bundle, TCC attributes the request to the parent
    /// terminal, so a grant would land on Terminal. The message must say so.
    @Test func warnsWhenNotRunningFromTheDedicatedBundle() {
        let text = ConsentMessage.missing(bundleIdentifier: nil, bundlePath: "/usr/local/bin")
        #expect(text.contains("not running from the dedicated app bundle"))
        #expect(text.contains("mise run probe:mac_glass capture"))
    }

    @Test func alertPendingNamesTheTimeoutAndTheAlert() {
        let text = ConsentMessage.alertPending(seconds: 15)
        #expect(text.contains("15 s"))
        #expect(text.contains("confirmation alert"))
    }
}
