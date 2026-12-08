import XCTest
@testable import BenchTalk

/// The rules for what the app shows when calls fail, against a stubbed server.
final class AppModelTests: XCTestCase {
    private var tokens: MemoryTokenStore!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        StubServer.routes = [:]
        tokens = MemoryTokenStore()
        defaults = UserDefaults(suiteName: "AppModelTests-\(UUID().uuidString)")
        defaults.set(true, forKey: AppModel.Keys.installed)
    }

    @MainActor private func model() -> AppModel {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubServer.self]
        let api = APIClient(
            client: ClientInfo(version: "0.1.0", build: "1", apiBase: URL(string: "https://stub.test")!),
            tokens: tokens,
            session: URLSession(configuration: configuration)
        )
        return AppModel(api: api, tokens: tokens, defaults: defaults)
    }

    private let config = #"{"api":{"version":1},"client":{"status":"ok","minSupported":"0.1.0"},"features":{"auth.password":true}}"#
    private let me = #"{"user":{"id":"u1","email":"a@b.c","name":"Sam Ortega"},"staff":[{"id":"t1","code":"c58z3dt","name":"Rockets"}],"family":[]}"#

    @MainActor func testSignedOutWithoutAToken() async {
        StubServer.routes["/api/v1/config"] = (200, config)
        let model = model()
        await model.refresh()
        XCTAssertEqual(model.phase, .signedOut)
        XCTAssertTrue(model.isOn(.authPassword))
        XCTAssertFalse(model.isOn(.authEmailCode))
    }

    @MainActor func testSignedInWithAToken() async {
        tokens.save("bt1_good")
        StubServer.routes["/api/v1/config"] = (200, config)
        StubServer.routes["/api/v1/me"] = (200, me)
        let model = model()
        await model.refresh()
        guard case .signedIn(let who) = model.phase else { return XCTFail("\(model.phase)") }
        XCTAssertEqual(who.user.firstName, "Sam")
    }

    @MainActor func testUnauthorizedClearsTheToken() async {
        tokens.save("bt1_revoked")
        StubServer.routes["/api/v1/config"] = (200, config)
        StubServer.routes["/api/v1/me"] = (401, #"{"error":{"code":"unauthorized","message":"Sign in again."}}"#)
        let model = model()
        await model.refresh()
        XCTAssertEqual(model.phase, .signedOut)
        XCTAssertNil(tokens.read())
    }

    @MainActor func testWrongPasswordKeepsEverything() async {
        StubServer.routes["/api/v1/config"] = (200, config)
        StubServer.routes["/api/v1/auth/password"] = (401, #"{"error":{"code":"invalid_credentials","message":"That email and password don't match."}}"#)
        let model = model()
        await model.refresh()
        do {
            try await model.signIn(email: "a@b.c", password: "nope")
            XCTFail("Should have thrown")
        } catch {
            XCTAssertEqual(error.code, .invalidCredentials)
            XCTAssertEqual(error.message, "That email and password don't match.")
        }
        XCTAssertEqual(model.phase, .signedOut)
    }

    @MainActor func testSignInSavesTheTokenAndLoadsMe() async throws {
        StubServer.routes["/api/v1/config"] = (200, config)
        StubServer.routes["/api/v1/auth/password"] = (200, #"{"token":"bt1_new","expiresAt":"2027-03-07T17:16:48.855Z","user":{"id":"u1","email":"a@b.c","name":"Sam"}}"#)
        StubServer.routes["/api/v1/me"] = (200, me)
        let model = model()
        await model.refresh()
        try await model.signIn(email: "a@b.c", password: "Testing123")
        XCTAssertEqual(tokens.read(), "bt1_new")
        XCTAssertNotNil(model.tokenExpires)
        XCTAssertEqual(model.lastEmail, "a@b.c")
        guard case .signedIn = model.phase else { return XCTFail("\(model.phase)") }
    }

    @MainActor func testSignedInEvenIfMeFailsRightAfter() async throws {
        StubServer.routes["/api/v1/config"] = (200, config)
        StubServer.routes["/api/v1/auth/password"] = (200, #"{"token":"bt1_new","expiresAt":null,"user":{"id":"u1","email":"a@b.c","name":"Sam"}}"#)
        let model = model()
        await model.refresh()
        try await model.signIn(email: "a@b.c", password: "Testing123")
        XCTAssertEqual(tokens.read(), "bt1_new")
        XCTAssertEqual(model.phase, .unreachable)
        StubServer.routes["/api/v1/me"] = (200, me)
        await model.refresh()
        guard case .signedIn = model.phase else { return XCTFail("\(model.phase)") }
    }

    @MainActor func testUpdateRequiredFromConfig() async {
        tokens.save("bt1_good")
        StubServer.routes["/api/v1/config"] = (200, #"{"client":{"status":"update_required","minSupported":"1.0.0","storeUrl":"https://apps.apple.com/app/id1"},"features":{}}"#)
        let model = model()
        await model.refresh()
        XCTAssertEqual(model.phase, .updateRequired(.init(current: "0.1.0", minimum: "1.0.0", storeURL: URL(string: "https://apps.apple.com/app/id1"))))
        XCTAssertEqual(tokens.read(), "bt1_good", "An update keeps you signed in")
    }

    @MainActor func testUpgradeRequiredFromAnyCall() async {
        tokens.save("bt1_good")
        StubServer.routes["/api/v1/config"] = (200, config)
        StubServer.routes["/api/v1/me"] = (426, #"{"error":{"code":"upgrade_required","message":"Too old.","storeUrl":null}}"#)
        let model = model()
        await model.refresh()
        XCTAssertEqual(model.phase, .updateRequired(.init(current: "0.1.0", minimum: "0.1.0", storeURL: nil)))
    }

    @MainActor func testOfflineAtLaunchNeverSignsOut() async {
        tokens.save("bt1_good")
        let model = model()
        await model.refresh()
        XCTAssertEqual(model.phase, .unreachable)
        XCTAssertEqual(tokens.read(), "bt1_good")
    }

    @MainActor func testOfflineLaterKeepsTheScreen() async {
        tokens.save("bt1_good")
        StubServer.routes["/api/v1/config"] = (200, config)
        StubServer.routes["/api/v1/me"] = (200, me)
        let model = model()
        await model.refresh()
        StubServer.routes = [:]
        await model.refresh()
        guard case .signedIn = model.phase else { return XCTFail("\(model.phase)") }
    }

    @MainActor func testSignOutWorksOffline() async {
        tokens.save("bt1_good")
        defaults.set("staff:c58z3dt", forKey: AppModel.Keys.lastPick)
        let model = model()
        await model.signOut()
        XCTAssertEqual(model.phase, .signedOut)
        XCTAssertNil(tokens.read())
        XCTAssertNil(model.lastPick)
    }

    @MainActor func testFreshInstallForgetsAnOldToken() {
        tokens.save("bt1_from_before")
        defaults.removeObject(forKey: AppModel.Keys.installed)
        _ = model()
        XCTAssertNil(tokens.read())
    }

    @MainActor func testPickRoundTrips() {
        for pick in [Pick.staff(teamCode: "c58z3dt"), .family(playerId: "01a2-p", teamCode: "c58z3dt")] {
            XCTAssertEqual(Pick(rawValue: pick.rawValue), pick)
        }
        XCTAssertNil(Pick(rawValue: "coach:abc"))
    }
}

/// Answers requests from `routes` by path; anything else fails like no network.
final class StubServer: URLProtocol {
    nonisolated(unsafe) static var routes: [String: (Int, String)] = [:]

    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let (status, body) = Self.routes[url.path] else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
