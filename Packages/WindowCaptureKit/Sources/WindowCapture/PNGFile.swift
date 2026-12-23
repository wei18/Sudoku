// PNGFile — PNG encoding and hashing. No consent needed.

internal import CoreGraphics
internal import CryptoKit
internal import Foundation
internal import ImageIO
internal import UniformTypeIdentifiers

struct EncodedPNG {
    let data: Data
    let width: Int
    let height: Int
}

enum PNGFile {
    struct EncodingError: Error, CustomStringConvertible {
        var description: String { "cannot encode the capture as PNG" }
    }

    static func encode(_ image: CGImage) throws -> EncodedPNG {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            throw EncodingError()
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw EncodingError() }
        return EncodedPNG(data: data as Data, width: image.width, height: image.height)
    }

    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
