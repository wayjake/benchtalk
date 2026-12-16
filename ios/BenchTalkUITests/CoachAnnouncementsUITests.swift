import XCTest

/// The coach's Announcements against the demo team. It reads the seed's
/// announcement and never taps Remind. Against a server without email (the
/// default) the form says so and can't send; against one with the Resend
/// stand-in (scripts/dev/fake-resend.mjs) it sends to Emma's family only,
/// who aren't on the app, so no other test's thread changes.
final class CoachAnnouncementsUITests: BenchTalkUITestCase {
    @MainActor func testTrackerAndCompose() {
        signIn("coach@demo.benchtalk.app", family: false)
        XCTAssertTrue(app.tabBars.buttons["Messages"].waitForExistence(timeout: 10))
        clearPrompt()
        app.tabBars.buttons["Messages"].tap()
        let segment = app.segmentedControls["messagesSegment"]
        XCTAssertTrue(appears(segment, timeout: 15))
        segment.buttons["Announcements"].tap()

        // The seed's announcement, and its tracker
        let cup = app.buttons.matching(NSPredicate(format: "identifier == 'announcement' AND label BEGINSWITH 'Winter Kickoff Cup'")).firstMatch
        XCTAssertTrue(appears(cup, timeout: 15))
        cup.tap()
        XCTAssertTrue(appears(app.staticTexts["trackerSubject"], timeout: 15))
        XCTAssertTrue(app.buttons["filter-needs"].exists)
        XCTAssertTrue(app.buttons["remindAnnouncement"].exists, "Sam sent it, so Sam can remind")
        XCTAssertTrue(app.buttons.matching(identifier: "recipient").firstMatch.exists)
        snapshot("79 Coach announcement tracker")

        // A family who replied: it went to everyone, so their reply is under it in the team chat
        app.buttons["filter-replied"].tap()
        let replied = app.buttons.matching(identifier: "recipient").firstMatch
        XCTAssertTrue(appears(replied))
        replied.tap()
        XCTAssertTrue(appears(app.buttons["openReplies"]))
        app.buttons["Done"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // New announcement
        let compose = app.buttons["newAnnouncement"]
        XCTAssertTrue(appears(compose))
        compose.tap()
        let subject = app.textFields["announcementSubject"]
        XCTAssertTrue(appears(subject, timeout: 15))
        let noEmail = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'Email isn' AND label CONTAINS 'set up'")).firstMatch.exists
        subject.tap()
        subject.typeText("Cleats for Saturday")
        let body = app.textViews["announcementBody"].exists ? app.textViews["announcementBody"] : app.textFields["announcementBody"]
        body.tap()
        body.typeText("Emma, bring your cleats and shin guards.")
        let send = app.buttons["sendAnnouncement"]
        for _ in 0..<3 where !(send.exists && send.isHittable) { app.swipeUp() }
        XCTAssertTrue(appears(send))
        guard send.isEnabled else {
            // No email on this server: the form says so and won't send
            XCTAssertTrue(noEmail, "Says email isn't set up")
            snapshot("80 New announcement")
            app.buttons["Cancel"].tap()
            return
        }

        sendToEmmasFamily(send)
    }

    /// Email set up (the stand-in): to Emma's family only, then its tracker
    @MainActor private func sendToEmmasFamily(_ send: XCUIElement) {
        for _ in 0..<4 where !(app.buttons["audience"].exists && app.buttons["audience"].isHittable) { app.collectionViews.firstMatch.swipeDown() }
        app.buttons["audience"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Pick'")).firstMatch.tap()
        let emma = app.buttons.matching(NSPredicate(format: "identifier == 'pickFamily' AND label CONTAINS 'Emma'")).firstMatch
        let form = app.collectionViews.firstMatch
        for _ in 0..<4 where !(emma.exists && emma.isHittable) { form.swipeDown() }
        for _ in 0..<4 where !(emma.exists && emma.isHittable) { form.swipeUp() }
        XCTAssertTrue(appears(emma))
        emma.tap()
        snapshot("80 New announcement")
        for _ in 0..<6 where !(send.exists && send.isHittable) { form.swipeUp() }
        XCTAssertTrue(send.label.contains("1 family"), send.label)
        send.tap()
        let agree = app.buttons["agreeTerms"]
        if agree.waitForExistence(timeout: 3) { agree.tap() }
        let confirm = app.alerts.buttons["Send"]
        XCTAssertTrue(appears(confirm))
        confirm.tap()

        // Its tracker: Emma's family, privately, in Sam's thread with them
        XCTAssertTrue(appears(app.staticTexts["trackerSubject"], timeout: 30))
        XCTAssertEqual(app.staticTexts["trackerSubject"].label, "Cleats for Saturday")
        app.buttons["filter-all"].tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier == 'recipient' AND label CONTAINS 'Emma'")).firstMatch
        XCTAssertTrue(appears(row))
        row.tap()
        XCTAssertTrue(appears(app.buttons["openThread"]))
        // Mark done flips both ways; leave it as it was
        let done = app.buttons["markDone"]
        XCTAssertTrue(done.exists)
        let before = done.label
        done.tap()
        XCTAssertTrue(appears(app.buttons.matching(NSPredicate(format: "identifier == 'markDone' AND label != %@", before)).firstMatch, timeout: 10), "Mark done changed")
        app.buttons["markDone"].tap()
        XCTAssertTrue(appears(app.buttons.matching(NSPredicate(format: "identifier == 'markDone' AND label == %@", before)).firstMatch, timeout: 10))
    }
}
