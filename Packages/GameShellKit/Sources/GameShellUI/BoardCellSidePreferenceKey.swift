// BoardCellSidePreferenceKey — #1121, published by both games' boards.
//
// The cell side a board actually rendered with. Nothing in the apps reads it;
// tests read it to pin measured layout numbers (the narrow Mac fallback's
// chrome constants) against a real render. Under headless `swift test` the
// accessibility tree is empty, so a published value is the only way a test
// can see where the board landed.
//
// Kept out of GameShellUI's public surface with `@_spi(BoardGeometry)`: only
// the two boards that publish it and the tests that read it import that SPI.
// It changes no behaviour; no app code reads it.
public import SwiftUI

/// The side of one board cell as rendered, in points. `0` when no board is
/// on screen.
@_spi(BoardGeometry)
public struct BoardCellSidePreferenceKey: PreferenceKey {
    public static let defaultValue: CGFloat = 0

    public static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}
