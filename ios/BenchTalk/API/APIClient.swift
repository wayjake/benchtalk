import Foundation
import UIKit

/// Calls /api/v1. Every request names the app (`BenchTalk-Client`) and, when
/// signed in, carries the device's token. Contract: docs/api/v1/README.md.
///
/// The client doesn't decide what a failure means for the app (sign out,
/// update screen): it reports it, and AppModel decides, so a 401 or 426 from
/// any call lands in one place.
struct APIClient: Sendable {
    let client: ClientInfo
    let tokens: TokenStore
    var session: URLSession = .shared

    // MARK: Endpoints

    func config() async throws(APIFailure) -> AppConfig {
        try await send("config")
    }

    func signIn(email: String, password: String) async throws(APIFailure) -> AuthToken {
        try await send("auth/password", method: "POST", body: [
            "email": email, "password": password, "deviceName": Self.deviceName,
        ])
    }

    func sendEmailCode(to email: String) async throws(APIFailure) -> EmailCodeSent {
        try await send("auth/email-code", method: "POST", body: ["email": email])
    }

    func verifyEmailCode(email: String, code: String) async throws(APIFailure) -> AuthToken {
        try await send("auth/email-code/verify", method: "POST", body: [
            "email": email, "code": code, "deviceName": Self.deviceName,
        ])
    }

    /// A sign-in link asked for in the app: the last part of /app/sign-in/<token>.
    func signIn(linkToken: String) async throws(APIFailure) -> AuthToken {
        try await send("auth/link", method: "POST", body: ["token": linkToken, "deviceName": Self.deviceName])
    }

    /// Revokes this device's token only.
    func signOut() async throws(APIFailure) {
        let _: Empty = try await send("auth/logout", method: "POST", signedIn: true)
    }

    func me() async throws(APIFailure) -> Me {
        try await send("me", signedIn: true)
    }

    // MARK: Family schedule

    func familySchedule() async throws(APIFailure) -> FamilySchedule {
        try await send("family/schedule", signedIn: true)
    }

    func setRSVP(playerId: String, eventType: EventType, eventId: String, status: RSVPStatus) async throws(APIFailure) -> RSVPSaved {
        try await send("rsvps", method: "PUT", body: [
            "playerId": playerId, "eventType": eventType.rawValue, "eventId": eventId, "status": status.rawValue,
        ], signedIn: true)
    }

    /// "I'll do it": the server keeps the spot under the family's first kid on that team.
    func takeJobSpot(jobId: String) async throws(APIFailure) -> JobUpdated {
        try await send("jobs/\(jobId)/spots", method: "POST", body: [String: String](), signedIn: true)
    }

    /// "Can't do it".
    func giveBackJobSpot(jobId: String, signupId: String) async throws(APIFailure) -> JobUpdated {
        try await send("jobs/\(jobId)/spots/\(signupId)", method: "DELETE", signedIn: true)
    }

    // MARK: To do

    func familyTasks() async throws(APIFailure) -> FamilyTodoList {
        try await send("family/tasks", signedIn: true)
    }

    /// Done (`done: true`), or Undo of the family's own check, for one row's kids. Returns the list again.
    func setTaskDone(taskId: String, playerIds: [String], done: Bool) async throws(APIFailure) -> FamilyTodoList {
        try await send("family/tasks", method: "PUT", body: TaskDoneBody(taskId: taskId, playerIds: playerIds, done: done), signedIn: true)
    }

    // MARK: Finances

    func familyFinances() async throws(APIFailure) -> FamilyFinances {
        try await send("family/finances", signedIn: true)
    }

    /// "I sent a payment". `clientKey` stays the same across retries, so a retry makes one claim.
    func sendClaim(_ body: ClaimBody) async throws(APIFailure) -> FamilyFinances {
        try await send("family/finances/claims", method: "POST", body: body, signedIn: true)
    }

    /// Cancel, while staff haven't confirmed it.
    func cancelClaim(_ claimId: String) async throws(APIFailure) -> FamilyFinances {
        try await send("family/finances/claims/\(claimId)", method: "DELETE", signedIn: true)
    }

    // MARK: Feed

    /// Every team the person has kids on, newest first; `before` pages back.
    func feed(before: String? = nil, limit: Int = 15) async throws(APIFailure) -> FeedPage {
        var query = [URLQueryItem(name: "limit", value: String(limit))]
        if let before { query.append(URLQueryItem(name: "before", value: before)) }
        return try await send("feed", query: query, signedIn: true)
    }

    func post(_ postId: String) async throws(APIFailure) -> PostDetail {
        try await send("feed/posts/\(postId)", signedIn: true)
    }

    /// Sets the like to `liked` (never a toggle, so a retry can't undo it).
    func setLiked(_ postId: String, _ liked: Bool) async throws(APIFailure) -> PostDetail {
        try await send("feed/posts/\(postId)/like", method: "PUT", body: ["liked": liked], signedIn: true)
    }

