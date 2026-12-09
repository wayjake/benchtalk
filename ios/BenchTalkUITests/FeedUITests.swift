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
}
