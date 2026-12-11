import XCTest
@testable import BenchTalk

/// Where a tapped notification leads, which APNs host a build's token is for,
/// and the one-time ask.
final class PushTests: XCTestCase {
    private let conversation = "0193a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a5b"
    private let reply = "0193a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a5c"

    @MainActor func testFamilyLinksOpenTheirTabs() {
        XCTAssertEqual(PushRoute(url: "/family"), .schedule)
        XCTAssertEqual(PushRoute(url: "/family#practice-0193a1b2"), .schedule, "An event's anchor opens the schedule")
        XCTAssertEqual(PushRoute(url: "/family/todo"), .todo)
        XCTAssertEqual(PushRoute(url: "/family/finances"), .finances)
        XCTAssertEqual(PushRoute(url: "/family/messages"), .messages(conversationId: nil, replyTo: nil))
        XCTAssertEqual(PushRoute(url: "/family/feed"), .feed(postId: nil))
    }

    @MainActor func testAMessageOpensItsConversationAndReplies() {
        XCTAssertEqual(PushRoute(url: "/family/messages/\(conversation)"), .messages(conversationId: conversation, replyTo: nil))
        XCTAssertEqual(PushRoute(url: "/family/messages/\(conversation)?thread=\(reply)"), .messages(conversationId: conversation, replyTo: reply))
        XCTAssertEqual(PushRoute(url: "/family/messages/\(conversation)?thread="), .messages(conversationId: conversation, replyTo: nil))
        XCTAssertEqual(PushRoute(url: "/family/feed/\(conversation)"), .feed(postId: conversation))
        XCTAssertEqual(PushRoute(url: "/family/messages/\(conversation)").tab, .messages)
    }

    @MainActor func testPagesTheAppDoesntHaveOpenOnTheWeb() {
        XCTAssertEqual(PushRoute(url: "/dashboard/team/abc2345/messages"), .web(path: "/dashboard/team/abc2345/messages"))
        XCTAssertEqual(PushRoute(url: "/family/messages/new"), .web(path: "/family/messages/new"))
        XCTAssertEqual(PushRoute(url: "/family/settings"), .web(path: "/family/settings"))
        XCTAssertNil(PushRoute(url: "/dashboard").tab)
    }

    @MainActor func testOnlySameSitePathsAreTrusted() {
        XCTAssertEqual(PushRoute(url: nil), .schedule)
        XCTAssertEqual(PushRoute(url: "https://evil.example/family"), .schedule)
        XCTAssertEqual(PushRoute(url: "//evil.example/family"), .schedule)
        XCTAssertEqual(PushRoute(url: ""), .schedule)
    }

    @MainActor func testTheProfileSaysWhichAPNsHost() {
        let profile = { (env: String) in
            Data("garbage\u{0}<?xml version=\"1.0\"?><plist version=\"1.0\"><dict><key>Entitlements</key><dict><key>aps-environment</key><string>\(env)</string></dict></dict></plist>\u{0}more".utf8)
        }
        XCTAssertEqual(PushCenter.apsEnvironment(inProfile: profile("development")), "development")
        XCTAssertEqual(PushCenter.apsEnvironment(inProfile: profile("production")), "production")
        XCTAssertNil(PushCenter.apsEnvironment(inProfile: Data("no plist here".utf8)))
        XCTAssertEqual(PushCenter.environment, "sandbox", "The simulator always uses the sandbox")
    }

    @MainActor func testTheTestPushAnswer() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "push-test", withExtension: "json", subdirectory: "fixtures"))
        let answer = try JSONDecoder.api.decode(PushTestResult.self, from: Data(contentsOf: url))
        XCTAssertEqual(answer.sent, 1)
        XCTAssertTrue(answer.failed.isEmpty)
        let refused = try JSONDecoder.api.decode(PushTestResult.self, from: Data(#"{"sent":0,"failed":[{"status":400,"reason":"BadDeviceToken"}]}"#.utf8))
        XCTAssertEqual(refused.failed.first?.reason, "BadDeviceToken")
    }

    @MainActor func testTheAskShowsOnce() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "PushTests"))
        defaults.removePersistentDomain(forName: "PushTests")
        let push = PushCenter()
        push.askIfNew(defaults: defaults)
        XCTAssertTrue(push.asking)
        push.asking = false
        push.askIfNew(defaults: defaults)
        XCTAssertFalse(push.asking, "Only the first time")
    }
}