    /// `clientId` stays the same across retries, so a retry posts once.
    func comment(on postId: String, body: String, clientId: String) async throws(APIFailure) -> PostDetail {
        try await send("feed/posts/\(postId)/comments", method: "POST", body: CommentBody(clientId: clientId, body: body), signedIn: true)
    }

    func deleteComment(_ commentId: String, on postId: String) async throws(APIFailure) -> PostDetail {
        try await send("feed/posts/\(postId)/comments/\(commentId)", method: "DELETE", signedIn: true)
    }

    func deletePost(_ postId: String) async throws(APIFailure) {
        let _: Empty = try await send("feed/posts/\(postId)", method: "DELETE", signedIn: true)
    }

    /// Upload addresses for one picked file and its copies, in the order asked.
    func uploadTargets(teamId: String, files: [UploadFile]) async throws(APIFailure) -> [UploadTarget] {
        let answer: UploadTargets = try await send("feed/uploads", method: "POST", body: UploadsBody(teamId: teamId, files: files), signedIn: true)
        return answer.uploads
    }

    /// Sends a file (already written as a multipart body, `MultipartFile`) to
    /// its upload address. The answer comes once the server has it (a feed
    /// file is then a draft), and is the file host's own JSON (`UploadedFile`).
    @discardableResult
    func upload(_ body: URL, to target: UploadTarget, boundary: String, progress: @escaping @Sendable (Double) -> Void) async throws(APIFailure) -> Data {
        var request = URLRequest(url: target.url, timeoutInterval: 120)
        request.httpMethod = target.method
        for (name, value) in target.headers { request.setValue(value, forHTTPHeaderField: name) }
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        let response: URLResponse
        let data: Data
        do {
            (data, response) = try await session.upload(for: request, fromFile: body, delegate: UploadProgress(progress))
        } catch {
            throw .offline
        }
        guard let http = response as? HTTPURLResponse else { throw .unreadable }
        guard (200..<300).contains(http.statusCode) else {
            // The file host's own errors aren't in BenchTalk's shape
            throw .server(APIError(status: http.statusCode, code: .badRequest, message: "That file didn't upload. Try again.", storeURL: nil))
        }
        return data
    }

    /// The person's drafts become one post; a retry returns the same post.
    func publish(_ body: PublishBody) async throws(APIFailure) -> PostDetail {
        try await send("feed/posts", method: "POST", body: body, signedIn: true)
    }

    /// Drafts taken out before posting, or a post given up.
    func discardUploads(_ keys: [String]) async throws(APIFailure) {
        let _: Empty = try await send("feed/uploads/discard", method: "POST", body: ["keys": keys], signedIn: true)
    }

    /// A post or a comment (`kind`), from the feed.
    func report(_ kind: String, _ targetId: String, reason: ReportReason) async throws(APIFailure) -> Created {
        try await send("reports", method: "POST", body: ["kind": kind, "targetId": targetId, "reason": reason.rawValue], signedIn: true)
    }

    // MARK: Messages

    func familyConversations() async throws(APIFailure) -> ConversationList {
        try await send("family/conversations", signedIn: true)
    }

    /// The private thread with a staff member the family hasn't written to yet, made the first time.
    func openConversation(teamId: String, staffId: String) async throws(APIFailure) -> ConversationOpened {
        try await send("family/conversations", method: "POST", body: ["teamId": teamId, "staffId": staffId], signedIn: true)
    }

    // MARK: The coach side

    func teamHome(_ teamId: String) async throws(APIFailure) -> TeamHome {
        try await send("teams/\(teamId)/home", signedIn: true)
    }

    func teamSchedule(_ teamId: String) async throws(APIFailure) -> TeamSchedule {
        try await send("teams/\(teamId)/schedule", signedIn: true)
    }

    private func eventPath(_ teamId: String, _ type: EventType, _ eventId: String) -> String {
        "teams/\(teamId)/events/\(type.rawValue)/\(eventId)"
    }

    func staffEvent(_ teamId: String, _ type: EventType, _ eventId: String) async throws(APIFailure) -> StaffEvent {
        try await send(eventPath(teamId, type, eventId), signedIn: true)
    }

    /// Staff answering for a family
    func answerFor(_ playerId: String, status: RSVPStatus, teamId: String, _ type: EventType, _ eventId: String) async throws(APIFailure) -> StaffEvent {
        try await send(eventPath(teamId, type, eventId) + "/rsvps", method: "PUT", body: ["playerId": playerId, "status": status.rawValue], signedIn: true)
    }

    func addJob(_ job: JobFields, teamId: String, _ type: EventType, _ eventId: String) async throws(APIFailure) -> StaffEvent {
        try await send(eventPath(teamId, type, eventId) + "/jobs", method: "POST", body: job, signedIn: true)
    }

    func editJob(_ jobId: String, _ job: JobFields, teamId: String, _ type: EventType, _ eventId: String) async throws(APIFailure) -> StaffEvent {
        try await send(eventPath(teamId, type, eventId) + "/jobs/\(jobId)", method: "PATCH", body: job, signedIn: true)
    }

