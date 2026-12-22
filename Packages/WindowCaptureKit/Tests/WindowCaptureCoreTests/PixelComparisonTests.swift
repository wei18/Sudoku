import Testing
@testable import WindowCaptureCore

@Suite("PixelComparison.compare")
struct PixelComparisonTests {

    /// A width × height RGBA8 image filled with one grey value.
    private func image(width: Int, height: Int, grey: UInt8 = 100) -> RGBAImage {
        RGBAImage(width: width, height: height, pixels: [UInt8](repeating: grey, count: width * height * 4))
    }

    private func setting(_ image: RGBAImage, col: Int, row: Int, red: UInt8) -> RGBAImage {
        var pixels = image.pixels
        pixels[(row * image.width + col) * 4] = red
        return RGBAImage(width: image.width, height: image.height, pixels: pixels)
    }

    @Test func identicalImagesHaveNoDifference() throws {
        let base = image(width: 4, height: 3)
        let result = try PixelComparison.compare(base, base)
        #expect(result.differingPixels == 0)
        #expect(result.maxChannelDelta == 0)
        #expect(result.boundingBox == nil)
        #expect(result.totalPixels == 12)
    }

    @Test func countsDifferingPixelsAndTheirBoundingBox() throws {
        let base = image(width: 5, height: 4)
        let changed = setting(setting(base, col: 1, row: 1, red: 130), col: 3, row: 2, red: 90)
        let result = try PixelComparison.compare(base, changed)
        #expect(result.differingPixels == 2)
        #expect(result.maxChannelDelta == 30)
        #expect(result.boundingBox == PixelBox(minX: 1, minY: 1, maxX: 3, maxY: 2))
    }

    @Test func thresholdIgnoresSmallDeltas() throws {
        let base = image(width: 2, height: 2)
        let changed = setting(base, col: 0, row: 0, red: 104)
        #expect(try PixelComparison.compare(base, changed, threshold: 4).differingPixels == 0)
        #expect(try PixelComparison.compare(base, changed, threshold: 3).differingPixels == 1)
    }

    @Test func differentSizesAreAnError() {
        #expect(throws: PixelComparisonError.sizeMismatch(reference: "4x3", capture: "3x4")) {
            try PixelComparison.compare(image(width: 4, height: 3), image(width: 3, height: 4))
        }
    }

    @Test func maskMarksExactlyTheDifferingPixels() throws {
        let base = image(width: 3, height: 1)
        let changed = setting(base, col: 2, row: 0, red: 0)
        let mask = try PixelComparison.compare(base, changed).mask
        #expect(mask == [false, false, true])
    }
}
