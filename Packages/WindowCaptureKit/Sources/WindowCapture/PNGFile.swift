// PNGFile + Composite — PNG I/O and the two comparison images. No consent needed.

internal import CoreGraphics
internal import CryptoKit
internal import Foundation
internal import ImageIO
internal import UniformTypeIdentifiers
internal import WindowCaptureCore

enum ImageFileError: Error, CustomStringConvertible {
    case unreadable(String)
    case unwritable(String)
    case noContext

    var description: String {
        switch self {
        case .unreadable(let path): "cannot read image: \(path)"
        case .unwritable(let path): "cannot write PNG: \(path)"
        case .noContext: "cannot create a bitmap context"
        }
    }
}

enum PNGFile {
    static func read(_ path: String) throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw ImageFileError.unreadable(path)
        }
        return image
    }

    static func write(_ image: CGImage, to path: String) throws {
        let url = URL(fileURLWithPath: path) as CFURL
        guard let destination = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil) else {
            throw ImageFileError.unwritable(path)
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw ImageFileError.unwritable(path) }
    }

    static func sha256(of path: String) throws -> String {
        let digest = SHA256.hash(data: try Data(contentsOf: URL(fileURLWithPath: path)))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// Decodes `image` to RGBA8 in sRGB, so a Display P3 screenshot and an sRGB
    /// capture are compared in one color space.
    static func rgba(_ image: CGImage) throws -> RGBAImage {
        let context = try Composite.context(width: image.width, height: image.height)
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard let data = context.data else { throw ImageFileError.noContext }
        let count = image.width * image.height * 4
        let pixels = [UInt8](UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: count))
        return RGBAImage(width: image.width, height: image.height, pixels: pixels)
    }
}

enum Composite {
    static let gap = 40

    static func context(width: Int, height: Int) throws -> CGContext {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: width * 4,
                  space: space,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { throw ImageFileError.noContext }
        return context
    }

    /// Reference on the left, capture on the right, on a mid-grey canvas.
    static func sideBySide(_ reference: CGImage, _ capture: CGImage) throws -> CGImage {
        let width = reference.width + gap + capture.width
        let height = max(reference.height, capture.height)
        let context = try context(width: width, height: height)
        context.setFillColor(CGColor(gray: 0.5, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.draw(reference, in: CGRect(x: 0, y: height - reference.height, width: reference.width, height: reference.height))
        context.draw(
            capture,
            in: CGRect(x: reference.width + gap, y: height - capture.height, width: capture.width, height: capture.height)
        )
        guard let image = context.makeImage() else { throw ImageFileError.noContext }
        return image
    }

    /// The capture at one third brightness, with differing pixels in pure red.
    static func diffMask(capture: RGBAImage, diff: PixelDiff) throws -> CGImage {
        let context = try context(width: capture.width, height: capture.height)
        guard let data = context.data else { throw ImageFileError.noContext }
        let out = data.assumingMemoryBound(to: UInt8.self)
        for index in 0..<(capture.width * capture.height) {
            let base = index * 4
            if diff.mask[index] {
                out[base] = 255
                out[base + 1] = 0
                out[base + 2] = 0
            } else {
                for channel in 0..<3 { out[base + channel] = capture.pixels[base + channel] / 3 }
            }
            out[base + 3] = 255
        }
        guard let image = context.makeImage() else { throw ImageFileError.noContext }
        return image
    }
}
