import Foundation
import Observation

/// What the app shows, and the one place that decides it. Every API call goes
/// through here, so a 401 `unauthorized` or a 426 from any of them signs out
/// or shows the update screen the same way.
@Observable
final class AppModel {
    enum Phase: Equatable {
        /// The launch animation, until /config (and /me, with a token) answer.
        case launching
        /// The first /config got no answer. Never signs anyone out.
        case unreachable
        case updateRequired(UpdateInfo)
        case signedOut
        case signedIn(Me)
    }

    struct UpdateInfo: Equatable {
        let current: String
        let minimum: String?
        let storeURL: URL?
    }

    private(set) var phase: Phase = .launching
    private(set) var config: AppConfig?
    private(set) var tokenExpires: Date?
    /// A newer version is out, but this one still works.
    var updateAvailable: Bool { config?.client.status == .updateAvailable }
    /// A conversation to open on the coach Messages tab, from another tab (a family's Message button).
    /// CoachHome switches to Messages and the Messages tab opens it, then sets this back to nil.
    var coachThreadToOpen: String?
    /// Words to start a thread's box with, by conversation id (Tasks' Message drafts
    /// a family's open tasks). The thread takes it once, the first time it opens.
    var threadDrafts: [String: String] = [:]

    let api: APIClient
    /// Push on this phone (account.push)
    let push: PushCenter
    private let tokens: TokenStore
    private let defaults: UserDefaults
    private var refreshing = false

    init(api: APIClient, tokens: TokenStore, defaults: UserDefaults = .standard, push: PushCenter = PushCenter()) {
        self.api = api
        self.tokens = tokens
        self.defaults = defaults
        self.push = push
        // The Keychain outlives a delete and reinstall; a fresh install starts signed out.
        if !defaults.bool(forKey: Keys.installed) {
            tokens.clear()
            defaults.set(true, forKey: Keys.installed)
        }
        tokenExpires = defaults.object(forKey: Keys.tokenExpires) as? Date
        lastSide = defaults.string(forKey: Keys.lastSide).flatMap(Side.init(rawValue:))
        push.onToken = { [weak self] token in
            Task { await self?.sendPushToken(token) }
        }
    }

    convenience init() {
        let tokens = KeychainTokenStore()
        self.init(api: APIClient(client: .current, tokens: tokens), tokens: tokens, push: .shared)
    }

    func isOn(_ feature: FeatureID) -> Bool { config?.features.isOn(feature) == true }

    var client: ClientInfo { api.client }

    // MARK: Launch and foreground

    /// False while the launch animation shows: until /config (and /me) answer,
    /// and at least 0.6 s so it never flashes.
    private(set) var launched = false

    func start() async {
        let shown = ContinuousClock.now
        await refresh()
        let left = Duration.milliseconds(600) - (ContinuousClock.now - shown)
        if left > .zero { try? await Task.sleep(for: left) }
        launched = true
    }

    /// On launch and whenever the app comes back to the foreground: /config,
    /// then /me if signed in. A failure to connect keeps what's on screen.
    func refresh() async {
        guard !refreshing else { return }
        refreshing = true
        defer { refreshing = false }

        do {
            config = try await api.config()
        } catch {
            if !handle(error), phase == .launching || phase == .unreachable { phase = .unreachable }
            return
        }
        if let policy = config?.client, policy.status == .updateRequired {
            phase = .updateRequired(UpdateInfo(current: client.version, minimum: policy.minSupported, storeURL: policy.storeUrl))
            return
        }
        if case .updateRequired = phase { phase = .launching }

        guard tokens.read() != nil else {
            phase = .signedOut
            return
        }
        do {
            phase = .signedIn(try await api.me())
        } catch {
            if !handle(error), phase == .launching || phase == .unreachable { phase = .unreachable }
            return
        }
        await refreshPush()
    }

    /// The failures that change what the app shows, wherever they come from.
    /// Returns true when it handled one.
    @discardableResult
    func handle(_ failure: APIFailure) -> Bool {
        guard case .server(let error) = failure else { return false }
        switch error.code {
        case .unauthorized:
            forgetToken()
            phase = .signedOut
            return true
        case .upgradeRequired:
            phase = .updateRequired(UpdateInfo(
                current: client.version,
                minimum: config?.client.minSupported,
                storeURL: error.storeURL ?? config?.client.storeUrl
            ))
            return true
        default:
            return false
        }
    }

    // MARK: Sign in and out

    func signIn(email: String, password: String) async throws(APIFailure) {
        await finishSignIn(try await call { () async throws(APIFailure) in try await api.signIn(email: email, password: password) })
    }

    func sendEmailCode(to email: String) async throws(APIFailure) -> EmailCodeSent {
        try await call { () async throws(APIFailure) in try await api.sendEmailCode(to: email) }
    }

