// ConsentMessage — what the tool prints when Screen Recording consent is absent.
//
// The tool never asks for consent (`CGRequestScreenCaptureAccess` would block on
// a prompt nobody answers). It says what is missing and how the owner grants it.

public enum ConsentMessage {
    public static func missing(bundleIdentifier: String?, bundlePath: String) -> String {
        guard let bundleIdentifier else {
            return """
                error: Screen Recording consent is missing, and this process is not running from the dedicated app bundle.
                macOS attributes the request to the parent app (for example Terminal), so a grant here would cover every \
                session that runs in that terminal. Run the capture through `mise run probe:mac_glass`, which launches \
                the dedicated GlassProbeCapture.app bundle.
                """
        }
        return """
            error: Screen Recording consent is missing for \(bundleIdentifier).
            Nothing was captured and no consent prompt was shown.
            To grant it (owner, once, at the keyboard):
              1. Open System Settings > Privacy & Security > Screen Recording.
              2. Click +, press Cmd-Shift-G, and add: \(bundlePath)
              3. Turn its switch on. Grant it to this app only, not to Terminal.
            Then re-run: mise run probe:mac_glass
            """
    }
}
