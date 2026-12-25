import XCTest
@testable import BenchTalk

/// The app against docs/api/v1: every fixture there decodes, and the rules for
/// leniency hold. The fixtures are the contract's own files (project.yml
/// bundles ../docs/api/v1/fixtures), so a server change the app can't read
/// fails here.
final class ContractTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(
            Bundle(for: Self.self).url(forResource: name, withExtension: "json", subdirectory: "fixtures"),
            "Missing fixture \(name).json"
        )
        return try Data(contentsOf: url)
    }

    /// Every fixture names the model it decodes into. A new fixture without one
    /// fails, so the app is checked against it.
    private let decoders: [String: (Data) throws -> Any] = [
        "config": { try JSONDecoder.api.decode(AppConfig.self, from: $0) },
        "auth-token": { try JSONDecoder.api.decode(AuthToken.self, from: $0) },
        "email-code-sent": { try JSONDecoder.api.decode(EmailCodeSent.self, from: $0) },
        "me-staff": { try JSONDecoder.api.decode(Me.self, from: $0) },
        "me-family": { try JSONDecoder.api.decode(Me.self, from: $0) },
        "account": { try JSONDecoder.api.decode(Account.self, from: $0) },
        "family-household": { try JSONDecoder.api.decode(Households.self, from: $0) },
        "family-people": { try JSONDecoder.api.decode(PeopleToMessage.self, from: $0) },
        "team-home": { try JSONDecoder.api.decode(TeamHome.self, from: $0) },
        "team-schedule": { try JSONDecoder.api.decode(TeamSchedule.self, from: $0) },
        "team-event": { try JSONDecoder.api.decode(StaffEvent.self, from: $0) },
        "team-event-remind": { try JSONDecoder.api.decode(EventReminder.self, from: $0) },
        "team-event-reminded": { try JSONDecoder.api.decode(Reminded.self, from: $0) },
        "team-game-form": { try JSONDecoder.api.decode(GameForm.self, from: $0) },
        "team-game-form-new": { try JSONDecoder.api.decode(GameForm.self, from: $0) },
        "team-practice-form": { try JSONDecoder.api.decode(PracticeForm.self, from: $0) },
        "team-practice-form-new": { try JSONDecoder.api.decode(PracticeForm.self, from: $0) },
        "team-tournament": { try JSONDecoder.api.decode(TournamentPage.self, from: $0) },
        "team-emails-to-sort": { try JSONDecoder.api.decode(EmailsToSort.self, from: $0) },
        "team-family-notes": { try JSONDecoder.api.decode(FamilyNotes.self, from: $0) },
        "team-reports": { try JSONDecoder.api.decode(TeamReports.self, from: $0) },
        "team-finances": { try JSONDecoder.api.decode(TeamFinances.self, from: $0) },
        "team-finances-expense": { try JSONDecoder.api.decode(ExpensePage.self, from: $0) },
        "team-finances-expense-new": { try JSONDecoder.api.decode(NewExpenseOptions.self, from: $0) },
        "team-finances-invoices": { try JSONDecoder.api.decode(InvoicesPage.self, from: $0) },
        "team-finances-member": { try JSONDecoder.api.decode(MemberFinances.self, from: $0) },
        "team-lineup": { try JSONDecoder.api.decode(LineupPage.self, from: $0) },
        "team-settings": { try JSONDecoder.api.decode(TeamSettings.self, from: $0) },
        "team-roster": { try JSONDecoder.api.decode(TeamRoster.self, from: $0) },
        "team-player-form": { try JSONDecoder.api.decode(PlayerForm.self, from: $0) },
        "team-player-form-new": { try JSONDecoder.api.decode(PlayerForm.self, from: $0) },
        "team-player-saved": { try JSONDecoder.api.decode(PlayerSaved.self, from: $0) },
        "team-player-photo": { try JSONDecoder.api.decode(PlayerPhotoTarget.self, from: $0) },
        "team-families": { try JSONDecoder.api.decode(TeamFamilies.self, from: $0) },
        "team-families-invite": { try JSONDecoder.api.decode(InvitesSent.self, from: $0) },
        "team-family": { try JSONDecoder.api.decode(FamilyDetail.self, from: $0) },
        "team-family-household": { try JSONDecoder.api.decode(HouseholdForm.self, from: $0) },
        "team-family-household-new": { try JSONDecoder.api.decode(HouseholdForm.self, from: $0) },
        "team-family-household-saved": { try JSONDecoder.api.decode(HouseholdSaved.self, from: $0) },
        "team-task": { try JSONDecoder.api.decode(TaskDetail.self, from: $0) },
        "team-task-message": { try JSONDecoder.api.decode(TaskMessage.self, from: $0) },
        "team-tasks": { try JSONDecoder.api.decode(TeamTasks.self, from: $0) },
        "team-tasks-remind": { try JSONDecoder.api.decode(RemindForm.self, from: $0) },
        "team-tasks-reminded": { try JSONDecoder.api.decode(TasksReminded.self, from: $0) },
        "group-people": { try JSONDecoder.api.decode(ConversationPeople.self, from: $0) },
        "channel-people": { try JSONDecoder.api.decode(ConversationPeople.self, from: $0) },
        "channel-people-staff": { try JSONDecoder.api.decode(ConversationPeople.self, from: $0) },
        "team-channels": { try JSONDecoder.api.decode(ChannelForm.self, from: $0) },
        "push-test": { try JSONDecoder.api.decode(PushTestResult.self, from: $0) },
        "invite": { try JSONDecoder.api.decode(InviteAnswer.self, from: $0) },
        "invite-accepted": { try JSONDecoder.api.decode(InviteAccepted.self, from: $0) },
        "family-tasks": { try JSONDecoder.api.decode(FamilyTodoList.self, from: $0) },
        "family-finances": { try JSONDecoder.api.decode(FamilyFinances.self, from: $0) },
        "feed": { try JSONDecoder.api.decode(FeedPage.self, from: $0) },
        "feed-post": { try JSONDecoder.api.decode(PostDetail.self, from: $0) },
        "feed-uploads": { try JSONDecoder.api.decode(UploadTargets.self, from: $0) },
        "account-delete-plan": { try JSONDecoder.api.decode(AccountDeletePlan.self, from: $0) },
        "blocks": { try JSONDecoder.api.decode(BlockedPeople.self, from: $0) },
        "report-created": { try JSONDecoder.api.decode(Created.self, from: $0) },
        "error-invalid-credentials": { APIError.from(status: 401, body: $0) },
        "error-upgrade-required": { APIError.from(status: 426, body: $0) },
        "error-conflict": { APIError.from(status: 409, body: $0) },
        "family-schedule": { try JSONDecoder.api.decode(FamilySchedule.self, from: $0) },
        "rsvp-saved": { try JSONDecoder.api.decode(RSVPSaved.self, from: $0) },
        "job-spot-taken": { try JSONDecoder.api.decode(JobUpdated.self, from: $0) },
        "family-conversations": { try JSONDecoder.api.decode(ConversationList.self, from: $0) },
        "conversation-opened": { try JSONDecoder.api.decode(ConversationOpened.self, from: $0) },
        "conversation-messages": { try JSONDecoder.api.decode(ConversationPage.self, from: $0) },
        "conversation-messages-staff": { try JSONDecoder.api.decode(ConversationPage.self, from: $0) },
        "team-conversations": { try JSONDecoder.api.decode(StaffConversationList.self, from: $0) },
        "team-announcements": { try JSONDecoder.api.decode(AnnouncementList.self, from: $0) },
        "announcement-compose": { try JSONDecoder.api.decode(AnnouncementCompose.self, from: $0) },
        "announcement-tracker": { try JSONDecoder.api.decode(AnnouncementTracker.self, from: $0) },
        "conversation-replies": { try JSONDecoder.api.decode(ThreadReplies.self, from: $0) },
        "message-sent": { try JSONDecoder.api.decode(MessageUpdated.self, from: $0) },
        "message-reacted": { try JSONDecoder.api.decode(MessageUpdated.self, from: $0) },
        "message-acknowledged": { try JSONDecoder.api.decode(MessageUpdated.self, from: $0) },
    ]

    @MainActor func testEveryFixtureDecodes() throws {
        let folder = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "fixtures", withExtension: nil))
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
        XCTAssertFalse(files.isEmpty)
        for file in files {
            let name = file.deletingPathExtension().lastPathComponent
            let decode = try XCTUnwrap(decoders[name], "Fixture \(name).json has no decoder in ContractTests")
            XCTAssertNoThrow(try decode(Data(contentsOf: file)), name)
        }
    }

    @MainActor func testFamilySchedule() throws {
        let schedule = try JSONDecoder.api.decode(FamilySchedule.self, from: fixture("family-schedule"))
        XCTAssertEqual(schedule.today.count, 10)
        XCTAssertEqual(schedule.kids.map(\.firstName), ["Ava", "Ruby"])
        XCTAssertEqual(schedule.tournaments.first?.games, 3)
        XCTAssertEqual(schedule.nextGame?.type, .game)

        // Two kids on every event, and today's practice answered by this parent
        XCTAssertTrue(schedule.events.allSatisfy { $0.players.count == 2 })
        let answered = try XCTUnwrap(schedule.events.first { $0.players.allSatisfy { $0.answer != nil } })
        XCTAssertEqual(answered.players.first?.answer, RSVPAnswer(status: .yes, byMe: true, byName: nil))

        // A notified change: the old time and place, each with its earlier value
        let moved = try XCTUnwrap(schedule.events.first { !$0.changes.isEmpty })
        XCTAssertEqual(moved.change(.time)?.was, "17:30")
        XCTAssertEqual(moved.change(.location)?.was, "Lincoln Park Field 1")

        // A cancelled practice can't be answered
        let cancelled = try XCTUnwrap(schedule.events.first(where: \.cancelled))
        XCTAssertFalse(cancelled.canAnswer)

        // The cup's first game: a job the family holds, and one open
        let cup = try XCTUnwrap(schedule.events.first { !$0.jobs.isEmpty })
        XCTAssertEqual(cup.tournament?.name, schedule.tournaments.first?.name)
        let held = try XCTUnwrap(cup.jobs.first(where: \.canGiveBack))
        XCTAssertEqual(held.mine?.label, "Ava & Ruby's family")
        let open = try XCTUnwrap(cup.jobs.first(where: \.canTake))
        XCTAssertEqual(open.mode, .volunteer)
        XCTAssertEqual(open.openSpots, 1)
    }

    @MainActor func testAChangeWithNoEarlierValueKeepsItsField() throws {
        // "location": was null means there was no place before, not "unchanged"
        let json = #"{"field":"location","was":null}"#
        let change = try JSONDecoder.api.decode(EventChange.self, from: Data(json.utf8))
        XCTAssertEqual(change.field, .location)
        XCTAssertNil(change.was)
    }

    @MainActor func testUnknownScheduleValuesDontFailTheList() throws {
        let json = #"""
        {"today":"2026-12-08","kids":[],"tournaments":[],"guestTeams":[],"events":[
          {"key":"camp-1","type":"camp","id":"1","teamId":"t","date":"2026-12-09","title":"Camp","cancelled":false,"canAnswer":true,
           "players":[{"playerId":"p","answer":{"status":"late","byMe":false,"byName":"Chris"}}],
           "changes":[{"field":"weather","was":"sun"}],
           "jobs":[{"id":"j","title":"Tent","mode":"rotating","spots":1,"openSpots":1,"holders":[],"canTake":false,"canGiveBack":false}]},
          {"key":"broken"}
        ]}
        """#
        let schedule = try JSONDecoder.api.decode(FamilySchedule.self, from: Data(json.utf8))
        XCTAssertEqual(schedule.events.count, 1, "An event the app can't read is dropped, not the whole schedule")
        let event = try XCTUnwrap(schedule.events.first)
        XCTAssertEqual(event.type, .unknown)
        XCTAssertEqual(event.players.first?.answer?.status, .unknown)
        XCTAssertTrue(event.changes.isEmpty, "A change field the app doesn't know isn't shown")
        XCTAssertEqual(event.jobs.first?.mode, .unknown)
    }

    @MainActor func testConflictIsItsOwnCode() throws {
        let error = APIError.from(status: 409, body: try fixture("error-conflict"))
        XCTAssertEqual(error.code, .conflict)
    }

    @MainActor func testConfig() throws {
        let config = try JSONDecoder.api.decode(AppConfig.self, from: fixture("config"))
        XCTAssertEqual(config.client.status, .ok)
        XCTAssertEqual(config.api?.version, 1)
        XCTAssertTrue(config.features.isOn(.authPassword))
        XCTAssertTrue(config.features.isOn(.authEmailCode))
        XCTAssertTrue(config.features.isOn(.accountSides))
        XCTAssertTrue(config.features.isOn(.scheduleFamily))
        XCTAssertTrue(config.features.isOn(.scheduleRSVP))
        XCTAssertTrue(config.features.isOn(.scheduleJobs))
        XCTAssertEqual(config.links?.privacy?.absoluteString, "https://benchtalk.app/privacy")
    }

    @MainActor func testTokenExpiryWithMilliseconds() throws {
        let token = try JSONDecoder.api.decode(AuthToken.self, from: fixture("auth-token"))
        let expires = try XCTUnwrap(token.expiresAt)
        XCTAssertEqual(expires.timeIntervalSince1970, 1_804_439_808.855, accuracy: 0.001)
        XCTAssertEqual(token.user.firstName, "Sam")
    }

    @MainActor func testMe() throws {
        let staff = try JSONDecoder.api.decode(Me.self, from: fixture("me-staff"))
        XCTAssertEqual(staff.staff.first?.code, "c58z3dt")
        XCTAssertEqual(staff.staff.first?.detail, "U12 · 9v9 · Fall 2026 · Owner")
        XCTAssertTrue(staff.family.isEmpty)

        let family = try JSONDecoder.api.decode(Me.self, from: fixture("me-family"))
        XCTAssertEqual(family.family.first?.title, "Mia Kim · #7")
        XCTAssertEqual(family.family.first?.teamKind, .youth)
        XCTAssertEqual(family.terms?.accepted, false)
    }

    @MainActor func testSQLiteTimestamp() throws {
        let blocks = try JSONDecoder.api.decode(BlockedPeople.self, from: fixture("blocks"))
        XCTAssertEqual(blocks.blocked.first?.blockedAt?.timeIntervalSince1970, 1_796_678_605)
    }

    @MainActor func testErrors() throws {
        let invalid = APIError.from(status: 401, body: try fixture("error-invalid-credentials"))
        XCTAssertEqual(invalid.code, .invalidCredentials)
        XCTAssertEqual(invalid.message, "That email and password don't match.")

        let upgrade = APIError.from(status: 426, body: try fixture("error-upgrade-required"))
        XCTAssertEqual(upgrade.code, .upgradeRequired)

        // A proxy's HTML page still gets a code from its status.
        let html = APIError.from(status: 502, body: Data("<html>Bad gateway</html>".utf8))
        XCTAssertEqual(html.code, .serverError)
        XCTAssertEqual(APIError.from(status: 401, body: Data()).code, .unauthorized)
    }
}

/// What the server may add within v1 without breaking the app.
final class LenientDecodingTests: XCTestCase {
    @MainActor func testUnknownEnumValues() throws {
        let json = #"""
        { "api": { "version": 1 }, "client": { "status": "retired_forever" }, "features": {}, "links": null, "newField": [1, 2] }
        """#
        let config = try JSONDecoder.api.decode(AppConfig.self, from: Data(json.utf8))
        XCTAssertEqual(config.client.status, .unknown)
        let error = APIError.from(status: 418, body: Data(#"{"error":{"code":"teapot","message":"Short and stout."}}"#.utf8))
        XCTAssertEqual(error.code, .unknown)
        XCTAssertEqual(error.message, "Short and stout.")
    }

    @MainActor func testFeaturesAreOffUnlessTrue() throws {
        let json = #"{ "auth.password": true, "auth.email-code": "yes", "something.new": true }"#
        let features = try JSONDecoder.api.decode(Features.self, from: Data(json.utf8))
        XCTAssertTrue(features.isOn(.authPassword))
        XCTAssertFalse(features.isOn(.authEmailCode), "A value that isn't a boolean is off")
        XCTAssertFalse(Features([:]).isOn(.authPassword), "A missing id is off")
    }

    @MainActor func testMeSkipsRowsItCantRead() throws {
        let json = #"""
        { "user": { "id": "u1", "email": "a@b.c", "name": null },
          "staff": [ { "id": "t1", "code": "abc2345", "name": "Rockets", "kind": "futsal" }, { "broken": true } ],
          "family": null }
        """#
        let me = try JSONDecoder.api.decode(Me.self, from: Data(json.utf8))
        XCTAssertEqual(me.staff.map(\.code), ["abc2345"])
        XCTAssertEqual(me.staff.first?.kind, .unknown)
        XCTAssertTrue(me.family.isEmpty)
        XCTAssertNil(me.terms)
        XCTAssertNil(me.user.firstName)
    }

    @MainActor func testGuestDetail() {
        let kid = FamilyKid(
            playerId: "p", name: "Leo", jerseyNumber: nil, teamId: "t", teamCode: "c",
            teamName: "Rockets", teamKind: .youth, guestUntil: "2026-12-31"
        )
        XCTAssertEqual(kid.title, "Leo")
        XCTAssertEqual(kid.detail, "Rockets · Guest until Dec 31")
    }
}

final class ClientTests: XCTestCase {
    @MainActor func testHeader() {
        let base = URL(string: "https://benchtalk.app")!
        XCTAssertEqual(ClientInfo(version: "0.1.0", build: "1", apiBase: base).header, "ios/0.1.0 (1)")
        XCTAssertEqual(ClientInfo(version: "1.4.0", build: "", apiBase: base).header, "ios/1.4.0")
    }

    /// The server's pattern from app/utils/api-client.ts: a header it refuses
    /// would make every call a 400.
    @MainActor func testThisBuildsHeaderMatchesTheServersPattern() throws {
        let pattern = try Regex(#"^(ios|android)/(\d{1,4}(?:\.\d{1,4}){0,2})(?:\s+\((\d{1,9})\))?$"#)
        XCTAssertNotNil(ClientInfo.current.header.wholeMatch(of: pattern), ClientInfo.current.header)
    }

    @MainActor func testRequestHeaders() {
        let api = APIClient(
            client: ClientInfo(version: "0.1.0", build: "7", apiBase: URL(string: "http://localhost:5174")!),
            tokens: MemoryTokenStore("bt1_test")
        )
        let open = api.request("config")
        XCTAssertEqual(open.url?.absoluteString, "http://localhost:5174/api/v1/config")
        XCTAssertEqual(open.value(forHTTPHeaderField: "BenchTalk-Client"), "ios/0.1.0 (7)")
        XCTAssertNil(open.value(forHTTPHeaderField: "Authorization"), "Only signed-in calls send the token")

        let signedIn = api.request("me", signedIn: true)
        XCTAssertEqual(signedIn.value(forHTTPHeaderField: "Authorization"), "Bearer bt1_test")

        let post = api.request("auth/email-code", method: "POST", body: ["email": "a@b.c"])
        XCTAssertEqual(post.value(forHTTPHeaderField: "Content-Type"), "application/json")
        XCTAssertEqual(post.httpBody, Data(#"{"email":"a@b.c"}"#.utf8))
    }

    /// The value the build put in Info.plist from Config/*.xcconfig, where
    /// "http:/$()/host" has to come out as a real URL.
    @MainActor func testBuiltInServerIsAURL() throws {
        let base = try XCTUnwrap(Bundle(for: AppModel.self).object(forInfoDictionaryKey: "BenchTalkAPIBase") as? String)
        let url = try XCTUnwrap(URL(string: base))
        XCTAssertNotNil(url.host(), base)
        XCTAssertTrue(["http", "https"].contains(url.scheme), base)
    }

    @MainActor func testReleaseBaseFallsBackToProduction() {
        XCTAssertEqual(ClientInfo.apiBase(info: [:], environment: [:]).absoluteString, "https://benchtalk.app")
        XCTAssertEqual(
            ClientInfo.apiBase(info: ["BenchTalkAPIBase": "http://localhost:5173"], environment: [:]).absoluteString,
            "http://localhost:5173"
        )
    }
}

final class DesignTests: XCTestCase {
    /// A wrong PostScript name falls back to SF without a word.
    @MainActor func testFontsAreRegistered() {
        for name in FontName.all {
            XCTAssertNotNil(UIFont(name: name, size: 17), name)
        }
    }

    @MainActor func testEveryColourIsInTheCatalog() {
        for name in Palette.all {
            XCTAssertNotNil(UIColor(named: name, in: Bundle(for: AppModel.self), compatibleWith: nil), name)
        }
    }
}
