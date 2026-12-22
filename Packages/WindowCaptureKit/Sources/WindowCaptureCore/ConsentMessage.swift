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
                session that runs in that terminal. Run the capture through `mise run probe:mac_glass capture`, which \
                launches the dedicated GlassProbeCapture.app bundle.
                """
        }
        return """
            error: Screen Recording consent is missing for \(bundleIdentifier).
            Nothing was captured and no consent prompt was shown.
            To grant it (owner, once, at the keyboard):
              1. Open System Settings > Privacy & Security > Screen Recording.
              2. Click +, press Cmd-Shift-G, and add: \(bundlePath)
              3. Turn its switch on. Grant it to this app only, not to Terminal.
            Then re-run: mise run probe:mac_glass capture
            (This check reflects the bundle's own grant only when the bundle is launched with `open`, as that task does.)
            """
    }

    /// Printed when the window list does not arrive in time even though the
    /// preflight passed: macOS can still hold a re-confirmation alert.
    public static func alertPending(seconds: Int) -> String {
        """
        error: the window list did not arrive within \(seconds) s although the consent preflight passed.
        macOS may be showing a Screen Recording confirmation alert that nobody has answered.
        Owner: answer the alert (or re-check System Settings > Privacy & Security > Screen Recording), then re-run.
        """
    }
}
