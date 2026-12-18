import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import BenchTalk

/// The staff Roster (roster.players): the fixtures, what the app sends when a
/// player is saved, and the photo it makes.
final class RosterTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json", subdirectory: "fixtures"))
        return try Data(contentsOf: url)
    }

    func testTheDemoRoster() throws {
        let roster = try JSONDecoder.api.decode(TeamRoster.self, from: fixture("team-roster"))
        XCTAssertEqual(roster.players.count, 12)
        XCTAssertEqual(roster.players.map(\.name), roster.players.map(\.name).sorted(), "By name")
        XCTAssertTrue(roster.pastGuests.isEmpty)
        let mia = try XCTUnwrap(roster.players.first { $0.name == "Mia Kim" })
        XCTAssertEqual(mia.jerseyNumber, 7)
        XCTAssertEqual(mia.positions, ["CF", "CAM"])
        XCTAssertEqual(mia.description, "Fast on the ball, strong left foot.")
        XCTAssertNil(mia.guestLabel)
        XCTAssertTrue(roster.importPath.hasSuffix("/roster"))
    }

    func testTheForms() throws {
        let new = try JSONDecoder.api.decode(PlayerForm.self, from: fixture("team-player-form-new"))
        XCTAssertNil(new.player)
        XCTAssertFalse(new.adult)
        XCTAssertEqual(new.positionGroups.map(\.label), ["Goalkeepers", "Defenders", "Midfielders", "Forwards"])
        XCTAssertEqual(new.positionGroups.first?.positions.first, PlayerForm.Position(abbreviation: "GK", name: "Goalkeeper"))
        XCTAssertNil(new.words.endGuest)
        XCTAssertNotNil(FormDates.day(new.suggestedGuestUntil))

        let mia = try JSONDecoder.api.decode(PlayerForm.self, from: fixture("team-player-form"))
        XCTAssertEqual(mia.player?.name, "Mia Kim")
        XCTAssertEqual(mia.player?.guestStatus, .regular)
        XCTAssertNil(mia.player?.contacts, "A youth player has no contact fields")

        let saved = try JSONDecoder.api.decode(PlayerSaved.self, from: fixture("team-player-saved"))
        XCTAssertEqual(saved.player.guestLabel, "Guest until Sun, Dec 27")
        XCTAssertTrue(saved.familyPath?.contains("families/edit?playerId=") == true)
    }

    func testAnUnknownGuestStatusStillReads() throws {
        let json = #"{"id":"p","name":"A","jerseyNumber":null,"description":null,"photoUrl":null,"positions":[],"guestUntil":null,"guestStatus":"paused","guestLabel":null,"contacts":null}"#
        let player = try JSONDecoder.api.decode(PlayerForm.Player.self, from: Data(json.utf8))
        XCTAssertEqual(player.guestStatus, .unknown)
    }

    private func encoded(_ body: PlayerBody) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as? [String: Any])
    }

    private func body(photo: PhotoChange, contacts: PlayerContacts? = nil) -> PlayerBody {
        PlayerBody(name: "Noah Reyes", jerseyNumber: nil, description: nil, positions: ["GK"], guestUntil: nil, photo: photo, contacts: contacts)
    }

    func testThePhotoIsLeftOutToKeepItAndNullToRemoveIt() throws {
        let keep = try encoded(body(photo: .keep))
        XCTAssertNil(keep["photoUrl"], "Left out keeps the photo")
        XCTAssertNil(keep["contacts"], "Only adult teams send contacts")
        // Every field the form shows goes, empty ones as null, so clearing one clears it
        XCTAssertTrue(keep["jerseyNumber"] is NSNull)
        XCTAssertTrue(keep["description"] is NSNull)
        XCTAssertTrue(keep["guestUntil"] is NSNull)
        XCTAssertEqual(keep["positions"] as? [String], ["GK"])

        let remove = try encoded(body(photo: .remove))
        XCTAssertTrue(remove.keys.contains("photoUrl"))
        XCTAssertTrue(remove["photoUrl"] is NSNull)

        let url = try XCTUnwrap(URL(string: "https://x1.ufs.sh/f/key1"))
        XCTAssertEqual(try encoded(body(photo: .set(url)))["photoUrl"] as? String, "https://x1.ufs.sh/f/key1")

        var contacts = PlayerContacts.empty
        contacts.email = "noah@example.com"
        let adult = try encoded(body(photo: .keep, contacts: contacts))
        XCTAssertEqual((adult["contacts"] as? [String: String])?["email"], "noah@example.com")
    }

    func testTheUploadAnswerGivesThePhotosAddress() throws {
        let answer = #"{"ufsUrl":"https://mdr9zo24ov.ufs.sh/f/abc","url":"https://utfs.io/f/abc","appUrl":"https://utfs.io/a/mdr9zo24ov/abc","fileHash":"38ee","serverData":{"uploadedBy":"u"}}"#
        let file = try JSONDecoder().decode(UploadedFile.self, from: Data(answer.utf8))
        XCTAssertEqual(file.ufsUrl.absoluteString, "https://mdr9zo24ov.ufs.sh/f/abc")
    }

    // MARK: The photo

    private func picture(width: Int, height: Int, type: UTType = .png) throws -> Data {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try XCTUnwrap(context.makeImage())
        let out = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(out, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return out as Data
    }

    private func size(_ jpeg: Data) throws -> (Int, Int, String?) {
        let source = try XCTUnwrap(CGImageSourceCreateWithData(jpeg as CFData, nil))
        let props = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        return (props[kCGImagePropertyPixelWidth] as? Int ?? 0, props[kCGImagePropertyPixelHeight] as? Int ?? 0, CGImageSourceGetType(source) as String?)
    }

    func testAPhotoBecomesA320SquareJPEG() throws {
        let square = try XCTUnwrap(PlayerPhoto.square(picture(width: 1600, height: 1200)))
        let (width, height, type) = try size(square)
        XCTAssertEqual(width, 320)
        XCTAssertEqual(height, 320)
        XCTAssertEqual(type, UTType.jpeg.identifier)

        let tall = try XCTUnwrap(PlayerPhoto.square(picture(width: 900, height: 2000)))
        XCTAssertEqual(try size(tall).0, 320)
        XCTAssertEqual(try size(tall).1, 320)
    }

    func testASmallPhotoIsNeverEnlarged() throws {
        let small = try XCTUnwrap(PlayerPhoto.square(picture(width: 200, height: 120)))
        let (width, height, _) = try size(small)
        XCTAssertEqual(width, 120)
        XCTAssertEqual(height, 120)
    }

    func testSomethingThatIsntAPictureIsRefused() {
        XCTAssertNil(PlayerPhoto.square(Data("not a picture".utf8)))
        XCTAssertThrowsError(try PlayerPhoto.prepare(Data()))
    }

    func testPrepareWritesTheSquareForUpload() throws {
        let part = try PlayerPhoto.prepare(picture(width: 640, height: 480))
        defer { try? FileManager.default.removeItem(at: part.file.deletingLastPathComponent()) }
        XCTAssertEqual(part.name, "photo-320.jpg")
        XCTAssertEqual(part.type, "image/jpeg")
        XCTAssertEqual(try Data(contentsOf: part.file).count, part.size)
    }
}
