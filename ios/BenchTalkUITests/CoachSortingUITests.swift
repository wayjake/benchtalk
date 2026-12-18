import XCTest

/// Emails to sort and family notes (messages.email-sorting) against the demo
/// team, as Sam. Moves Johan's email into Sam's thread with Emma's family and
/// ignores the clinic's auto-reply, so reseed before running it again. The
/// note it adds on Emma's family it deletes again; the Lopez family's two
/// notes it only reads.
final class CoachSortingUITests: BenchTalkUITestCase {
    @MainActor func testSortEmailsAndKeepNotes() {
        signIn("coach@demo.benchtalk.app", family: false)
        XCTAssertTrue(app.tabBars.buttons["Messages"].waitForExistence(timeout: 10))
        // The save-password prompt can arrive late and swallow the tap: try until Messages shows
        let toSort = app.buttons["emailsToSort"]
        for _ in 0..<3 where !toSort.exists {
            clearPrompt()
            app.tabBars.buttons["Messages"].tap()
            _ = appears(toSort, timeout: 8)
        }
        XCTAssertTrue(toSort.exists, "The seed has two emails to sort")
        XCTAssertTrue(toSort.label.contains("2"), toSort.label)
        toSort.tap()
        moveJohansEmail()
        notesInTheThread()
        ignoreTheAutoReply()
        notesFromTheTracker()
    }

    /// Newest first: Johan from work, then the clinic's out-of-office. Moved to
    /// Emma's family, it opens in Sam's thread with them.
    @MainActor private func moveJohansEmail() {
        // Newest first: Johan from work, then the clinic's out-of-office
        let cards = app.otherElements.matching(identifier: "emailToSort")
        XCTAssertTrue(appears(cards.firstMatch, timeout: 15))
        XCTAssertTrue(app.staticTexts["Johan Lindqvist"].exists)
        XCTAssertTrue(app.staticTexts["Sender not verified"].exists, "The clinic's sender isn't verified")
        XCTAssertTrue(app.staticTexts["Auto-reply"].exists)
        XCTAssertFalse(app.buttons.matching(identifier: "moveEmail").firstMatch.isEnabled, "Move waits for a family")
        snapshot("85 Emails to sort")

        // Move Johan's email to Emma's family: it opens in Sam's thread with them
        app.buttons.matching(identifier: "pickFamily").firstMatch.tap()
        let lindqvist = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Lindqvist'")).firstMatch
        XCTAssertTrue(appears(lindqvist))
        lindqvist.tap()
        let move = app.buttons.matching(identifier: "moveEmail").firstMatch
        XCTAssertTrue(move.isEnabled)
        move.tap()
        let fever = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Emma has a fever'")).firstMatch
        XCTAssertTrue(appears(fever, timeout: 15), "The email is in the thread now")
    }

    @MainActor private func notesInTheThread() {
        // Notes on Emma's family, from the thread: none yet; add one, then delete it
        let notesButton = app.buttons["familyNotes"]
        XCTAssertTrue(appears(notesButton))
        notesButton.tap()
        XCTAssertTrue(appears(app.staticTexts["Nothing yet. Families never see these."], timeout: 15))
        let draft = app.textViews["noteDraft"].exists ? app.textViews["noteDraft"] : app.textFields["noteDraft"]
        XCTAssertTrue(appears(draft))
        draft.tap()
        draft.typeText("Johan writes from his work address")
        app.buttons["addNote"].tap()
        let note = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'familyNote' AND label CONTAINS 'work address'")).firstMatch
        XCTAssertTrue(appears(note, timeout: 15))
        XCTAssertTrue(note.label.contains("Sam Ortega"), note.label)
        snapshot("86 Family notes")
        note.press(forDuration: 1.0)
        let delete = app.buttons["deleteNote"]
        XCTAssertTrue(appears(delete))
        delete.tap()
        XCTAssertTrue(appears(app.staticTexts["Nothing yet. Families never see these."], timeout: 15))
        app.buttons["notesDone"].tap()
    }

    @MainActor private func ignoreTheAutoReply() {
        let cards = app.otherElements.matching(identifier: "emailToSort")
        // Back to the list: ignore the auto-reply, and nothing's left
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let ignore = app.buttons.matching(identifier: "ignoreEmail").firstMatch
        XCTAssertTrue(appears(ignore, timeout: 15))
        XCTAssertEqual(cards.count, 1)
        ignore.tap()
        XCTAssertTrue(appears(app.staticTexts["nothingToSort"], timeout: 15))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["Emails to sort"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(appears(app.segmentedControls["messagesSegment"]))
        XCTAssertTrue(app.buttons["emailsToSort"].waitForNonExistence(timeout: 15), "Sorted, so the row goes")
    }

    @MainActor private func notesFromTheTracker() {
        // The Lopez family's notes from the announcement tracker: Dana's and Sam's
        app.segmentedControls["messagesSegment"].buttons["Announcements"].tap()
        let cup = app.buttons.matching(NSPredicate(format: "identifier == 'announcement' AND label BEGINSWITH 'Winter Kickoff Cup'")).firstMatch
        XCTAssertTrue(appears(cup, timeout: 15))
        cup.tap()
        XCTAssertTrue(appears(app.staticTexts["trackerSubject"], timeout: 15))
        // It opens on Needs you, which the Lopez family isn't in
        let all = app.buttons["filter-all"]
        for _ in 0..<3 where !(all.exists && all.isHittable) { app.buttons["filter-replied"].swipeLeft() }
        XCTAssertTrue(appears(all))
        all.tap()
        let lopez = app.buttons.matching(NSPredicate(format: "identifier == 'recipient' AND label CONTAINS 'Lopez'")).firstMatch
        for _ in 0..<5 where !(lopez.exists && lopez.isHittable) { app.swipeUp() }
        XCTAssertTrue(appears(lopez, timeout: 15))
        lopez.tap()
        let notesRow = app.buttons["recipientNotes"]
        for _ in 0..<4 where !(notesRow.exists && notesRow.isHittable) { app.swipeUp() }
        XCTAssertTrue(appears(notesRow))
        notesRow.tap()
        let danas = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'familyNote' AND label CONTAINS 'works nights'")).firstMatch
        XCTAssertTrue(appears(danas, timeout: 15))
        XCTAssertTrue(danas.label.contains("Dana Wells"), danas.label)
        snapshot("87 Notes from the tracker")
    }
}
