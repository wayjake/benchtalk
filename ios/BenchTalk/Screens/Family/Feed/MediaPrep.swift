import AVFoundation
import CoreTransferable
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A picked photo or video, ready to upload: the file itself and its two
/// smaller copies, as the web makes them (app/utils/media-derivatives.client.ts):
/// a 1280px JPEG at 0.82 and a 400px JPEG at 0.75, of the first frame for a
/// video. Every file is on disk, in the app's temporary folder.
nonisolated struct PreparedMedia: Sendable, Equatable {
    enum Kind: Sendable, Equatable { case image, video }

    struct Part: Sendable, Equatable {
        let file: URL
        let name: String
        let type: String
        let size: Int
    }

    let kind: Kind
    let original: Part
    /// The 1280px and 400px copies; nil when making them failed (the post still goes, showing the original)
    let display: Part?
    let thumb: Part?
    /// The 1280px copy's size
    let width: Int?
    let height: Int?

    var parts: [Part] { [original] + [display, thumb].compactMap { $0 } }
}

nonisolated enum MediaPrep {
    static let displayEdge = 1280
    static let thumbEdge = 400
    static let displayQuality = 0.82
    static let thumbQuality = 0.75
    /// Photos go up as JPEG, which every browser shows (an iPhone's HEIC isn't)
    static let originalQuality = 0.9
    /// Just past 0: the first frame, as the web takes it
    static let videoFrameAt = 0.1

    enum Failure: Error { case unreadable }

    /// A photo's data (HEIC, JPEG, PNG...) as a JPEG original and its copies.
    static func image(_ data: Data, name: String) throws -> PreparedMedia {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let full = scaled(source, edge: nil),
              let fullJPEG = jpeg(full, quality: originalQuality) else { throw Failure.unreadable }
        let base = baseName(name)
        let original = try write(fullJPEG, name: "\(base).jpg", type: "image/jpeg")
        let display = scaled(source, edge: displayEdge)
        let copies = display.flatMap { copiesOf($0, base: base) }
        return PreparedMedia(kind: .image, original: original, display: copies?.display, thumb: copies?.thumb,
                             width: copies == nil ? nil : display?.width, height: copies == nil ? nil : display?.height)
    }

    /// A video file (H.264, from the picker's compatible encoding) and the copies of its first frame.
    static func video(_ file: URL) async throws -> PreparedMedia {
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        let size = (attributes[.size] as? NSNumber)?.intValue ?? 0
        guard size > 0 else { throw Failure.unreadable }
        let type = UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? "video/mp4"
        let original = PreparedMedia.Part(file: file, name: file.lastPathComponent, type: type.hasPrefix("video/") ? type : "video/mp4", size: size)

        // A poster isn't worth failing the post over: without one it shows the video's own first frame
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: file))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: displayEdge, height: displayEdge)
        let frame = try? await generator.image(at: CMTime(seconds: videoFrameAt, preferredTimescale: 600)).image
        let copies = frame.flatMap { copiesOf($0, base: baseName(file.lastPathComponent)) }
        return PreparedMedia(kind: .video, original: original, display: copies?.display, thumb: copies?.thumb,
                             width: copies == nil ? nil : frame?.width, height: copies == nil ? nil : frame?.height)
    }

    /// The 1280px picture as is, and a 400px one from it.
    private static func copiesOf(_ display: CGImage, base: String) -> (display: PreparedMedia.Part, thumb: PreparedMedia.Part)? {
        guard let displayJPEG = jpeg(display, quality: displayQuality),
              let small = CGImageSourceCreateWithData(displayJPEG as CFData, nil).flatMap({ scaled($0, edge: thumbEdge) }),
              let thumbJPEG = jpeg(small, quality: thumbQuality),
              let displayPart = try? write(displayJPEG, name: "\(base)-1280.jpg", type: "image/jpeg"),
              let thumbPart = try? write(thumbJPEG, name: "\(base)-400.jpg", type: "image/jpeg") else { return nil }
        return (displayPart, thumbPart)
    }

    /// The picture upright, with its longest edge at most `edge` (never enlarged); nil = full size.
    static func scaled(_ source: CGImageSource, edge: Int?) -> CGImage? {
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = props[kCGImagePropertyPixelWidth] as? Int, let height = props[kCGImagePropertyPixelHeight] as? Int else { return nil }
        let longest = max(width, height)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: min(edge ?? longest, longest),
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    static func jpeg(_ image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    /// "IMG_0042.HEIC" → "IMG_0042"; never empty.
    static func baseName(_ name: String) -> String {
        let base = (name as NSString).deletingPathExtension.trimmingCharacters(in: .whitespaces)
        return base.isEmpty ? "media" : base
    }

    private static func write(_ data: Data, name: String, type: String) throws -> PreparedMedia.Part {
        let folder = FileManager.default.temporaryDirectory.appending(path: "compose-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: name)
        try data.write(to: file)
        return PreparedMedia.Part(file: file, name: name, type: type, size: data.count)
    }
}

/// A picked video, copied out of the photo library into the temporary folder.
nonisolated struct PickedMovie: Transferable {
    let file: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.file)
        } importing: { received in
            let folder = FileManager.default.temporaryDirectory.appending(path: "compose-\(UUID().uuidString)", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let copy = folder.appending(path: received.file.lastPathComponent)
            try FileManager.default.copyItem(at: received.file, to: copy)
            return PickedMovie(file: copy)
        }
    }
}

/// A file as the body of a multipart upload, written to disk so a 1 GB video
/// never has to fit in memory.
nonisolated enum MultipartFile {
    static func write(_ part: PreparedMedia.Part, field: String, boundary: String) throws -> URL {
        let body = FileManager.default.temporaryDirectory.appending(path: "upload-\(UUID().uuidString)")
        FileManager.default.createFile(atPath: body.path, contents: nil)
        let out = try FileHandle(forWritingTo: body)
        defer { try? out.close() }
        let name = part.name.replacingOccurrences(of: "\"", with: "")
        try out.write(contentsOf: Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(field)\"; filename=\"\(name)\"\r\nContent-Type: \(part.type)\r\n\r\n".utf8))
        let input = try FileHandle(forReadingFrom: part.file)
        defer { try? input.close() }
        while let chunk = try input.read(upToCount: 1 << 20), !chunk.isEmpty {
            try out.write(contentsOf: chunk)
        }
        try out.write(contentsOf: Data("\r\n--\(boundary)--\r\n".utf8))
        return body
    }
}
