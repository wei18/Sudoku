// BoardControlClusterEntranceRenderTests — #1133: rendered pins for the G4
// entrance seam's determinism contract.
//
// Offscreen NSHostingView captures compared pixel-for-pixel against the same
// content with no entrance modifiers at all (what shipped before #1133).
//
// The `.live` path (scope latches on appear, fade ends opaque) is NOT pinned
// here: it needs the main run loop turning, and spinning it inside `swift
// test` either holds the main actor long enough to fail other suites' timing
// tests or, awaited in slices, never latched. A simulator check owns it.

import SwiftUI
import Testing
@testable import GameShellUI
#if canImport(AppKit)
import AppKit

@Suite("BoardControlCluster entrance rendering (#1133)")
@MainActor
struct BoardControlClusterEntranceRenderTests {

    private static func sample() -> some View {
        HStack(spacing: 8) {
            Text("1")
            Text("2")
            Text("3")
        }
        .font(.title)
        .foregroundStyle(Color.black)
        .padding(8)
    }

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

    @Test("a cluster with no scope above it renders exactly as shipped")
    func noScopeIsOpaque() throws {
        let shipped = try Self.render(Self.sample())
        #expect(try Self.render(Self.sample().boardControlClusterEntrance()) == shipped)
    }

    @Test("a board scope in the default settled mode renders exactly as shipped")
    func settledScopeIsOpaque() throws {
        let shipped = try Self.render(Self.sample())
        let scoped = try Self.render(
            Self.sample().boardControlClusterEntrance().boardControlClusterEntranceScope()
        )
        #expect(scoped == shipped)
    }

    /// Positive control: the cluster really renders the scope's latch, so the
    /// two tests above are not passing because the modifier does nothing.
    @Test("a not-yet-entered latch hides the cluster")
    func notEnteredHides() throws {
        let shipped = try Self.render(Self.sample())
        let blank = try Self.render(Self.sample().opacity(0))
        let hidden = try Self.render(
            Self.sample().boardControlClusterEntrance()
                .environment(\.boardControlClusterHasEntered, false)
        )
        #expect(hidden != shipped)
        #expect(hidden == blank)
    }
}
#endif