    func deleteJob(_ jobId: String, teamId: String, _ type: EventType, _ eventId: String) async throws(APIFailure) -> StaffEvent {
        try await send(eventPath(teamId, type, eventId) + "/jobs/\(jobId)", method: "DELETE", signedIn: true)
    }

    /// `who` is a key from the event's `assignable`
    func assignJob(_ jobId: String, to who: String, teamId: String, _ type: EventType, _ eventId: String) async throws(APIFailure) -> StaffEvent {
        try await send(eventPath(teamId, type, eventId) + "/jobs/\(jobId)/holders", method: "POST", body: ["who": who], signedIn: true)
    }

    func unassignJob(_ jobId: String, signupId: String, teamId: String, _ type: EventType, _ eventId: String) async throws(APIFailure) -> StaffEvent {
        try await send(eventPath(teamId, type, eventId) + "/jobs/\(jobId)/holders/\(signupId)", method: "DELETE", signedIn: true)
    }

    /// "holders": remind the people on it; "volunteers": ask families to take the open spots
    func remindJob(_ jobId: String, to: String, teamId: String, _ type: EventType, _ eventId: String) async throws(APIFailure) -> StaffEvent {
        try await send(eventPath(teamId, type, eventId) + "/jobs/\(jobId)/reminders", method: "POST", body: ["to": to], signedIn: true)
    }

    func eventReminder(teamId: String, _ type: EventType, _ eventId: String) async throws(APIFailure) -> EventReminder {
        try await send(eventPath(teamId, type, eventId) + "/remind", signedIn: true)
    }

    func sendReminder(_ body: RemindBody, teamId: String, _ type: EventType, _ eventId: String) async throws(APIFailure) -> Reminded {
        try await send(eventPath(teamId, type, eventId) + "/remind", method: "POST", body: body, signedIn: true)
    }

    // MARK: The lineup planner (lineups.planner)

    func lineup(_ teamId: String, gameId: String) async throws(APIFailure) -> LineupPage {
        try await send("teams/\(teamId)/games/\(gameId)/lineup", signedIn: true)
    }

    /// One change; the planner as it is now. 400 with the reason when it can't be made.
    func editLineup(_ teamId: String, gameId: String, _ edit: LineupEdit) async throws(APIFailure) -> LineupPage {
        try await send("teams/\(teamId)/games/\(gameId)/lineup", method: "POST", body: edit, signedIn: true)
    }

    // MARK: Adding and editing the schedule (schedule.staff)

    /// `tournament`: start in it, on its first day
    func newGameForm(_ teamId: String, tournament: String? = nil) async throws(APIFailure) -> GameForm {
        try await send("teams/\(teamId)/games/new", query: tournament.map { [URLQueryItem(name: "tournament", value: $0)] } ?? [], signedIn: true)
    }

    func createGame(_ teamId: String, _ body: GameBody) async throws(APIFailure) -> Created {
        try await send("teams/\(teamId)/games", method: "POST", body: body, signedIn: true)
    }

    func gameForm(_ teamId: String, _ gameId: String) async throws(APIFailure) -> GameForm {
        try await send("teams/\(teamId)/games/\(gameId)", signedIn: true)
    }

    func updateGame(_ teamId: String, _ gameId: String, _ body: GameBody) async throws(APIFailure) -> GameForm {
        try await send("teams/\(teamId)/games/\(gameId)", method: "PATCH", body: body, signedIn: true)
    }

    func newPracticeForm(_ teamId: String) async throws(APIFailure) -> PracticeForm {
        try await send("teams/\(teamId)/practices/new", signedIn: true)
    }

    func createPractices(_ teamId: String, _ body: NewPracticeBody) async throws(APIFailure) -> PracticesCreated {
        try await send("teams/\(teamId)/practices", method: "POST", body: body, signedIn: true)
    }

    func practiceForm(_ teamId: String, _ practiceId: String) async throws(APIFailure) -> PracticeForm {
        try await send("teams/\(teamId)/practices/\(practiceId)", signedIn: true)
    }

    func updatePractice(_ teamId: String, _ practiceId: String, _ body: PracticeBody) async throws(APIFailure) -> PracticeForm {
        try await send("teams/\(teamId)/practices/\(practiceId)", method: "PATCH", body: body, signedIn: true)
    }

    func setPracticeStatus(_ teamId: String, _ practiceId: String, _ body: PracticeStatusBody) async throws(APIFailure) -> PracticeForm {
        try await send("teams/\(teamId)/practices/\(practiceId)/status", method: "POST", body: body, signedIn: true)
    }

    /// `andLater`: the later practices in its series too
    func deletePractice(_ teamId: String, _ practiceId: String, andLater: Bool) async throws(APIFailure) -> PracticesDeleted {
        try await send("teams/\(teamId)/practices/\(practiceId)", method: "DELETE", query: andLater ? [URLQueryItem(name: "andLater", value: "1")] : [], signedIn: true)
    }

    func createTournament(_ teamId: String, _ body: TournamentBody) async throws(APIFailure) -> Created {
        try await send("teams/\(teamId)/tournaments", method: "POST", body: body, signedIn: true)
    }

