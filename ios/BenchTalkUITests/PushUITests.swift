import XCTest

/// Push on this phone (account.push), end to end: Jordan Kim turns
/// notifications on in Settings, allows iOS's prompt, and sends a test, which
/// goes through the dev server to Apple's sandbox and back to the simulator.
/// Needs a dev server with APNS_KEY_ID, APNS_TEAM_ID and APNS_KEY (ios/README.md).
/// Then Maria Lopez writes in the team chat (through the API, as another
/// phone would) and tapping the notification opens that conversation.
final class PushUITests: BenchTalkUITestCase {
    @MainActor private var springboard: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.springboard") }

    /// The way most people turn notifications on: the app asks once, after
    /// their first message. Needs a simulator where iOS hasn't asked yet
    /// (`xcrun simctl uninstall booted app.benchtalk.ios`); runs before
    /// testTurnOnAndSendATest, which allows them.
    @MainActor func testTheAskAfterTheFirstMessage() throws {
        signIn("jordan.kim@example.com")
        let tab = app.tabBars.buttons["Messages"]
        let teamChat = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Team chat'")).firstMatch
        for _ in 0..<3 where !teamChat.exists {
            clearPrompt()
            tab.tap()
            _ = teamChat.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(appears(teamChat))
        // The first tap can land while the list is still settling
        let composerQuery = app.descendants(matching: .any).matching(identifier: "composer").firstMatch
        for _ in 0..<3 where !composerQuery.exists {
            if teamChat.isHittable { teamChat.tap() }
            _ = composerQuery.waitForExistence(timeout: 4)
        }
        XCTAssertTrue(appears(composerQuery), "The team chat opens")
        let composer = app.textViews["composer"].exists ? app.textViews["composer"] : app.textFields["composer"]
        composer.tap()
        composer.typeText("Can't wait for Saturday")
        app.buttons["sendMessage"].tap()
        let agree = app.buttons["agreeTerms"]
        if agree.waitForExistence(timeout: 5) { agree.tap() }

        // Not appears(): it would answer the ask with Not now
        let allowAsk = app.buttons["allowNotifications"]
        guard allowAsk.waitForExistence(timeout: 10) else {
            throw XCTSkip("iOS already asked on this simulator: uninstall the app and run again")
        }
        snapshot("59 The ask")
        allowAsk.tap()
        let allow = springboard.buttons["Allow"]
        XCTAssertTrue(allow.waitForExistence(timeout: 10), "Then iOS asks")
        allow.tap()
        XCTAssertTrue(allowAsk.waitForNonExistence(timeout: 10), "The ask goes away")
        XCTAssertTrue(app.staticTexts["Can't wait for Saturday"].firstMatch.exists, "Back in the thread")
    }

    @MainActor func testTurnOnAndSendATest() {
        signIn("jordan.kim@example.com")
        openSettings()

        let turnOn = app.buttons["turnOnNotifications"]
        let test = app.buttons["testNotification"]
        app.swipeUp()
        XCTAssertTrue(appears(turnOn) || test.exists, "This phone's row shows in Settings")
        snapshot("60 This phone, off")
        if turnOn.exists {
            turnOn.tap()
            // iOS's own prompt belongs to SpringBoard
            let allow = springboard.buttons["Allow"]
            XCTAssertTrue(allow.waitForExistence(timeout: 10), "iOS asks")
            allow.tap()
        }
        XCTAssertTrue(appears(test, timeout: 15), "On after Allow")
        XCTAssertTrue(app.staticTexts["Notifications are on."].exists)

        // The token reaches the server a moment after iOS hands it over
        let result = app.staticTexts["testNotificationResult"]
        let sent = NSPredicate(format: "label BEGINSWITH 'Sent.'")
        for _ in 0..<5 {
            test.tap()
            _ = result.waitForExistence(timeout: 10)
            if sent.evaluate(with: result) { break }
            sleep(2)
        }
        snapshot("61 Test sent")
        XCTAssertTrue(sent.evaluate(with: result), "Apple took it: \(result.label)")

        // With the app open it still shows, as a banner
        XCTAssertTrue(banner(containing: "Notifications work on this phone.").waitForExistence(timeout: 20), "The test arrives")
        snapshot("62 Banner")

        // Someone else writes in the team chat; tapping the notification opens it
        let text = "Who has the orange slices? \(Int(Date().timeIntervalSince1970))"
        let posted = expectation(description: "Maria posts")
        Task.detached {
            try await Self.postInTeamChat(as: "maria.lopez@example.com", text: text)
            posted.fulfill()
        }
        wait(for: [posted], timeout: 20)
        let chat = banner(containing: text)
        XCTAssertTrue(chat.waitForExistence(timeout: 30), "The message's notification arrives")
        snapshot("63 Chat banner")
        chat.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForNonExistence(timeout: 10), "Settings gets out of the way")
        let message = app.staticTexts[text].firstMatch
        XCTAssertTrue(appears(message, timeout: 15), "Tapping it opens the team chat")
        XCTAssertTrue(message.isHittable, "On screen, not under a sheet")
        XCTAssertTrue(app.tabBars.buttons["Messages"].isSelected)
        snapshot("64 Opened from the notification")
    }

    @MainActor private func banner(containing text: String) -> XCUIElement {
        springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    // MARK: Another phone, through the API

    private nonisolated static var base: URL {
        URL(string: ProcessInfo.processInfo.environment["BENCHTALK_API_BASE"] ?? "http://localhost:5173")!
    }

    private nonisolated static func call(_ path: String, method: String = "GET", token: String? = nil, body: [String: Any]? = nil) async throws -> [String: Any] {
        var request = URLRequest(url: base.appending(path: "api/v1/\(path)"))
        request.httpMethod = method
        request.setValue("ios/0.9.0 (9)", forHTTPHeaderField: "BenchTalk-Client")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, _) = try await URLSession.shared.data(for: request)
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    private nonisolated static func postInTeamChat(as email: String, text: String) async throws {
        let signedIn = try await call("auth/password", method: "POST", body: ["email": email, "password": "Testing123", "deviceName": "UI test"])
        let token = try XCTUnwrap(signedIn["token"] as? String)
        let list = try await call("family/conversations", token: token)
        let conversations = try XCTUnwrap(list["conversations"] as? [[String: Any]])
        let team = try XCTUnwrap(conversations.first { $0["kind"] as? String == "team" }?["id"] as? String)
        _ = try await call("conversations/\(team)/messages", method: "POST", token: token, body: ["body": text, "clientId": UUID().uuidString])
        _ = try await call("auth/logout", method: "POST", token: token)
    }
}
