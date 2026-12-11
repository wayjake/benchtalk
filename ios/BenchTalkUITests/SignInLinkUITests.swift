import XCTest

/// A sign-in link asked for in the app (/app/sign-in/<token>) opening the app,
/// against a dev server with Resend blanked: the test asks for the link itself
/// (POST /auth/email-code answers devLink) and hands it over with -openLink, the
/// way a tap in Mail would. A link is made at most once a minute per email, so
/// each test uses its own family.
final class SignInLinkUITests: BenchTalkUITestCase {
    private nonisolated static func signInLink(for email: String) async throws -> String {
        let answer = try await apiCall("auth/email-code", method: "POST", body: ["email": email])
        let link = try XCTUnwrap(answer["devLink"] as? String, "No devLink: blank RESEND_API_KEY on the dev server")
        XCTAssertTrue(link.contains("/app/sign-in/"), "Asked for in the app, the link is the app's own")
        return link
    }

    /// Signed out: tapping the link signs straight in.
    @MainActor func testSignedOutTheLinkSignsIn() async throws {
        let link = try await Self.signInLink(for: "jordan.kim@example.com")
        app = XCUIApplication()
        app.launchArguments = ["-resetState", "-openLink", link]
        app.launchEnvironment["BENCHTALK_API_BASE"] = Self.apiBase.absoluteString
        app.launch()
        clearPrompt()
        XCTAssertTrue(appears(app.tabBars.buttons["Messages"], timeout: 15), "The link should sign in to the family side")
        snapshot("50 Signed in from the link")
    }

    /// Signed in as someone else: it asks before switching accounts.
    @MainActor func testSignedInItAsksFirst() async throws {
        signIn("maria.lopez@example.com")
        let link = try await Self.signInLink(for: "lin.chen@example.com")
        app.terminate()
        app.launchArguments = ["-openLink", link]
        app.launch()

        let use = app.buttons["Sign out and use the link"]
        XCTAssertTrue(appears(use, timeout: 15), "It should ask before switching accounts")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'maria.lopez@example.com'")).firstMatch.exists)
        snapshot("51 Asks before switching")
        use.tap()
        clearPrompt()
        XCTAssertTrue(appears(app.tabBars.buttons["Messages"], timeout: 15), "Signed in as the link's account")
    }

    /// A link that was already used says so, and leaves the app signed out.
    @MainActor func testAUsedLinkSaysSo() async throws {
        let link = try await Self.signInLink(for: "raj.patel@example.com")
        let token = try XCTUnwrap(link.split(separator: "/").last.map(String.init))
        _ = try await Self.apiCall("auth/link", method: "POST", body: ["token": token])
        app = XCUIApplication()
        app.launchArguments = ["-resetState", "-openLink", link]
        app.launchEnvironment["BENCHTALK_API_BASE"] = Self.apiBase.absoluteString
        app.launch()
        XCTAssertTrue(appears(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'expired or was already used'")).firstMatch, timeout: 15))
    }
}