    func tournament(_ teamId: String, _ tournamentId: String) async throws(APIFailure) -> TournamentPage {
        try await send("teams/\(teamId)/tournaments/\(tournamentId)", signedIn: true)
    }

    func updateTournament(_ teamId: String, _ tournamentId: String, _ body: TournamentBody) async throws(APIFailure) -> TournamentPage {
        try await send("teams/\(teamId)/tournaments/\(tournamentId)", method: "PATCH", body: body, signedIn: true)
    }

    func deleteTournament(_ teamId: String, _ tournamentId: String) async throws(APIFailure) -> Deleted {
        try await send("teams/\(teamId)/tournaments/\(tournamentId)", method: "DELETE", signedIn: true)
    }

    // MARK: The coach's Messages (messages.staff)

    func teamConversations(_ teamId: String) async throws(APIFailure) -> StaffConversationList {
        try await send("teams/\(teamId)/conversations", signedIn: true)
    }

    // MARK: Emails to sort and family notes (messages.email-sorting)

    func emailsToSort(_ teamId: String) async throws(APIFailure) -> EmailsToSort {
        try await send("teams/\(teamId)/emails-to-sort", signedIn: true)
    }

    func sortEmail(_ teamId: String, _ emailId: String, _ body: SortEmailBody) async throws(APIFailure) -> EmailSorted {
        try await send("teams/\(teamId)/emails-to-sort/\(emailId)", method: "POST", body: body, signedIn: true)
    }

    func teamReports(_ teamId: String) async throws(APIFailure) -> TeamReports {
        try await send("teams/\(teamId)/reports", signedIn: true)
    }

    func resolveReport(_ teamId: String, _ reportId: String, _ body: ResolveReportBody) async throws(APIFailure) -> TeamReports {
        try await send("teams/\(teamId)/reports/\(reportId)", method: "POST", body: body, signedIn: true)
    }

    // MARK: Roster

    func roster(_ teamId: String) async throws(APIFailure) -> TeamRoster {
        try await send("teams/\(teamId)/players", signedIn: true)
    }

    func newPlayerForm(_ teamId: String) async throws(APIFailure) -> PlayerForm {
        try await send("teams/\(teamId)/players/new", signedIn: true)
    }

    func playerForm(_ teamId: String, _ playerId: String) async throws(APIFailure) -> PlayerForm {
        try await send("teams/\(teamId)/players/\(playerId)", signedIn: true)
    }

    func addPlayer(_ teamId: String, _ body: PlayerBody) async throws(APIFailure) -> PlayerSaved {
        try await send("teams/\(teamId)/players", method: "POST", body: body, signedIn: true)
    }

    func savePlayer(_ teamId: String, _ playerId: String, _ body: PlayerBody) async throws(APIFailure) -> PlayerSaved {
        try await send("teams/\(teamId)/players/\(playerId)", method: "PUT", body: body, signedIn: true)
    }

    /// Yesterday becomes a current guest's last day; the form as it is now.
    func endGuest(_ teamId: String, _ playerId: String) async throws(APIFailure) -> PlayerForm {
        try await send("teams/\(teamId)/players/\(playerId)/end-guest", method: "POST", signedIn: true)
    }

    /// 409 with the reason when they can't be removed (money history, saved lineups).
    func removePlayer(_ teamId: String, _ playerId: String) async throws(APIFailure) {
        let _: Empty = try await send("teams/\(teamId)/players/\(playerId)", method: "DELETE", signedIn: true)
    }

    func playerPhotoTarget(_ teamId: String, file: UploadFile) async throws(APIFailure) -> UploadTarget {
        let answer: PlayerPhotoTarget = try await send("teams/\(teamId)/players/photo", method: "POST", body: file, signedIn: true)
        return answer.upload
    }

    // MARK: Families (roster.families)

    func families(_ teamId: String) async throws(APIFailure) -> TeamFamilies {
        try await send("teams/\(teamId)/families", signedIn: true)
    }

    /// Emails families: never retried by the app.
    func inviteFamilies(_ teamId: String, _ body: InviteBody) async throws(APIFailure) -> InvitesSent {
        try await send("teams/\(teamId)/families/invite", method: "POST", body: body, signedIn: true, timeout: 120)
    }

    /// The owner only: a staff role, or "parent"
    func setFamilyRole(_ teamId: String, _ body: RoleBody) async throws(APIFailure) -> RoleChanged {
        try await send("teams/\(teamId)/families/role", method: "POST", body: body, signedIn: true)
    }

    func family(_ teamId: String, email: String) async throws(APIFailure) -> FamilyDetail {
        try await send("teams/\(teamId)/families/family", query: [URLQueryItem(name: "email", value: email)], signedIn: true)
    }

