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
/// - Returns: `nil` when nothing in `view` published a value other than the
///   key's default, or when the value never settled.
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
    for _ in 0..<maxSettleRounds {
        settleRound(host)
        if let current = box.value, current == previous {
            return current == Key.defaultValue ? nil : current
        }
        previous = box.value
    }
    return nil
}

/// Lets a hosted view's geometry-driven state settle before a snapshot: lays
/// it out and turns the run loop until a layout pass changes nothing. A view
/// that measures itself (`onGeometryChange`) and switches layout needs one
/// round to report and one to lay out with the result.
@MainActor
public func settleLayout(_ view: NSView) {
    // At least two rounds: report, then lay out with what was reported.
    for round in 0..<maxSettleRounds {
        settleRound(view)
        if round >= 1, !view.needsLayout { return }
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
