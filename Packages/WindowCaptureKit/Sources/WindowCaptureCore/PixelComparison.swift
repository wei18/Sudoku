// PixelComparison — pixel diff of a manual reference screenshot and a probe
// capture of the same window, both decoded to RGBA8.

/// A decoded image: `pixels` holds `width * height` RGBA8 quadruples, row-major.
public struct RGBAImage: Equatable, Sendable {
    public let width: Int
    public let height: Int
    public let pixels: [UInt8]

    public init(width: Int, height: Int, pixels: [UInt8]) {
        self.width = width
        self.height = height
        self.pixels = pixels
    }
}

/// Inclusive pixel bounds.
public struct PixelBox: Equatable, Sendable {
    public let minX: Int
    public let minY: Int
    public let maxX: Int
    public let maxY: Int
}

public struct PixelDiff: Equatable, Sendable {
    public let totalPixels: Int
    public let differingPixels: Int
    public let maxChannelDelta: Int
    public let boundingBox: PixelBox?
    /// One flag per pixel, row-major: true where the pixel differs.
    public let mask: [Bool]
}

public enum PixelComparison {
    /// A pixel differs when any channel differs by more than `threshold`.
    public static func compare(
        _ reference: RGBAImage,
        _ capture: RGBAImage,
        threshold: Int = 0
    ) throws(PixelComparisonError) -> PixelDiff {
        guard reference.width == capture.width, reference.height == capture.height else {
            throw .sizeMismatch(
                reference: "\(reference.width)x\(reference.height)",
                capture: "\(capture.width)x\(capture.height)"
            )
        }
        let total = reference.width * reference.height
        var mask = [Bool](repeating: false, count: total)
        var differing = 0
        var maxDelta = 0
        var box: PixelBox?
        for index in 0..<total {
            var pixelDelta = 0
            for channel in 0..<4 {
                let lhs = Int(reference.pixels[index * 4 + channel])
                let rhs = Int(capture.pixels[index * 4 + channel])
                pixelDelta = max(pixelDelta, abs(lhs - rhs))
            }
            maxDelta = max(maxDelta, pixelDelta)
            guard pixelDelta > threshold else { continue }
            mask[index] = true
            differing += 1
            let col = index % reference.width
            let row = index / reference.width
            box = PixelBox(
                minX: min(box?.minX ?? col, col),
                minY: min(box?.minY ?? row, row),
                maxX: max(box?.maxX ?? col, col),
                maxY: max(box?.maxY ?? row, row)
            )
        }
        return PixelDiff(
            totalPixels: total,
            differingPixels: differing,
            maxChannelDelta: maxDelta,
            boundingBox: box,
            mask: mask
        )
    }
}

public enum PixelComparisonError: Error, Equatable, Sendable, CustomStringConvertible {
    case sizeMismatch(reference: String, capture: String)

    public var description: String {
        switch self {
        case .sizeMismatch(let reference, let capture):
            "size mismatch: reference \(reference) px, capture \(capture) px. "
                + "Take the reference of the window launched with `-uitest-mac-capture-window onscreen`, "
                + "without its shadow (hold Option when you click), on the same display scale."
        }
    }
}
