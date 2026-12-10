import XCTest

/// Posting to the Feed through the real photo picker and real uploads
/// (UploadThing, through the dev server). Needs the demo photo and video in
/// the simulator's library: `xcrun simctl addmedia booted
/// scripts/demo/assets/feed-video.mp4 scripts/demo/assets/feed-4.jpg`
/// (ios/README.md). Each test deletes what it made, files included.
final class ComposeUITests: BenchTalkUITestCase {
    @MainActor private func openComposer() {
        signIn("maria.lopez@example.com")
        openFeed()
        let newPost = app.buttons["newPost"]
        let add = app.buttons["addMedia"]
        for _ in 0..<3 where !add.exists {
            clearPrompt()
            newPost.tap()
            _ = add.waitForExistence(timeout: 5)
        }
        XCTAssertTrue(appears(add))
    }

    /// Picks from the photo library: each label's start, then Add.
    @MainActor private func pick(_ labels: [String]) {
        app.buttons["addMedia"].tap()
        for label in labels {
            let cell = app.images.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
            XCTAssertTrue(cell.waitForExistence(timeout: 20), "\(label) isn't in the simulator's library: see the note above")
            cell.tap()
        }
        let add = app.buttons.matching(NSPredicate(format: "label IN {'Add', 'Done'}")).firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
    }

    @MainActor private func waitUploaded(count: Int) {
        let uploaded = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'composeItem' AND value == 'Uploaded'"))
        let all = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == %d", count), object: uploaded)
        XCTAssertEqual(XCTWaiter().wait(for: [all], timeout: 90), .completed, "Every file uploads")
    }

    /// Maria posts the demo video and a photo with a caption; it's on top of the
    /// feed with both, and she deletes it again.
    @MainActor func testFamilyPostsAVideoAndAPhoto() {
        openComposer()
        snapshot("80 New post")
        pick(["Video, three seconds", "Photo, "])
        waitUploaded(count: 2)
        let caption = app.textFields["caption"].exists ? app.textFields["caption"] : app.textViews["caption"]
        caption.tap()
        caption.typeText("Practice highlights from the app")
        snapshot("81 Ready to post")

        app.buttons["publishPost"].tap()
        let agree = app.buttons["agreeTerms"]
        if agree.waitForExistence(timeout: 3) { agree.tap() }

        // Back on the feed, the new post on top with both files
        let posted = app.staticTexts["Maria Lopez Practice highlights from the app"]
        XCTAssertTrue(appears(posted, timeout: 20))
        XCTAssertTrue(app.collectionViews.matching(NSPredicate(format: "label == '2 photos and videos'")).firstMatch.exists)
        snapshot("82 Posted")

        // Delete it again, files and all
        app.buttons["More for Maria's post"].firstMatch.tap()
        app.buttons["Delete post"].tap()
        let delete = app.buttons["Delete"]
        XCTAssertTrue(appears(delete))
        delete.tap()
        XCTAssertTrue(posted.waitForNonExistence(timeout: 10))
    }

    /// A photo taken out before posting goes; giving the post up asks first.
    @MainActor func testRemoveAndDiscard() {
        openComposer()
        pick(["Photo, "])
        waitUploaded(count: 1)
        app.buttons["Remove photo 1"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["composeItem"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["publishPost"].isEnabled, "Nothing to post")

        pick(["Photo, "])
        waitUploaded(count: 1)
        app.buttons["Cancel"].firstMatch.tap()
        let discard = app.buttons["Discard"]
        XCTAssertTrue(appears(discard), "Asks before giving up a post with a photo")
        snapshot("83 Discard")
        discard.tap()
        XCTAssertTrue(appears(app.buttons["newPost"]))
    }
}
