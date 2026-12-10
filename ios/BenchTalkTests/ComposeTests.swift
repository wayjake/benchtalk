import ImageIO
import UIKit
import XCTest
@testable import BenchTalk

/// Posting (feed.post): the copies made before upload, as the web makes them,
/// the multipart body, and which keys go into the post.
final class ComposeTests: XCTestCase {
    private func photo(width: Int, height: Int) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            UIColor.systemGreen.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }.jpegData(compressionQuality: 0.9)!
    }

    private func size(of file: URL) throws -> CGSize {
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(file as CFURL, nil))
        let props = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        return CGSize(width: props[kCGImagePropertyPixelWidth] as? Int ?? 0, height: props[kCGImagePropertyPixelHeight] as? Int ?? 0)
    }

    func testAPhotoGetsA1280And400Copy() throws {
        let prepared = try MediaPrep.image(photo(width: 3000, height: 2000), name: "IMG_0042.HEIC")
        XCTAssertEqual(prepared.kind, .image)
        XCTAssertEqual(prepared.original.name, "IMG_0042.jpg", "Sent as JPEG, which every browser shows")
        XCTAssertEqual(prepared.original.type, "image/jpeg")
        XCTAssertEqual(try size(of: prepared.original.file), CGSize(width: 3000, height: 2000))
        let display = try XCTUnwrap(prepared.display), thumb = try XCTUnwrap(prepared.thumb)
        XCTAssertEqual(display.name, "IMG_0042-1280.jpg")
        XCTAssertEqual(thumb.name, "IMG_0042-400.jpg")
        XCTAssertEqual(try size(of: display.file).width, 1280)
        XCTAssertEqual(try size(of: thumb.file).width, 400)
        XCTAssertEqual(prepared.width, 1280)
        XCTAssertEqual(prepared.height, Int(try size(of: display.file).height))
        XCTAssertEqual(prepared.parts.map(\.name), ["IMG_0042.jpg", "IMG_0042-1280.jpg", "IMG_0042-400.jpg"], "Asked for in this order")
        XCTAssertEqual(display.size, try Data(contentsOf: display.file).count)
    }

    func testASmallPhotoIsNeverEnlarged() throws {
        let prepared = try MediaPrep.image(photo(width: 300, height: 200), name: "small.png")
        XCTAssertEqual(try size(of: XCTUnwrap(prepared.display).file), CGSize(width: 300, height: 200))
        XCTAssertEqual(try size(of: XCTUnwrap(prepared.thumb).file), CGSize(width: 300, height: 200))
    }

    func testSomethingThatIsntAPictureIsRefused() {
        XCTAssertThrowsError(try MediaPrep.image(Data("not a photo".utf8), name: "x.jpg"))
    }

    func testAVideoKeepsItsFileAndGetsAPoster() async throws {
        // The demo clip: 800x600, 3 seconds (scripts/demo/make-video.swift)
        let demo = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../scripts/demo/assets/feed-video.mp4").standardized
        let copy = FileManager.default.temporaryDirectory.appending(path: "compose-test-\(UUID().uuidString).mp4")
        try FileManager.default.copyItem(at: demo, to: copy)
        let prepared = try await MediaPrep.video(copy)
        XCTAssertEqual(prepared.kind, .video)
        XCTAssertEqual(prepared.original.file, copy, "Uploaded as picked, never re-encoded here")
        XCTAssertEqual(prepared.original.type, "video/mp4")
        XCTAssertEqual(try size(of: XCTUnwrap(prepared.display).file), CGSize(width: 800, height: 600), "Its first frame, not enlarged")
        XCTAssertEqual(try size(of: XCTUnwrap(prepared.thumb).file), CGSize(width: 400, height: 300))
        XCTAssertEqual(prepared.width, 800)
        XCTAssertEqual(prepared.height, 600)
    }

    func testTheMultipartBodyHoldsTheFile() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "part-\(UUID().uuidString).jpg")
        let bytes = Data((0..<3000).map { UInt8($0 % 251) })
        try bytes.write(to: file)
        let part = PreparedMedia.Part(file: file, name: "a\"b.jpg", type: "image/jpeg", size: bytes.count)
        let body = try Data(contentsOf: MultipartFile.write(part, field: "file", boundary: "XYZ"))
        let head = Data("--XYZ\r\nContent-Disposition: form-data; name=\"file\"; filename=\"ab.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n".utf8)
        let tail = Data("\r\n--XYZ--\r\n".utf8)
        XCTAssertEqual(body, head + bytes + tail)
    }

    func testAPostNamesEachFileAndItsCopies() {
        let dir = FileManager.default.temporaryDirectory
        let part = { (name: String) in PreparedMedia.Part(file: dir.appending(path: name), name: name, type: "image/jpeg", size: 1) }
        var item = ComposeModel.Item(kind: .image)
        item.prepared = PreparedMedia(kind: .image, original: part("a.jpg"), display: part("a-1280.jpg"), thumb: part("a-400.jpg"), width: 1280, height: 960)
        XCTAssertNil(item.publishFile, "Not until it's uploaded")
        item.keys = ["k1", "k2", "k3"]
        item.state = .uploaded
        XCTAssertEqual(item.publishFile, PublishFile(key: "k1", displayKey: "k2", thumbKey: "k3", width: 1280, height: 960))

        var bare = ComposeModel.Item(kind: .video)
        bare.prepared = PreparedMedia(kind: .video, original: part("v.mp4"), display: nil, thumb: nil, width: nil, height: nil)
        bare.keys = ["v1"]
        bare.state = .uploaded
        XCTAssertEqual(bare.publishFile, PublishFile(key: "v1", displayKey: nil, thumbKey: nil, width: nil, height: nil),
                       "Copies that failed are left out; it shows its own first frame")
    }
}
