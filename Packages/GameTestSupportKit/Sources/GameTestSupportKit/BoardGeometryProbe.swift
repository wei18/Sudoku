// BoardGeometryProbe — reads a layout number a rendered view publishes through
// a preference, for tests that pin layout numbers (#1121). Generic over the
// key so this package keeps zero dependencies.
//
// The accessibility tree is empty under headless `swift test`, so reading the
// cells' accessibility frames does not work here; a preference does.

#if canImport(AppKit)
public import AppKit
public import SwiftUI

/// Hosts `view` in an offscreen `NSHostingView` of `size`, lets one round of
/// geometry-driven state settle, and returns the last value `view` published
/// for `key`.
///
/// The view is never put in a window, so nothing is ordered front.
///
/// - Returns: `nil` when nothing in `view` published `key`.
@MainActor
public func renderedPreference<Key: PreferenceKey>(
    _ key: Key.Type,
    of view: some View,
    size: CGSize
) -> Key.Value? where Key.Value: Equatable & Sendable {
    let box = PreferenceBox<Key.Value>()
    let host = NSHostingView(rootView: view
        .frame(width: size.width, height: size.height)
        .onPreferenceChange(key) { value in
            MainActor.assumeIsolated { box.value = value }
        })
    host.sizingOptions = []
    host.frame = CGRect(origin: .zero, size: size)
    // Several passes: the first reports the screen's size through
    // `onGeometryChange`, the second lays out with the state that set.
    for _ in 0..<3 {
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }
    return box.value
}

@MainActor
private final class PreferenceBox<Value> {
    var value: Value?
}
#endif
