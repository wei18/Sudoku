// The zoom source seam must not move a pixel: hub snapshots render cards
// through it. macOS compiles the modifier to a pass-through; this pins that.

import SwiftUI
import Testing
@testable import GameShellUI
#if canImport(AppKit)
import AppKit

private struct Sample: View {
    let applySource: Bool
    @Namespace private var namespace

    var body: some View {
        if applySource {
            tile.boardZoomSource(.daily("p1"))
                .environment(\.boardZoomNamespace, namespace)
        } else {
            tile
        }
    }

    private var tile: some View {
        Text("123")
            .font(.title)
            .foregroundStyle(Color.black)
            .padding(8)
    }
}

@Suite("BoardZoom source rendering (#1132)")
@MainActor
struct BoardZoomRenderTests {

    private static func render<V: View>(_ view: V) throws -> [UInt8] {
        let host = NSHostingView(rootView: view.background(Color.white))
        host.appearance = NSAppearance(named: .aqua)
        host.frame = CGRect(x: 0, y: 0, width: 200, height: 80)
        host.layoutSubtreeIfNeeded()
        let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        let data = try #require(rep.bitmapData)
        return Array(UnsafeBufferPointer(start: data, count: rep.bytesPerRow * rep.pixelsHigh))
    }

    @Test("a source with a namespace renders exactly as without the modifier")
    func sourceIsPixelIdentical() throws {
        #expect(try Self.render(Sample(applySource: true)) == Self.render(Sample(applySource: false)))
    }
}
#endif