    /// A sign-in link from the email, tapped in Mail (auth.email-link).
    func signIn(linkToken: String) async throws(APIFailure) {
        await finishSignIn(try await call { () async throws(APIFailure) in try await api.signIn(linkToken: linkToken) })
    }

    func verifyEmailCode(email: String, code: String) async throws(APIFailure) {
        await finishSignIn(try await call { () async throws(APIFailure) in try await api.verifyEmailCode(email: email, code: code) })
    }

    private func finishSignIn(_ token: AuthToken) async {
        tokens.save(token.token)
        tokenExpires = token.expiresAt
        defaults.set(token.expiresAt, forKey: Keys.tokenExpires)
        defaults.set(token.user.email, forKey: Keys.lastEmail)
        // Signed in from here on, even if /me doesn't answer: the code is spent,
        // so show the retry screen (which loads /me) rather than the form.
        do {
            phase = .signedIn(try await api.me())
        } catch {
            if !handle(error) { phase = .unreachable }
            return
        }
        await refreshPush()
    }

    /// Revokes this device's token on the server, then forgets it here whatever
    /// the server said: signing out must work offline too.
    func signOut() async {
        try? await api.signOut()
        forgetToken()
        phase = .signedOut
    }

    /// After Delete account: the server has signed every device out, this one
    /// included, so forget the token here and say what happened.
    func accountDeleted() {
        forgetToken()
        defaults.removeObject(forKey: Keys.lastEmail)
        notice = "Your account is deleted. Thanks for using BenchTalk."
        phase = .signedOut
    }

    /// A one-time message shown over whatever comes next (after Delete account).
    var notice: String?

    /// Reloads /me in place, after a change it shows (a new name).
    func reloadMe() async {
        guard case .signedIn = phase else { return }
        if let me = try? await call({ () async throws(APIFailure) in try await api.me() }) { phase = .signedIn(me) }
    }

    private func forgetToken() {
        push.forget()
        tokens.clear()
        tokenExpires = nil
        defaults.removeObject(forKey: Keys.tokenExpires)
        defaults.removeObject(forKey: Keys.lastPick)
        defaults.removeObject(forKey: Keys.lastSide)
        lastSide = nil
    }

    /// Runs a call; hands sign-out and update failures to `handle` and passes
    /// every failure on, so the screen can show its message too. Screens make
    /// every API call through this.
    func call<T>(_ work: () async throws(APIFailure) -> T) async throws(APIFailure) -> T {
        do {
            return try await work()
        } catch {
            handle(error)
            throw error
        }
    }

    // MARK: Links that open the app (auth.join-invite)

    /// A family's invite link the app was opened with. RootView shows it once
    /// launched, over whatever is on screen, signed in or out.
    var pendingInvite: PendingInvite?

    nonisolated struct PendingInvite: Identifiable, Equatable, Sendable {
        let code: String
        /// The link as tapped, to open on the web if the app's invite screen is off.
        let url: URL
        var id: String { code }
    }

    /// A sign-in link waiting to be used. RootView uses it once launched:
    /// straight away when signed out, after asking when someone is signed in.
    var pendingSignIn: PendingSignIn?

    nonisolated struct PendingSignIn: Equatable, Sendable {
        let token: String
        /// The link as tapped, to open on the web if the feature is off.
        let url: URL
    }

    /// True while a sign-in link is being used, for the "Signing in…" cover.
    private(set) var signingInWithLink = false

    /// A Universal Link (or, in Debug, -openLink). Only the paths the server
    /// claims arrive here; anything else is ignored.
    func open(_ url: URL) {
        guard let link = AppLink(url: url, apiBase: client.apiBase) else { return }
        switch link {
        case .invite(let code): pendingInvite = PendingInvite(code: code, url: url)
        case .signIn(let token): pendingSignIn = PendingSignIn(token: token, url: url)
        }
    }

    /// Signs in with the waiting link. Someone signed in is signed out first
    /// (RootView asks them before calling this). A failure says why.
    func useSignInLink() async {
        guard let link = pendingSignIn, !signingInWithLink else { return }
        signingInWithLink = true
        defer { signingInWithLink = false }
        if case .signedIn = phase { await signOut() }
        pendingSignIn = nil
        do throws(APIFailure) {
            try await signIn(linkToken: link.token)
        } catch {
            notice = error.message
        }
    }

    func invite(_ code: String) async throws(APIFailure) -> FamilyInvite {
        try await call { () async throws(APIFailure) in try await api.invite(code) }.invite
    }

    /// Accepts the invite, then reloads /me so the new kids show.
    func acceptInvite(_ code: String) async throws(APIFailure) -> InviteAccepted {
        let accepted = try await call { () async throws(APIFailure) in try await api.acceptInvite(code) }
        await reloadMe()
        return accepted
    }

    // MARK: Push (account.push)

