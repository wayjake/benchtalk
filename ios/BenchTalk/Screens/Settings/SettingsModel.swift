import Foundation
import Observation

/// The Settings screen's state: the account as the server last answered, and
/// which switch or form is waiting on it.
@Observable
final class SettingsModel {
    private let app: AppModel
    private(set) var account: Account?
    private(set) var loadError: String?
    /// The kinds (and "email:<kind>") whose switch is waiting on the server,
    /// with the value it was switched to, shown until the server answers
    private(set) var pending: [String: Bool] = [:]
    var actionError: String?
    private(set) var savingName = false
    private(set) var resetting = false
    /// Your family, one per youth team; empty for someone with no kids there
    private(set) var households: [Household] = []
    /// The member (team and email) a household change is waiting on, or "add:<team>"
    private(set) var householdBusy: String?
    /// What the last household change said, per team: the server's sentence
    private(set) var householdNote: [String: (text: String, warning: Bool)] = [:]
    private(set) var householdError: [String: String] = [:]

    init(app: AppModel) {
        self.app = app
    }

    func load() async {
        do {
            account = try await app.call { () async throws(APIFailure) in try await app.api.account() }
            loadError = nil
            await loadHouseholds()
        } catch {
            if account == nil { loadError = error.message }
        }
    }

    /// Saves the name; true when saved.
    func saveName(_ name: String) async -> Bool {
        savingName = true
        defer { savingName = false }
        do {
            account = try await app.call { () async throws(APIFailure) in try await app.api.updateName(name) }
            actionError = nil
            await app.reloadMe()
            return true
        } catch {
            actionError = error.message
            return false
        }
    }

    /// Only for someone with a kid on a youth team (adult teams have no parents to add)
    private func loadHouseholds() async {
        guard app.isOn(.rosterHousehold), app.me?.family.contains(where: { $0.teamKind != .adult }) == true else {
            households = []
            return
        }
        if let answer = try? await app.call({ () async throws(APIFailure) in try await app.api.households() }) {
            households = answer.households
        }
    }

    /// Adds, invites or removes someone. Nil when the server took it (its
    /// sentence, "Added Luis and emailed them an invite", shows on the card),
    /// otherwise the refusal to show: on the card, or in the Add sheet for an add.
    @discardableResult
    func changeHousehold(_ body: HouseholdBody) async -> String? {
        householdBusy = body.action == .add ? "add:\(body.teamId)" : "\(body.teamId):\(body.email)"
        defer { householdBusy = nil }
        do {
            let answer = try await app.call { () async throws(APIFailure) in try await app.api.changeHousehold(body) }
            households = answer.households
            householdNote[body.teamId] = (answer.message, answer.warning)
            householdError[body.teamId] = nil
            return nil
        } catch {
            householdNote[body.teamId] = nil
            if body.action != .add { householdError[body.teamId] = error.message }
            return error.message
        }
    }

    func isBusy(_ teamId: String, _ email: String) -> Bool { householdBusy == "\(teamId):\(email)" }

    func key(_ kind: String, _ channel: NotificationChannel) -> String {
        channel == .email ? "email:\(kind)" : kind
    }

    /// What a switch shows: the value it was just switched to while the server
    /// is asked, otherwise the server's.
    func value(_ setting: NotificationSetting, _ channel: NotificationChannel) -> Bool {
        pending[key(setting.kind, channel)] ?? (channel == .email ? setting.email ?? false : setting.push)
    }

    func isPending(_ setting: NotificationSetting, _ channel: NotificationChannel) -> Bool {
        pending[key(setting.kind, channel)] != nil
    }

    /// Turns one kind on or off. The switch shows the new state at once and
    /// goes back if the server refuses.
    func set(_ setting: NotificationSetting, _ channel: NotificationChannel, on: Bool) async {
        let key = key(setting.kind, channel)
        guard pending[key] == nil else { return }
        pending[key] = on
        defer { pending[key] = nil }
        do {
            account = try await app.call { () async throws(APIFailure) in
                try await app.api.setNotification(setting.kind, channel: channel, on: on)
            }
            actionError = nil
        } catch {
            actionError = error.message
        }
    }

    func resetCalendar() async {
        resetting = true
        defer { resetting = false }
        do {
            account = try await app.call { () async throws(APIFailure) in try await app.api.resetCalendar() }
            actionError = nil
        } catch {
            actionError = error.message
        }
    }
}