    /// Edit family (an email) or Add family (none, optionally a player to start with)
    func householdForm(_ teamId: String, email: String?, playerId: String? = nil) async throws(APIFailure) -> HouseholdForm {
        var query: [URLQueryItem] = []
        if let email { query.append(URLQueryItem(name: "email", value: email)) }
        if let playerId { query.append(URLQueryItem(name: "playerId", value: playerId)) }
        return try await send("teams/\(teamId)/families/household", query: query, signedIn: true)
    }

    /// With `invite`, emails families: never retried by the app.
    func saveHousehold(_ teamId: String, _ body: FamilyHouseholdBody) async throws(APIFailure) -> HouseholdSaved {
        try await send("teams/\(teamId)/families/household", method: "POST", body: body, signedIn: true, timeout: 120)
    }

    func removeHousehold(_ teamId: String, email: String) async throws(APIFailure) {
        let _: Empty = try await send(
            "teams/\(teamId)/families/household", method: "DELETE", query: [URLQueryItem(name: "email", value: email)], signedIn: true
        )
    }

    // MARK: Finances (staff)

    func finances(_ teamId: String) async throws(APIFailure) -> TeamFinances {
        try await send("teams/\(teamId)/finances", signedIn: true)
    }

    /// Record it, Confirm it arrived, Dismiss, Undo or Send receipt: the tab as it is now
    func financesAction(_ teamId: String, _ action: FinanceAction) async throws(APIFailure) -> FinancesActed {
        try await send("teams/\(teamId)/finances", method: "POST", body: action, signedIn: true, timeout: 60)
    }

    /// `type`: player or staff
    func memberFinances(_ teamId: String, type: String, id: String) async throws(APIFailure) -> MemberFinances {
        try await send("teams/\(teamId)/finances/\(type)/\(id)", signedIn: true)
    }

    /// Record a payment, Pay back, Undo or Send receipt: their page as it is now
    func memberFinancesAction(_ teamId: String, type: String, id: String, _ action: FinanceAction) async throws(APIFailure) -> MemberActed {
        try await send("teams/\(teamId)/finances/\(type)/\(id)", method: "POST", body: action, signedIn: true, timeout: 60)
    }

    /// GET /teams/:teamId/finances/expenses: what New expense offers (finances.expenses)
    func newExpenseOptions(_ teamId: String) async throws(APIFailure) -> NewExpenseOptions {
        try await send("teams/\(teamId)/finances/expenses", signedIn: true)
    }

    /// POST /teams/:teamId/finances/expenses: makes it with who shares it
    func createExpense(_ teamId: String, _ body: ExpenseBody) async throws(APIFailure) -> ExpenseCreated {
        try await send("teams/\(teamId)/finances/expenses", method: "POST", body: body, signedIn: true, timeout: 60)
    }

    /// GET /teams/:teamId/finances/expenses/:itemId
    func expense(_ teamId: String, _ itemId: String) async throws(APIFailure) -> ExpensePage {
        try await send("teams/\(teamId)/finances/expenses/\(itemId)", signedIn: true)
    }

    /// POST /teams/:teamId/finances/expenses/:itemId { action, ... }: the page as it is now
    func expenseAction(_ teamId: String, _ itemId: String, _ body: ExpenseBody) async throws(APIFailure) -> ExpenseActed {
        try await send("teams/\(teamId)/finances/expenses/\(itemId)", method: "POST", body: body, signedIn: true, timeout: 60)
    }

    /// GET /teams/:teamId/finances/invoices
    func invoices(_ teamId: String) async throws(APIFailure) -> InvoicesPage {
        try await send("teams/\(teamId)/finances/invoices", signedIn: true)
    }

    /// POST /teams/:teamId/finances/invoices { action, ... }: send or save an email, the page as it is now
    func invoicesAction(_ teamId: String, _ action: InvoiceAction) async throws(APIFailure) -> InvoicesActed {
        try await send("teams/\(teamId)/finances/invoices", method: "POST", body: action, signedIn: true, timeout: 90)
    }

    // MARK: Team settings

    func teamSettings(_ teamId: String) async throws(APIFailure) -> TeamSettings {
        try await send("teams/\(teamId)/settings", signedIn: true)
    }

    /// POST /teams/:teamId/settings { action, ... }: the page as it is now and what it did
    func teamSettingsAction(_ teamId: String, _ action: TeamSettingsAction) async throws(APIFailure) -> TeamSettingsActed {
        try await send("teams/\(teamId)/settings", method: "POST", body: action, signedIn: true, timeout: 60)
    }

    /// POST /teams/:teamId/finances/invoices { action: "preview", ... }: nothing is stored
    func previewEmail(_ teamId: String, _ action: InvoiceAction) async throws(APIFailure) -> EmailPreviewed {
        try await send("teams/\(teamId)/finances/invoices", method: "POST", body: action, signedIn: true)
    }

    // MARK: Tasks (staff)

    func tasks(_ teamId: String) async throws(APIFailure) -> TeamTasks {
        try await send("teams/\(teamId)/tasks", signedIn: true)
    }

    func task(_ teamId: String, _ taskId: String) async throws(APIFailure) -> TaskDetail {
        try await send("teams/\(teamId)/tasks/\(taskId)", signedIn: true)
    }

