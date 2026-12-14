import XCTest

/// Settings → Your family against the demo team (reseed before running
/// again). Maria Lopez adds another parent of Ava and Ruby, who is emailed an
/// invite, is told when the address is already in the family, then removes them.
final class HouseholdUITests: BenchTalkUITestCase {
    @MainActor func testFamilyAddsAndRemovesAParent() {
        signIn("maria.lopez@example.com")
        openSettings()

        let add = app.buttons["addFamilyMember"]
        for _ in 0..<6 where !add.isHittable { app.swipeUp() }
        XCTAssertTrue(appears(add))
        XCTAssertTrue(member("Maria Lopez (you)").exists)
        XCTAssertFalse(app.buttons["Remove Maria"].exists, "Nobody removes themselves")
        snapshot("49 Your family")

        add.tap()
        let name = app.textFields["memberName"]
        XCTAssertTrue(appears(name))
        name.typeText("Luis Lopez")
        let email = app.textFields["memberEmail"]
        email.tap()
        email.typeText("luis.lopez@example.com")
        snapshot("50 Add to your family")
        app.buttons["addAndInvite"].tap()

        // Back on the card, with the server's sentence; the test server sends no email
        let luis = member("Luis Lopez")
        XCTAssertTrue(appears(luis))
        XCTAssertTrue(appears(app.descendants(matching: .any)["householdNote"]))
        XCTAssertTrue(app.descendants(matching: .any)["householdNote"].label.hasPrefix("Added Luis"))

        // The same address again is refused in the sheet, which stays open
        add.tap()
        XCTAssertTrue(appears(name))
        name.typeText("Luis")
        email.tap()
        email.typeText("luis.lopez@example.com")
        app.buttons["addAndInvite"].tap()
        XCTAssertTrue(appears(app.staticTexts["luis.lopez@example.com is already in your family."]))
        app.buttons["Cancel"].firstMatch.tap()

        // Remove, after saying what they lose
        let remove = app.buttons["Remove Luis"]
        for _ in 0..<3 where !remove.isHittable { app.swipeUp() }
        remove.tap()
        let alert = app.alerts["Remove Luis?"]
        XCTAssertTrue(appears(alert))
        XCTAssertTrue(alert.staticTexts["They'll lose access to Ava & Ruby's schedule, messages and finances on Riverside Rockets."].exists)
        snapshot("51 Remove a parent")
        alert.buttons["Remove"].tap()
        let note = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'householdNote' AND label == 'Removed Luis from your family.'")).firstMatch
        XCTAssertTrue(appears(note))
        XCTAssertFalse(luis.exists)
    }

    /// A member's row reads as one element: name, email, then status
    @MainActor private func member(_ name: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "\(name), ")).firstMatch
    }
}
