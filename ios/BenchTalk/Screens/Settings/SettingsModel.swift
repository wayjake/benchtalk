import Foundation
import Observation

/// The Settings screen's state: the account as the server last answered, and
/// which switch or form is waiting on it.
@Observable
final class SettingsModel {
    private let app: AppModel
    private(set) var account: Account?
    private(set) var loadError: String?
    /// The kinds (and "email:<kind>") whose switch is waiting on the server
    private(set) var pending: Set<String> = []
    var actionError: String?
    private(set) var savingName = false
    private(set) var resetting = false

    init(app: AppModel) {
        self.app = app
    }

    func load() async {
        do {
            account = try await app.call { () async throws(APIFailure) in try await app.api.account() }
            loadError = nil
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

    func key(_ kind: String, _ channel: NotificationChannel) -> String {
        channel == .email ? "email:\(kind)" : kind
    }

    /// Turns one kind on or off. The switch shows the new state at once and
    /// goes back if the server refuses.
    func set(_ setting: NotificationSetting, _ channel: NotificationChannel, on: Bool) async {
        let key = key(setting.kind, channel)
        guard !pending.contains(key) else { return }
        pending.insert(key)
        defer { pending.remove(key) }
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