    func createTask(_ teamId: String, _ body: TaskBody) async throws(APIFailure) -> TaskDetail {
        try await send("teams/\(teamId)/tasks", method: "POST", body: body, signedIn: true)
    }

    func updateTask(_ teamId: String, _ taskId: String, _ body: TaskBody) async throws(APIFailure) -> TaskDetail {
        try await send("teams/\(teamId)/tasks/\(taskId)", method: "PATCH", body: body, signedIn: true)
    }

    func deleteTask(_ teamId: String, _ taskId: String) async throws(APIFailure) {
        let _: Empty = try await send("teams/\(teamId)/tasks/\(taskId)", method: "DELETE", signedIn: true)
    }

    /// Confirm, take back, add, take off, or a note: the page comes back, siblings and all
    func changeTaskPlayers(_ teamId: String, _ taskId: String, _ body: TaskPlayersBody) async throws(APIFailure) -> TaskDetail {
        try await send("teams/\(teamId)/tasks/\(taskId)/players", method: "POST", body: body, signedIn: true)
    }

    /// Your thread with the family and their open tasks drafted. Sends nothing.
    func taskMessage(_ teamId: String, email: String) async throws(APIFailure) -> TaskMessage {
        try await send("teams/\(teamId)/tasks/message", method: "POST", body: TaskMessageBody(email: email), signedIn: true)
    }

    func remindForm(_ teamId: String) async throws(APIFailure) -> RemindForm {
        try await send("teams/\(teamId)/tasks/remind", signedIn: true)
    }

    /// Messages, pushes and emails families: never retried by the app.
    func remindTasks(_ teamId: String, _ body: TaskRemindBody) async throws(APIFailure) -> TasksReminded {
        try await send("teams/\(teamId)/tasks/remind", method: "POST", body: body, signedIn: true, timeout: 120)
    }

    func familyNotes(_ teamId: String, family: String) async throws(APIFailure) -> FamilyNotes {
        try await send("teams/\(teamId)/family-notes", query: [URLQueryItem(name: "family", value: family)], signedIn: true)
    }

    func addFamilyNote(_ teamId: String, _ note: NewFamilyNote) async throws(APIFailure) -> FamilyNotes {
        try await send("teams/\(teamId)/family-notes", method: "POST", body: note, signedIn: true)
    }

    func deleteFamilyNote(_ teamId: String, _ noteId: String, family: String) async throws(APIFailure) -> FamilyNotes {
        try await send("teams/\(teamId)/family-notes/\(noteId)", method: "DELETE", query: [URLQueryItem(name: "family", value: family)], signedIn: true)
    }

    func channelForm(_ teamId: String) async throws(APIFailure) -> ChannelForm {
        try await send("teams/\(teamId)/channels", signedIn: true)
    }

    func createChannel(_ teamId: String, _ body: NewChannelBody) async throws(APIFailure) -> ConversationOpened {
        try await send("teams/\(teamId)/channels", method: "POST", body: body, signedIn: true)
    }

    func teamPeople(_ teamId: String) async throws(APIFailure) -> PeopleToMessage {
        try await send("teams/\(teamId)/people", signedIn: true)
    }

    /// One family and no name opens the private thread with them; anything else is a group.
    func startTeamConversation(_ teamId: String, keys: [String], name: String?) async throws(APIFailure) -> ConversationOpened {
        try await send("teams/\(teamId)/conversations", method: "POST", body: StaffStartBody(keys: keys, name: name), signedIn: true)
    }

    // MARK: Announcements (coach)

    func announcements(_ teamId: String) async throws(APIFailure) -> AnnouncementList {
        try await send("teams/\(teamId)/announcements", signedIn: true)
    }

    func announcementCompose(_ teamId: String) async throws(APIFailure) -> AnnouncementCompose {
        try await send("teams/\(teamId)/announcements/new", signedIn: true)
    }

    /// Emails every family picked: never retried on its own, since a second
    /// call is a second announcement. One email per family takes a while.
    func sendAnnouncement(_ teamId: String, _ draft: AnnouncementDraft) async throws(APIFailure) -> AnnouncementSent {
        try await send("teams/\(teamId)/announcements", method: "POST", body: draft, signedIn: true, timeout: 120)
    }

    /// "Send a test to me": the email, to your own inbox. Nothing is recorded.
    func sendAnnouncementTest(_ teamId: String, _ draft: AnnouncementDraft) async throws(APIFailure) -> AnnouncementTestSent {
        try await send("teams/\(teamId)/announcements/test", method: "POST", body: draft, signedIn: true, timeout: 60)
    }

    func announcementTracker(_ teamId: String, _ id: String) async throws(APIFailure) -> AnnouncementTracker {
        try await send("teams/\(teamId)/announcements/\(id)", signedIn: true)
    }

    func remindAnnouncement(_ teamId: String, _ id: String) async throws(APIFailure) -> AnnouncementReminded {
        try await send("teams/\(teamId)/announcements/\(id)/remind", method: "POST", signedIn: true, timeout: 120)
    }

