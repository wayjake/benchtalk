import XCTest
@testable import BenchTalk

/// Which links the app opens itself (Universal Links). Must match the paths the
/// server claims in app/utils/universal-links.ts.
final class AppLinkTests: XCTestCase {
    private let base = URL(string: "http://localhost:5174")!

    func testAnInviteLinkOnTheSite() {
        XCTAssertEqual(AppLink(url: URL(string: "https://www.benchtalk.app/join/demo0invite1")!, apiBase: base), .invite(code: "demo0invite1"))
        XCTAssertEqual(AppLink(url: URL(string: "https://benchtalk.app/join/abc123def456?utm=x")!, apiBase: base), .invite(code: "abc123def456"))
        XCTAssertEqual(AppLink(url: URL(string: "http://localhost:5174/join/abc123def456")!, apiBase: base), .invite(code: "abc123def456"))
    }

    func testASignInLinkAskedForInTheApp() {
        XCTAssertEqual(AppLink(url: URL(string: "https://www.benchtalk.app/app/sign-in/Ab-c_123def456ghi789")!, apiBase: base), .signIn(token: "Ab-c_123def456ghi789"))
        XCTAssertNil(AppLink(url: URL(string: "https://www.benchtalk.app/app/sign-in")!, apiBase: base))
        XCTAssertNil(AppLink(url: URL(string: "https://www.benchtalk.app/user/magic-link/Ab-c_123def456ghi789")!, apiBase: base),
                     "The web's own sign-in links open the browser, not the app")
    }

    func testAnythingElseIsntOne() {
        for link in [
            "https://www.benchtalk.app/join",
            "https://www.benchtalk.app/join/",
            "https://www.benchtalk.app/join/abc/extra",
            "https://www.benchtalk.app/pay/abc123def456",
            "https://www.benchtalk.app/join/a%20b",
            "https://evil.example.com/join/abc123def456",
            "benchtalk://join/abc123def456",
        ] {
            XCTAssertNil(AppLink(url: URL(string: link)!, apiBase: base), link)
        }
    }

    func testInviteWording() throws {
        let one = try JSONDecoder.api.decode(InviteAnswer.self, from: Data(#"{"invite":{"state":"pending","team":{"name":"Rockets","kind":"youth"},"coachName":"Sam","kids":["Isla Murphy"],"email":"k@example.com"}}"#.utf8)).invite
        XCTAssertEqual(one.kidsFirstNames, "Isla")
        XCTAssertFalse(one.adult)
        let three = try JSONDecoder.api.decode(InviteAnswer.self, from: Data(#"{"invite":{"state":"somethingNew","team":{"name":"Rockets"},"coachName":"Sam","kids":["Ava Lopez","Leo Lopez","Mia Lopez"],"email":"k@example.com"}}"#.utf8)).invite
        XCTAssertEqual(three.kidsFirstNames, "Ava, Leo and Mia")
        XCTAssertEqual(three.state, .unknown, "A state the app doesn't know mustn't fail the invite")
    }
}