    /// Whether notifications are allowed; if so iOS hands over the token
    /// again, which goes to the server (it can change between launches).
    func refreshPush() async {
        guard isOn(.accountPush) else { return }
        await push.refresh()
    }

    private func sendPushToken(_ token: String) async {
        guard isOn(.accountPush), tokens.read() != nil else { return }
        try? await call { () async throws(APIFailure) in
            try await api.savePushToken(token, environment: PushCenter.environment)
        }
    }

    /// After someone's first RSVP or message: the app's own ask, once.
    func askForPushIfNew() {
        guard isOn(.accountPush) else { return }
        push.askIfNew(defaults: defaults)
    }

    /// "Send a test notification" in Settings.
    func sendTestPush() async throws(APIFailure) -> PushTestResult {
        try await call { () async throws(APIFailure) in try await api.sendTestPush() }
    }

    // MARK: Blocks

    /// Goes up whenever someone is blocked in a chat or unblocked in Settings,
    /// so lists already loaded (the feed) reload without or with them.
    private(set) var blocksVersion = 0

    func blocksChanged() { blocksVersion += 1 }

    // MARK: Terms (account.terms)

    var me: Me? {
        if case .signedIn(let me) = phase { me } else { nil }
    }

    /// Someone who hasn't agreed to the terms in force is asked before their
    /// first post (docs/api/v1/README.md, POST /terms).
    var needsTerms: Bool {
        guard isOn(.accountTerms), let terms = me?.terms else { return false }
        return !terms.accepted
    }

    /// Agrees to the terms /me named, then reloads /me. A stale version is a
    /// 400: /me is reloaded so the next ask shows the new terms.
    func acceptTerms() async throws(APIFailure) {
        guard let version = me?.terms?.version else { return }
        do {
            try await call { () async throws(APIFailure) in try await api.acceptTerms(version: version) }
        } catch {
            if let fresh = try? await api.me() { phase = .signedIn(fresh) }
            throw error
        }
        if let fresh = try? await api.me() { phase = .signedIn(fresh) }
    }

    // MARK: Remembered between launches

    /// The email last signed in with, to fill in Sign in next time.
    var lastEmail: String { defaults.string(forKey: Keys.lastEmail) ?? "" }

    /// Whether the first-run welcome has been seen.
    var hasSeenWelcome: Bool {
        get { defaults.bool(forKey: Keys.seenWelcome) }
        set { defaults.set(newValue, forKey: Keys.seenWelcome) }
    }

    /// Which side shows for someone who is both staff and family (Decision 3:
    /// the app remembers it). Someone on one side only always gets that side.
    func side(for me: Me) -> Side {
        if me.family.isEmpty { return .staff }
        if me.staff.isEmpty { return .family }
        return canSwitchSides ? lastSide ?? .family : .family
    }

    /// Someone on both sides can switch only while the family side and the switch are both on.
    var canSwitchSides: Bool { isOn(.scheduleFamily) && isOn(.accountSides) }

    /// Switches sides; RootView shows the other one.
    func show(_ side: Side) {
        lastSide = side
        defaults.set(side.rawValue, forKey: Keys.lastSide)
    }

    private var lastSide: Side?

    /// The team the coach side opens on: the one picked last while it's still
    /// in /me's staff list, otherwise the first.
    func staffTeam(for me: Me) -> StaffTeam? {
        if case .staff(let code)? = lastPick, let team = me.staff.first(where: { $0.code == code }) { return team }
        return me.staff.first
    }

    /// The side and team picked last (Decision 3: the app remembers it).
    var lastPick: Pick? {
        get { defaults.string(forKey: Keys.lastPick).flatMap(Pick.init(rawValue:)) }
        set { defaults.set(newValue?.rawValue, forKey: Keys.lastPick) }
    }

    nonisolated enum Keys {
        static let installed = "installed"
        static let tokenExpires = "tokenExpires"
        static let lastEmail = "lastEmail"
        static let seenWelcome = "seenWelcome"
        static let lastPick = "lastPick"
        static let lastSide = "lastSide"
    }
}

nonisolated enum Side: String, Sendable {
    case staff, family
}

/// Coaching a team, or a family's kid on one. The side follows from /me's
/// `staff` and `family` lists, never from a role.
nonisolated enum Pick: Equatable, Hashable {
    case staff(teamCode: String)
    case family(playerId: String, teamCode: String)

    var rawValue: String {
        switch self {
        case .staff(let code): "staff:\(code)"
        case .family(let player, let code): "family:\(player):\(code)"
        }
    }

    init?(rawValue: String) {
        let parts = rawValue.split(separator: ":").map(String.init)
        switch (parts.first, parts.count) {
        case ("staff", 2): self = .staff(teamCode: parts[1])
        case ("family", 3): self = .family(playerId: parts[1], teamCode: parts[2])
        default: return nil
        }
    }
}