    func retryAnnouncement(_ teamId: String, _ id: String) async throws(APIFailure) -> AnnouncementRetried {
        try await send("teams/\(teamId)/announcements/\(id)/retry", method: "POST", signedIn: true, timeout: 120)
    }

    /// Mark done (clears "Reply waiting") or not, in your private thread with a family.
    func markDone(_ conversationId: String, done: Bool) async throws(APIFailure) {
        let _: Empty = try await send("conversations/\(conversationId)/done", method: "POST", body: DoneBody(done: done), signedIn: true)
    }

    /// Counts as unread until it's opened again. Leave without posting /read after it.
    func markUnread(_ conversationId: String) async throws(APIFailure) {
        let _: Empty = try await send("conversations/\(conversationId)/unread", method: "POST", signedIn: true)
    }

    /// Emails your message to the family again after its email didn't go out.
    func emailAgain(in conversationId: String, messageId: String) async throws(APIFailure) -> MessageUpdated {
        try await send("conversations/\(conversationId)/messages/\(messageId)/email", method: "POST", signedIn: true)
    }

    // MARK: Group chats (messages.groups)

    func peopleToMessage(teamId: String) async throws(APIFailure) -> PeopleToMessage {
        try await send("family/people", query: [URLQueryItem(name: "teamId", value: teamId)], signedIn: true)
    }

    /// One staff member and no name opens the private thread; anything else is a group.
    func startConversation(_ body: StartBody) async throws(APIFailure) -> ConversationOpened {
        try await send("family/conversations", method: "POST", body: body, signedIn: true)
    }

    func conversationPeople(_ conversationId: String) async throws(APIFailure) -> ConversationPeople {
        try await send("conversations/\(conversationId)/people", signedIn: true)
    }

    func changePeople(_ conversationId: String, _ change: PeopleChange) async throws(APIFailure) -> ConversationPeople {
        try await send("conversations/\(conversationId)/people", method: "POST", body: change, signedIn: true)
    }

    /// The newest top-level messages, or the ones before `before` when paging back.
    func messages(in conversationId: String, before: String? = nil, limit: Int = 30) async throws(APIFailure) -> ConversationPage {
        var query = [URLQueryItem(name: "limit", value: String(limit))]
        if let before { query.append(URLQueryItem(name: "before", value: before)) }
        return try await send("conversations/\(conversationId)/messages", query: query, signedIn: true)
    }

    func replies(in conversationId: String, to messageId: String) async throws(APIFailure) -> ThreadReplies {
        try await send("conversations/\(conversationId)/messages/\(messageId)/replies", signedIn: true)
    }

    /// `clientId` stays the same across retries, so a retried send posts once.
    /// `email`: staff in a private thread also email it to the family (ignored for anyone else and for replies).
    func sendMessage(in conversationId: String, body: String, clientId: String, replyTo: String?, email: Bool = false) async throws(APIFailure) -> MessageUpdated {
        try await send("conversations/\(conversationId)/messages", method: "POST",
                       body: SendBody(body: body, clientId: clientId, replyTo: replyTo, email: email ? true : nil), signedIn: true)
    }

    /// Adds the reaction, or takes it back.
    func react(in conversationId: String, to messageId: String, emoji: String) async throws(APIFailure) -> MessageUpdated {
        try await send("conversations/\(conversationId)/messages/\(messageId)/reactions", method: "POST", body: ["emoji": emoji], signedIn: true)
    }

    /// Got it on an announcement.
    func acknowledge(in conversationId: String, messageId: String) async throws(APIFailure) -> MessageUpdated {
        try await send("conversations/\(conversationId)/messages/\(messageId)/ack", method: "POST", signedIn: true)
    }

    func deleteMessage(in conversationId: String, messageId: String) async throws(APIFailure) -> MessageUpdated {
        try await send("conversations/\(conversationId)/messages/\(messageId)", method: "DELETE", signedIn: true)
    }

    /// Everything in it counts as read. Only while the person is looking at it.
    func markRead(_ conversationId: String) async throws(APIFailure) {
        let _: Empty = try await send("conversations/\(conversationId)/read", method: "POST", signedIn: true)
    }

    // MARK: Report, block, terms

    func reportMessage(_ messageId: String, reason: ReportReason) async throws(APIFailure) -> Created {
        try await send("reports", method: "POST", body: ["kind": "message", "targetId": messageId, "reason": reason.rawValue], signedIn: true)
    }

    func blocked() async throws(APIFailure) -> BlockedPeople {
        try await send("blocks", signedIn: true)
    }

    func setBlocked(_ userId: String, _ blocked: Bool) async throws(APIFailure) {
        let _: Empty = try await send("blocks", method: "POST", body: BlockBody(userId: userId, blocked: blocked), signedIn: true)
    }

    func acceptTerms(version: String) async throws(APIFailure) {
        let _: Empty = try await send("terms", method: "POST", body: ["version": version], signedIn: true)
    }

    // MARK: Settings (account.settings, schedule.calendar-feed, account.delete)

