import XCTest

/// What every UI test that signs in needs: launching against the dev server,
/// signing in with a password, clearing iOS's save-password prompt, and
/// screenshots kept with the result. Point the tests at a dev server seeded
/// with the demo team with TEST_RUNNER_BENCHTALK_API_BASE (ios/README.md).
class BenchTalkUITestCase: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// iOS's save-password prompt can arrive late, at any step, and swallow a tap: clear it first.
    /// Gets prompts out of the way: iOS's "Not Now" (Save Password, which on
    /// a fresh simulator belongs to SpringBoard, not the app), and the app's
    /// own one-time notifications ask (PushUITests answers that one itself).
    @MainActor func clearPrompt() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let prompts = [app.buttons["Not Now"], springboard.buttons["Not Now"], app.buttons["notNowNotifications"]]
        for notNow in prompts where notNow.exists {
            notNow.tap()
            _ = notNow.waitForNonExistence(timeout: 5)
        }
    }

    @MainActor func appears(_ element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            clearPrompt()
            if element.waitForExistence(timeout: 0.5) { return true }
        }
        return element.exists
    }

    /// Signs in with a password and waits for the family tab bar, or for the
    /// coach home (`family: false`), which has no Messages tab yet.
    @MainActor func signIn(_ email: String, family: Bool = true, arguments: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["-resetState"] + arguments
        if let base = ProcessInfo.processInfo.environment["BENCHTALK_API_BASE"] {
            app.launchEnvironment["BENCHTALK_API_BASE"] = base
        }
        app.launch()
        let start = app.buttons["Get started"]
        XCTAssertTrue(start.waitForExistence(timeout: 15), "No welcome: is the dev server running?")
        start.tap()
        let usePassword = app.buttons["Use a password"]
        XCTAssertTrue(usePassword.waitForExistence(timeout: 5))
        usePassword.tap()
        let password = app.secureTextFields["password"]
        XCTAssertTrue(password.waitForExistence(timeout: 5))
        let field = app.textFields["email"]
        field.tap()
        field.typeText(email)
        password.tap()
        password.typeText("Testing123")
        app.buttons["submit"].tap()
        XCTAssertTrue(appears(family ? app.tabBars.buttons["Messages"] : app.buttons["Menu"].firstMatch, timeout: 15))
    }

    /// The Feed tab. The prompt can swallow the first tap.
    @MainActor func openFeed() {
        let tab = app.tabBars.buttons["Feed"]
        let title = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Photos and videos from the team.'")).firstMatch
        for _ in 0..<4 where !title.exists {
            clearPrompt()
            tab.tap()
            _ = title.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(appears(title))
    }

    /// The account menu's Settings. The prompt can swallow the first tap.
    @MainActor func openSettings() {
        let menu = app.buttons["Menu"].firstMatch
        let settings = app.buttons["Settings"].firstMatch
        let bar = app.navigationBars["Settings"]
        for _ in 0..<5 where !bar.exists {
            clearPrompt()
            if !settings.exists {
                menu.tap()
                _ = settings.waitForExistence(timeout: 2)
            }
            if settings.exists { settings.tap() }
            _ = bar.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(appears(bar))
    }

    // MARK: The dev server, directly

    /// The dev server the app talks to (TEST_RUNNER_BENCHTALK_API_BASE).
    nonisolated static var apiBase: URL {
        URL(string: ProcessInfo.processInfo.environment["BENCHTALK_API_BASE"] ?? "http://localhost:5173")!
    }

    /// A call to the dev server from the test itself: another phone, or the dev code and link.
    nonisolated static func apiCall(_ path: String, method: String = "GET", token: String? = nil, body: [String: Any]? = nil) async throws -> [String: Any] {
        var request = URLRequest(url: apiBase.appending(path: "api/v1/\(path)"))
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
}
