import SwiftUI

/// Delete account, which App Store guideline 5.1.1(v) and Google Play require
/// inside the app. Says what goes and what stays, names who takes over each
/// team they own, and asks once. What the server does:
/// app/utils/account-delete.server.ts.
struct DeleteAccountView: View {
    @Environment(AppModel.self) private var app
    @State private var plan: AccountDeletePlan?
    @State private var loadError: String?
    @State private var confirming = false
    @State private var deleting = false
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Card {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Deleting your account").font(.btBodyStrong).foregroundStyle(Palette.ink)
                        bullet("Removes your sign-in, your links to teams and kids, and what you posted, commented and liked in team feeds.")
                        bullet("Messages you sent stay in their conversations, from \u{201C}Deleted account\u{201D}. Payments and records your team keeps stay too.")
                        bullet("Signs you out everywhere. It happens at once and can't be undone.")
                    }
                    .padding(16)
                }
                teamsCard
                if let error { ErrorBanner(message: error) }
                Button(role: .destructive) {
                    confirming = true
                } label: {
                    BusyLabel(title: "Delete my account", busy: deleting)
                }
                .buttonStyle(.btDanger)
                .disabled(deleting || (plan == nil && loadError == nil))
                .accessibilityIdentifier("deleteMyAccount")
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .background(ScreenGround())
        .navigationTitle("Delete account")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .confirmationDialog("Delete your account?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Delete my account", role: .destructive) { Task { await delete() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This can't be undone.")
        }
    }

    @ViewBuilder
    private var teamsCard: some View {
        if let teams = plan?.teams, !teams.isEmpty {
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    Text(teams.count == 1 ? "The team you own" : "Teams you own").font(.btBodyStrong).foregroundStyle(Palette.ink)
                    ForEach(teams, id: \.name) { team in
                        if let next = team.nextOwner {
                            bullet("\(team.name) passes to \(next).")
                        } else {
                            bullet("\(team.name) is archived, since nobody else is on its staff.")
                        }
                    }
                }
                .padding(16)
            }
        } else if let loadError {
            ErrorBanner(message: "Can't check your teams: \(loadError)")
        }
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("•").foregroundStyle(Palette.muted)
            Text(text).font(.btSmall).foregroundStyle(Palette.ink).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func load() async {
        do {
            plan = try await app.call { () async throws(APIFailure) in try await app.api.deletePlan() }
            loadError = nil
        } catch {
            loadError = error.message
        }
    }

    private func delete() async {
        deleting = true
        defer { deleting = false }
        do {
            try await app.call { () async throws(APIFailure) in try await app.api.deleteAccount() }
            app.accountDeleted()
        } catch {
            self.error = error.message
        }
    }
}