    func account() async throws(APIFailure) -> Account {
        try await send("account", signedIn: true)
    }

    func updateName(_ name: String) async throws(APIFailure) -> Account {
        try await send("account", method: "PATCH", body: ["name": name], signedIn: true)
    }

    func setNotification(_ kind: String, channel: NotificationChannel, on: Bool) async throws(APIFailure) -> Account {
        try await send("account/notifications", method: "PUT", body: NotificationBody(kind: kind, channel: channel.rawValue, on: on), signedIn: true)
    }

    func resetCalendar() async throws(APIFailure) -> Account {
        try await send("account/calendar/reset", method: "POST", body: [String: String](), signedIn: true)
    }

    // MARK: Your family (roster.household)

    func households() async throws(APIFailure) -> Households {
        try await send("family/household", signedIn: true)
    }

    func changeHousehold(_ body: HouseholdBody) async throws(APIFailure) -> HouseholdChange {
        try await send("family/household", method: "POST", body: body, signedIn: true)
    }

    func deletePlan() async throws(APIFailure) -> AccountDeletePlan {
        try await send("account/delete", signedIn: true)
    }

    func deleteAccount() async throws(APIFailure) {
        let _: Empty = try await send("account/delete", method: "POST", body: ["confirm": true], signedIn: true)
    }

    // MARK: Invites (auth.join-invite)

    /// No sign-in: the invite link is opened before there's an account.
    func invite(_ code: String) async throws(APIFailure) -> InviteAnswer {
        try await send("invites/\(code)")
    }

    func acceptInvite(_ code: String) async throws(APIFailure) -> InviteAccepted {
        try await send("invites/\(code)/accept", method: "POST", body: [String: String](), signedIn: true)
    }

    // MARK: Push (account.push)

    /// This phone's push token, sent on every launch once notifications are allowed.
    func savePushToken(_ token: String, environment: String) async throws(APIFailure) {
        let _: Empty = try await send("push/device", method: "PUT", body: ["token": token, "environment": environment], signedIn: true)
    }

    /// One notification to this phone only, with Apple's answer.
    func sendTestPush() async throws(APIFailure) -> PushTestResult {
        try await send("push/test", method: "POST", body: [String: String](), signedIn: true)
    }

    private nonisolated struct NotificationBody: Encodable, Sendable {
        let kind: String
        let channel: String
        let on: Bool
    }

    private nonisolated struct UploadsBody: Encodable, Sendable {
        let teamId: String
        let files: [UploadFile]
    }

    private nonisolated struct BlockBody: Encodable, Sendable {
        let userId: String
        let blocked: Bool
    }

    // MARK: Plumbing

    /// "iPhone": a name for the device in the server's session list. iOS only
    /// gives apps the model, not the name someone gave their phone.
    static var deviceName: String { UIDevice.current.model }

    nonisolated private struct Empty: Decodable, Sendable {}

    func request(
        _ path: String, method: String = "GET", query: [URLQueryItem] = [], body: (any Encodable & Sendable)? = nil, signedIn: Bool = false,
        timeout: TimeInterval = 20
    ) -> URLRequest {
        var url = client.apiBase.appending(path: "api/v1").appending(path: path)
        if !query.isEmpty { url.append(queryItems: query) }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = method
        request.setValue(client.header, forHTTPHeaderField: "BenchTalk-Client")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if signedIn, let token = tokens.read() {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try? JSONEncoder().encode(body)
        }
        return request
    }

    private func send<T: Decodable & Sendable>(
        _ path: String, method: String = "GET", query: [URLQueryItem] = [], body: (any Encodable & Sendable)? = nil, signedIn: Bool = false,
        timeout: TimeInterval = 20
    ) async throws(APIFailure) -> T {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request(path, method: method, query: query, body: body, signedIn: signedIn, timeout: timeout))
        } catch {
            throw .offline
        }
        guard let http = response as? HTTPURLResponse else { throw .unreadable }
        guard (200..<300).contains(http.statusCode) else {
            throw .server(APIError.from(status: http.statusCode, body: data))
        }
        if http.statusCode == 204 || data.isEmpty, let empty = Empty() as? T { return empty }
        do {
            return try await Self.decode(data)
        } catch {
            throw .unreadable
        }
    }

    /// Off the main thread: a page of messages or posts takes long enough to
    /// read that doing it on the main thread drops frames mid-scroll, and an
    /// open thread reloads every few seconds.
    @concurrent
    nonisolated private static func decode<T: Decodable & Sendable>(_ data: Data) async throws -> T {
        try JSONDecoder.api.decode(T.self, from: data)
    }
}

/// Reports an upload's progress (0 to 1) as the bytes go out.
private nonisolated final class UploadProgress: NSObject, URLSessionTaskDelegate, Sendable {
    private let report: @Sendable (Double) -> Void

    init(_ report: @escaping @Sendable (Double) -> Void) {
        self.report = report
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        guard totalBytesExpectedToSend > 0 else { return }
        report(Double(totalBytesSent) / Double(totalBytesExpectedToSend))
    }
}
