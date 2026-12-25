// LoadingPlaceholderRenderTests — #1131: rendered pins for `.loadingPlaceholder`.
//
// Offscreen NSHostingView captures compared pixel-for-pixel against the plain
// `.redacted(reason: .placeholder)` the app shipped before the shimmer.

import SwiftUI
import Testing
@testable import GameShellUI
#if canImport(AppKit)
import AppKit

@Suite("LoadingPlaceholder rendering (#1131)")
@MainActor
struct LoadingPlaceholderRenderTests {

    private static func sample() -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Current streak 12 days")
            Text("Best 30")
            Text("Last played yesterday")
        }
        .foregroundStyle(Color.black)
        .padding(8)
    }

    private static func render<V: View>(_ view: V, background: Color = .white) throws -> [UInt8] {
        let host = NSHostingView(rootView: view.background(background))
        host.appearance = NSAppearance(named: .aqua)
        host.frame = CGRect(x: 0, y: 0, width: 240, height: 120)
        host.layoutSubtreeIfNeeded()
        let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        let data = try #require(rep.bitmapData)
        return Array(UnsafeBufferPointer(start: data, count: rep.bytesPerRow * rep.pixelsHigh))
    }

    private static func differingPixelFraction(_ lhs: [UInt8], _ rhs: [UInt8]) -> Double {
        let differing = zip(lhs, rhs).filter { $0 != $1 }.count
        return Double(differing) / Double(max(lhs.count, 1))
    }

    private static func plainRedacted(background: Color = .white) throws -> [UInt8] {
        try render(sample().redacted(reason: .placeholder), background: background)
    }

    /// Pins "Reduce Motion stays exactly as shipped": with Reduce Motion on,
    /// neither a pinned nor a live clock draws anything over the redaction.
    @Test func reduceMotionStaysExactlyAsShipped() throws {
        let shipped = try Self.plainRedacted()
        let pinned = try Self.render(
            Self.sample().loadingPlaceholder(true)
                .environment(\.shimmerReduceMotionOverride, true)
                .environment(\.shimmerClock, .pinned(progress: 0.5))
        )
        let live = try Self.render(
            Self.sample().loadingPlaceholder(true)
                .environment(\.shimmerReduceMotionOverride, true)
                .environment(\.shimmerClock, .live)
        )
        #expect(pinned == shipped)
        #expect(live == shipped)
    }

    /// The default (frozen) clock draws no band, so captures are deterministic
    /// by construction.
    @Test func defaultFrozenClockRendersThePlainPlaceholder() throws {
        let frozen = try Self.render(
            Self.sample().loadingPlaceholder(true)
                .environment(\.shimmerReduceMotionOverride, false)
        )
        #expect(frozen == (try Self.plainRedacted()))
    }

    @Test func inactiveRendersTheUnredactedContent() throws {
        let inactive = try Self.render(
            Self.sample().loadingPlaceholder(false)
                .environment(\.shimmerReduceMotionOverride, false)
                .environment(\.shimmerClock, .pinned(progress: 0.5))
        )
        #expect(inactive == (try Self.render(Self.sample())))
    }

    /// Probe sanity (1): the plain redaction really differs from the content,
    /// so the equality pins above are not comparing two blank bitmaps.
    @Test func redactionProbeIsNotBlind() throws {
        let fraction = Self.differingPixelFraction(try Self.plainRedacted(), try Self.render(Self.sample()))
        #expect(fraction > 0.01, "redaction changed only \(fraction) of the bytes — probe is blind")
    }

    /// Probe sanity (2): with the band allowed, the render differs from plain.
    @Test func pinnedBandIsVisible() throws {
        let band = try Self.render(
            Self.sample().loadingPlaceholder(true)
                .environment(\.shimmerReduceMotionOverride, false)
                .environment(\.shimmerClock, .pinned(progress: 0.5))
        )
        let fraction = Self.differingPixelFraction(band, try Self.plainRedacted())
        #expect(fraction > 0, "band left no pixels — probe is blind")
    }
}
#endif
