// MakeGameApp+Modifiers — universal root-view modifiers (#557 / #513).
//
// Extracted from MakeGameApp.swift to keep that file under the SwiftLint
// file_length ceiling (400). This modifier wraps the returned GameRoot view
// with the theme-tinted ATT priming sheet, presented from this outer view so
// it sits above the full app (not from inside the 50pt banner slot). #557
// review fix: the game's resolved `\.theme` tokens are threaded in as Color
// params so the sheet stays on-theme (Sudoku sage-green, not system blue) —
// MonetizationUI can't read `\.theme`, so colors are injected, mirroring
// BannerSlotView's param pattern. Matches pre-#557 SudokuUI.ATTPrimerSheet
// theming.
//
// #685: the GC-signed-out alert used to live here too, bound to the stable
// `GameRootViewModel` flag. That worked for the flag's *storage* but not its
// *presentation* — this helper is called exactly once from the plain
// `makeGameApp` function, never from inside a SwiftUI View's own `body`, so
// the Observable flag flip never got picked back up by the render graph
// (confirmed via instrumented sim repro). The alert now lives directly in
// `GameRoot.body`, alongside the `fullScreenCover` binding that already
// worked via the same @Observable-flag pattern — see `GameRoot.swift`.
//
// #1054: DEBUG macOS builds also get the capture-window hook for the
// ScreenCaptureKit glass probe (`UITestMacCaptureWindow.swift`).
//
// #1131 / #1133 / #1132: the app root's live-motion opt-ins (loading shimmer,
// G4 cluster entrance fade, thumbnail-to-board zoom) are switched on here,
// side by side.

internal import SwiftUI
internal import GameShellUI
internal import MonetizationUI

extension View {
    /// Applies what every game's root view carries: the live-motion
    /// environment (#1131 / #1133 / #1132) and the theme-tinted ATT primer sheet.
    /// See file header for the #557 rationale.
    @MainActor
    func universalRootModifiers(
        theme: any Theme,
        attPrimer: ATTPrimerCoordinator
    ) -> some View {
        self
            #if DEBUG && os(macOS)
            // #1054 R1 phase 1: DEBUG-only capture-window hook for the
            // ScreenCaptureKit glass probe; a no-op without its launch argument.
            .uitestMacCaptureWindow()
            #endif
            // #1131 / #1133 / #1132: the app composition root is the ONLY place
            // motion goes live; leaf views default to `.frozen` / `.settled` /
            // `.inert` so snapshots/captures stay deterministic (see
            // `ShimmerClock`, `BoardControlClusterEntranceMode`,
            // `BoardZoomMode`). Not in
            // GameRoot: tests host that. This wraps `GameRoot`, so board
            // covers and pushed boards inherit both.
            .environment(\.shimmerClock, .live)
            .environment(\.boardControlClusterEntranceMode, .live)
            .environment(\.boardZoomMode, .live)
            .attPrimerSheet(
                attPrimer,
                accentColor: theme.accent.primary.resolved,
                primaryTextColor: theme.text.primary.resolved,
                secondaryTextColor: theme.text.secondary.resolved,
                backgroundColor: theme.surface.background.resolved,
                // #797 (CR round 2): explicit AA-passing ink for the label on
                // the accent-filled Continue CTA (the default white fails in
                // dark mode on both apps' ramps) — see the on-accent-ink
                // contract on `SurfaceTokens.primary` (GameShellUI).
                onAccentColor: theme.surface.primary.resolved
            )
    }
}
