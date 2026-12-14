import XCTest

/// Read receipts against the demo team (reseed before running again). Maria
/// Lopez writes to Coach Sam: one tick and "Not read yet"; Sam reads it on
/// his phone (the test, through the API) and the app shows two ticks and
/// "Read today at …". In the carpool group a message says who has seen it.
final class ReadReceiptsUITests: BenchTalkUITestCase {
    @MainActor private func openMessages() {
        let tab = app.tabBars.buttons["Messages"]
        for _ in 0..<5 where !tab.isSelected {
            clearPrompt()
            tab.tap()
            _ = app.staticTexts["Channels"].waitForExistence(timeout: 2)
        }
        XCTAssertTrue(tab.isSelected)
    }

    @MainActor func testSentThenReadInAPrivateThread() async throws {
        signIn("maria.lopez@example.com")
        openMessages()

        let sam = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sam Ortega'")).firstMatch
        XCTAssertTrue(appears(sam))
        clearPrompt()
        sam.tap()

        let text = "Running five minutes late \(Int.random(in: 100...999))"
        let composer = app.textViews["composer"].exists ? app.textViews["composer"] : app.textFields["composer"]
        XCTAssertTrue(appears(composer))
        composer.tap()
        composer.typeText(text)
        app.buttons["sendMessage"].tap()
        let agree = app.buttons["agreeTerms"]
        if agree.waitForExistence(timeout: 5) { agree.tap() }

        let message = app.staticTexts[text]
        XCTAssertTrue(appears(message))
        let sent = app.descendants(matching: .any).matching(NSPredicate(format: "label ENDSWITH ', Sent'")).firstMatch
        XCTAssertTrue(appears(sent), "One tick once it's sent")
        message.tap()
        let info = app.descendants(matching: .any)["readInfo"]
        XCTAssertTrue(appears(info))
        XCTAssertEqual(info.label, "Not read yet")
        snapshot("27 Sent, not read yet")

        // Sam opens the thread on his phone
        try await Self.readAsSam(threadWith: "maria.lopez@example.com")

        // The thread reloads every few seconds
        // Every earlier message here is already read, so the one tick goes once Sam has read it
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: sent)
        await fulfillment(of: [gone], timeout: 20)
        XCTAssertTrue(appears(app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'readInfo' AND label BEGINSWITH 'Read today at'")).firstMatch))
        snapshot("28 Read")
    }

    @MainActor func testSeenByInAGroup() {
        signIn("maria.lopez@example.com")
        openMessages()

        let group = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Saturday carpool'")).firstMatch
        XCTAssertTrue(appears(group))
        clearPrompt()
        group.tap()

        // Jordan's message: Maria has read it (her answer is after it)
        let offer = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'I can drive 3 kids'")).firstMatch
        XCTAssertTrue(appears(offer))
        offer.tap()
        let seen = app.buttons.matching(NSPredicate(format: "identifier == 'readInfo' AND label BEGINSWITH 'Seen by'")).firstMatch
        XCTAssertTrue(appears(seen))
        snapshot("29 Seen by")
    }

    /// Coach Sam opens his private thread with this family, as the web would on his phone.
    nonisolated private static func readAsSam(threadWith family: String) async throws {
        let parent = try await apiCall("auth/password", method: "POST", body: ["email": family, "password": "Testing123", "deviceName": "UI test"])
        let parentToken = try XCTUnwrap(parent["token"] as? String)
        let list = try await apiCall("family/conversations", token: parentToken)
        let rows = try XCTUnwrap(list["conversations"] as? [[String: Any]])
        let thread = try XCTUnwrap(rows.first { ($0["kind"] as? String) == "direct" && ($0["title"] as? String) == "Sam Ortega" }?["id"] as? String)
        _ = try await apiCall("auth/logout", method: "POST", token: parentToken)

        let coach = try await apiCall("auth/password", method: "POST", body: ["email": "coach@demo.benchtalk.app", "password": "Testing123", "deviceName": "UI test"])
        let coachToken = try XCTUnwrap(coach["token"] as? String)
        _ = try await apiCall("conversations/\(thread)/read", method: "POST", token: coachToken)
        _ = try await apiCall("auth/logout", method: "POST", token: coachToken)
    }
}
