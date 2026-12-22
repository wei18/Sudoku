// DisplayGeometry — whether a window is off screen, decided by geometry.
//
// `SCWindow.isOnScreen` and `kCGWindowIsOnscreen` report whether the window is
// ordered in, not whether it overlaps a display, so they cannot tell an
// off-screen window from a visible one.

public import CoreGraphics

public enum DisplayGeometry {
    /// True when `windowFrame` overlaps any of `displayBounds`. Both are in the
    /// global display coordinate space (`CGDisplayBounds`, `SCWindow.frame`).
    public static func overlapsAnyDisplay(_ windowFrame: CGRect, displayBounds: [CGRect]) -> Bool {
        displayBounds.contains { $0.intersects(windowFrame) }
    }
}
