import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A player's photo as the web makes it (makeSquareJpeg in
/// app/utils/media-derivatives.client.ts): the short side scaled to 320px
/// (never enlarged), the middle square cut out, on white, as a JPEG at 0.82.
/// Photos only ever show as small squares, so that's all that's kept.
nonisolated enum PlayerPhoto {
    static let edge = 320
    static let quality = 0.82

    /// The square JPEG, or nil when the data isn't a picture.
    static func square(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = props[kCGImagePropertyPixelWidth] as? Int, let height = props[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0 else { return nil }
        // Upright, with the short side at `edge` (the longest side scales the same way)
        let short = min(width, height)
        let scale = min(1, Double(edge) / Double(short))
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, Int((Double(max(width, height)) * scale).rounded())),
        ]
        guard let scaled = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }

        let side = min(scaled.width, scaled.height)
        guard let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        // White behind a transparent picture, then the middle of it
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        let left = Double(scaled.width - side) / 2
        let bottom = Double(scaled.height - side) / 2
        context.draw(scaled, in: CGRect(x: -left, y: -bottom, width: Double(scaled.width), height: Double(scaled.height)))
        guard let square = context.makeImage() else { return nil }

        let out = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, square, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? out as Data : nil
    }

    enum Failure: Error { case unreadable }

    /// Writes the square to the temporary folder, ready for MultipartFile.
    static func prepare(_ data: Data) throws -> PreparedMedia.Part {
        guard let jpeg = square(data) else { throw Failure.unreadable }
        let folder = FileManager.default.temporaryDirectory.appending(path: "player-photo-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = "photo-\(edge).jpg"
        let file = folder.appending(path: name)
        try jpeg.write(to: file)
        return PreparedMedia.Part(file: file, name: name, type: "image/jpeg", size: jpeg.count)
    }
}
