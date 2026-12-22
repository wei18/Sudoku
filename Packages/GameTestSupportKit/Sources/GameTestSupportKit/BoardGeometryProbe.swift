// BoardGeometryProbe — reads a layout number a rendered view publishes through
// a preference, for tests that pin layout numbers (#1121). Generic over the
// key so this package keeps zero dependencies.
//
// The accessibility tree is empty under headless `swift test`, so reading the
// cells' accessibility frames does not work here; a preference does.

#if canImport(AppKit)
public import AppKit
public import SwiftUI

/// Hosts `view` in an offscreen `NSHostingView` of `size`, lets geometry-driven
/// state settle, and returns the value `view` published for `key`.
///
/// Settling waits for the value to come back the same twice in a row rather
/// than for a fixed time, so a slow machine takes more rounds instead of
/// returning a value from before the state change.
///
/// The view is never put in a window, so nothing is ordered front.
///
/// - Returns: the settled value, which is the key's default when nothing
///   published one; `nil` when the value never repeated (it kept changing).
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
    var previous: Key.Value?
    // At least two rounds before a repeat counts, so a value from before the
    // view's own state change cannot pass as settled.
    for round in 0..<maxSettleRounds {
        settleRound(host)
        let current = box.value ?? Key.defaultValue
        if round >= 1, current == previous { return current }
        previous = current
    }
    return nil
}

/// Lays a hosted view out for two rounds, turning the run loop in between,
/// before a snapshot. A view that measures itself (`onGeometryChange`) and
/// switches layout needs one round to report and one to lay out with the
/// result. This is a fixed count, not a settle check: pair a snapshot with a
/// `renderedPreference` test, which does wait for a stable value.
@MainActor
public func settleLayout(_ view: NSView) {
    for _ in 0..<2 {
        settleRound(view)
    }
}

private let maxSettleRounds = 10

@MainActor
private func settleRound(_ view: NSView) {
    view.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    view.layoutSubtreeIfNeeded()
}

@MainActor
private final class PreferenceBox<Value> {
    var value: Value?
}
#endif
