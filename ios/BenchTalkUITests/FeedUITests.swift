import XCTest

/// The family Feed tab against the demo team: the video, a like, a comment
/// written and deleted again, and reporting a post. Reseed first.
final class FeedUITests: BenchTalkUITestCase {
    @MainActor private func openFeed() {
        let tab = app.tabBars.buttons["Feed"]
        let title = app.staticTexts["Photos and videos from the team. To post one, use BenchTalk on the web for now."]
        for _ in 0..<4 where !title.exists {
            clearPrompt()
            tab.tap()
            _ = title.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(appears(title))
    }

    /// Maria watches Jordan's video, likes it, comments and deletes the comment.
    @MainActor func testFamilyWatchesLikesAndComments() {
        signIn("maria.lopez@example.com")
        openFeed()
        XCTAssertTrue(appears(app.staticTexts["Shooting drills at practice. Right into the corner ⚽"]) || appears(app.staticTexts["Jordan Kim"]))
        let play = app.buttons["playVideo"].firstMatch
        XCTAssertTrue(appears(play))
        snapshot("70 Feed")

        // The video plays full screen
        play.tap()
        let close = app.buttons["closeVideo"]
        XCTAssertTrue(appears(close))
        snapshot("71 Video")
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))

        // The heart: on, then off again
        let like = app.buttons.matching(identifier: "like").firstMatch
        XCTAssertEqual(like.label, "Like")
        XCTAssertEqual(like.value as? String, "2 likes")
        like.tap()
        XCTAssertTrue(appears(app.buttons.matching(NSPredicate(format: "identifier == 'like' AND label == 'Unlike' AND value == '3 likes'")).firstMatch))
        like.tap()
        XCTAssertTrue(appears(app.buttons.matching(NSPredicate(format: "identifier == 'like' AND label == 'Like' AND value == '2 likes'")).firstMatch))

        // Comment on it, then take the comment back
        app.buttons.matching(identifier: "comments").firstMatch.tap()
        XCTAssertTrue(appears(app.staticTexts["No comments yet."]))
        XCTAssertTrue(app.staticTexts["likedBy"].exists, "Sam and Dana liked it")
        let box = app.textFields["commentBox"].exists ? app.textFields["commentBox"] : app.textViews["commentBox"]
        box.tap()
        box.typeText("Great shot, Mia!")
        app.buttons["sendComment"].tap()
        let agree = app.buttons["agreeTerms"]
        if agree.waitForExistence(timeout: 3) { agree.tap() }
        let comment = app.staticTexts["Great shot, Mia!"]
        XCTAssertTrue(appears(comment, timeout: 15))
        snapshot("72 Post")
        app.buttons["Delete your comment"].tap()
        let confirm = app.buttons["Delete"].firstMatch
        XCTAssertTrue(appears(confirm))
        confirm.tap()
        XCTAssertTrue(comment.waitForNonExistence(timeout: 10))
        XCTAssertTrue(appears(app.staticTexts["No comments yet."]))
    }

    /// Lin's post has comments to read; reporting it asks why, then offers a block.
    @MainActor func testReadCommentsAndReportAPost() {
        signIn("maria.lopez@example.com")
        openFeed()
        let lins = app.staticTexts["Zoe's goal in the second half! 🚀"]
        for _ in 0..<4 where !lins.isHittable { app.swipeUp() }
        // Open Lin's post from its comment count
        let comments = app.buttons.matching(NSPredicate(format: "identifier == 'comments' AND value == '2 comments'")).firstMatch
        XCTAssertTrue(appears(comments))
        comments.tap()
        XCTAssertTrue(appears(app.staticTexts["What a strike!"]))
        XCTAssertTrue(app.staticTexts["Textbook finish. We worked on that all week."].exists)
        XCTAssertTrue(app.buttons["Report Jordan's comment"].exists)

        app.buttons["More for Lin's post"].tap()
        app.buttons["Report post"].tap()
        let reason = app.buttons["Spam or a scam"]
        XCTAssertTrue(appears(reason))
        reason.tap()
        XCTAssertTrue(appears(app.alerts["Reported"]))
        XCTAssertTrue(app.alerts.buttons["Block Lin"].exists)
        snapshot("73 Reported")
        app.alerts.buttons["Not now"].tap()
    }

    /// Two posts a page, so the demo's five take three pages; Raj's two photos
    /// swipe; blocking Raj from his post takes his posts away, and unblocking
    /// in Settings brings them back.
    @MainActor func testPagingSwipingAndBlocking() throws {
        signIn("maria.lopez@example.com", arguments: ["-feedPageSize", "2"])
        openFeed()
        let rajs = app.staticTexts["Raj Patel Season opener vibes ☀️"]
        for _ in 0..<12 where !rajs.exists { app.swipeUp() }
        XCTAssertTrue(appears(rajs), "The last post arrives on the third page")

        // Raj's two photos: swipe to the second
        let photos = app.collectionViews.matching(NSPredicate(format: "label == '2 photos and videos'")).firstMatch
        XCTAssertTrue(appears(photos))
        // Clear of the floating tab bar, which would take the drag
        let bar = app.tabBars.firstMatch.frame.minY
        for _ in 0..<10 where photos.frame.maxY > bar - 8 {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)))
        }
        XCTAssertEqual(photos.value as? String, "1 of 2")
        // A straight sideways drag: swipeLeft can drift and scroll the list instead
        clearPrompt()
        let from = photos.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))
        from.press(forDuration: 0.05, thenDragTo: photos.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)))
        let second = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '2 of 2'"), object: photos)
        let swiped = XCTWaiter().wait(for: [second], timeout: 10)
        snapshot("74 Two photos")
        XCTAssertEqual(swiped, .completed, "Still on \(photos.value ?? "nothing")")

        // Open Raj's post, report it there, then block him from it
        // From his comment count: his is the last post
        let counts = app.buttons.matching(identifier: "comments").allElementsBoundByIndex
        let his = try XCTUnwrap(counts.last)
        for _ in 0..<4 where !his.isHittable { app.swipeUp() }
        his.tap()
        XCTAssertTrue(appears(app.descendants(matching: .any)["commentBox"]), "On Raj's post")
        app.buttons["More for Raj's post"].tap()
        app.buttons["Report post"].tap()
        let reason = app.buttons["Something else"]
        XCTAssertTrue(appears(reason))
        reason.tap()
        let block = app.alerts.buttons["Block Raj"]
        XCTAssertTrue(appears(block))
        block.tap()
        // Back on the feed (not "This post was deleted"), without his post
        XCTAssertTrue(appears(app.staticTexts["Sam Ortega Team huddle before the Harbor Eagles game. Proud of this group."]), "Back on the feed")
        XCTAssertFalse(app.staticTexts["This post was deleted"].exists)
        XCTAssertTrue(rajs.waitForNonExistence(timeout: 10), "Blocked: his post leaves the feed")

        // Unblock in Settings, and he's back
        openSettings()
        app.swipeUp()
        let blockedPeople = app.buttons["Blocked people"].firstMatch
        XCTAssertTrue(appears(blockedPeople, timeout: 5))
        blockedPeople.tap()
        XCTAssertTrue(appears(app.staticTexts["Raj Patel"]))
        app.buttons["Unblock"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Unblock"].waitForNonExistence(timeout: 10))
        app.navigationBars["Blocked people"].buttons.firstMatch.tap()
        app.navigationBars["Settings"].buttons["Done"].tap()
        // The feed reloads by itself; his post is on the third page again
        for _ in 0..<12 where !rajs.exists { app.swipeUp() }
        XCTAssertTrue(appears(rajs), "Unblocked: his post is back")
    }
}
