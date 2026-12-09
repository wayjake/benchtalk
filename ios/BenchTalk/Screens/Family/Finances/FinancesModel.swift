import Foundation
import Observation

/// The family Finances tab.
@Observable
final class FinancesModel {
    private(set) var finances: FamilyFinances?
    private(set) var loadError: String?
    private(set) var loading = false
    /// The last Cancel that didn't work, shown until dismissed.
    var actionError: String?
    /// Claims being cancelled.
    private(set) var cancelling: Set<String> = []

    private let app: AppModel

    init(app: AppModel) { self.app = app }

    /// On first show, pull to refresh, and coming back to the app (from Venmo
    /// or the bank's app, say). A failure keeps what's on screen.
    func load() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            finances = try await app.call { () async throws(APIFailure) in try await app.api.familyFinances() }
            loadError = nil
        } catch {
            if finances == nil { loadError = error.message }
        }
    }

    /// "I sent a payment". Returns the error to show in the form, or nil once sent.
    func sendClaim(_ body: ClaimBody) async -> String? {
        do {
            finances = try await app.call { () async throws(APIFailure) in try await app.api.sendClaim(body) }
            return nil
        } catch {
            return error.message
        }
    }

    func cancel(_ claim: PendingClaim) async {
        guard !cancelling.contains(claim.id) else { return }
        cancelling.insert(claim.id)
        defer { cancelling.remove(claim.id) }
        do {
            finances = try await app.call { () async throws(APIFailure) in try await app.api.cancelClaim(claim.id) }
        } catch {
            actionError = error.message
        }
    }
}
