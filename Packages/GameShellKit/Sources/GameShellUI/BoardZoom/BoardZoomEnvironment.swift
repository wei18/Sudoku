// BoardZoomEnvironment — #1132: the environment seams and modifiers for the
// thumbnail-to-board zoom. iOS only: `.zoom` is unavailable on macOS, where the
// board stays a push.

public import SwiftUI

/// Whether boards zoom out of their thumbnail.
///
/// DETERMINISM CONTRACT: the default `.inert` leaves rendering as it shipped
/// before #1132. Only the app composition root (`makeGameApp`) opts into
/// `.live`. Same contract as `BoardControlClusterEntranceMode`. It does not
/// gate opening: on iOS a card open skips the path in either mode.
public enum BoardZoomMode: Sendable, Equatable {
    case inert
    case live
}

private struct BoardZoomModeKey: EnvironmentKey {
    static let defaultValue = BoardZoomMode.inert
}

private struct BoardZoomNamespaceKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

private struct OpenBoardKey: EnvironmentKey {
    static let defaultValue = BoardZoomOpener()
}

public extension EnvironmentValues {
    /// See `BoardZoomMode` for the determinism contract. Default `.inert`.
    var boardZoomMode: BoardZoomMode {
        get { self[BoardZoomModeKey.self] }
        set { self[BoardZoomModeKey.self] = newValue }
    }

    /// The app root's namespace, shared by the thumbnails and the board cover.
    var boardZoomNamespace: Namespace.ID? {
        get { self[BoardZoomNamespaceKey.self] }
        set { self[BoardZoomNamespaceKey.self] = newValue }
    }

    /// Wraps a hub tap that pushes a board (only a board: see
    /// `BoardZoomOpener`), so the root can present it from its source.
    var openBoard: BoardZoomOpener {
        get { self[OpenBoardKey.self] }
        set { self[OpenBoardKey.self] = newValue }
    }
}

public extension View {
    /// Marks a thumbnail as the place its board zooms out of.
    func boardZoomSource(_ id: BoardZoomSourceID) -> some View {
        modifier(BoardZoomSourceModifier(id: id))
    }

    /// Applied to the board cover's content. A `nil` source leaves it a plain
    /// cover.
    func boardZoomDestination(source: BoardZoomSourceID?) -> some View {
        modifier(BoardZoomDestinationModifier(source: source))
    }
}

private struct BoardZoomSourceModifier: ViewModifier {
    let id: BoardZoomSourceID

    #if os(iOS)
    @Environment(\.boardZoomMode) private var mode
    @Environment(\.boardZoomNamespace) private var namespace

    func body(content: Content) -> some View {
        if mode == .live, let namespace {
            content.matchedTransitionSource(id: id, in: namespace)
        } else {
            content
        }
    }
    #else
    func body(content: Content) -> some View {
        content
    }
    #endif
}

private struct BoardZoomDestinationModifier: ViewModifier {
    let source: BoardZoomSourceID?

    #if os(iOS)
    @Environment(\.boardZoomMode) private var mode
    @Environment(\.boardZoomNamespace) private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let plan = BoardZoomMotionPlan.plan(source: source, mode: mode, reduceMotion: reduceMotion)
        Group {
            if let namespace, case .systemZoom(let id) = plan {
                content.navigationTransition(.zoom(sourceID: id, in: namespace))
            } else {
                content
            }
        }
        // The zoom adds swipe-to-dismiss, which would close a running game
        // around the pause / leave flow. Outside the branch so it holds for any
        // source.
        .interactiveDismissDisabled()
    }
    #else
    func body(content: Content) -> some View {
        content
    }
    #endif
}
