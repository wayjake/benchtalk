import SwiftUI

/// Which tournament page to open
nonisolated struct TournamentRoute: Hashable, Sendable {
    let id: String
    /// Shown while the page loads
    let name: String
}

/// A tournament's page for staff (screen coach-06-tournament), as the web's:
/// its games (each opens its event page), Add a game, its details to edit, and
/// Delete. Its files are on the web page for now (schedule.tournament-files).
struct TournamentView: View {
    let team: StaffTeam
    let route: TournamentRoute
    /// Something changed: the Schedule behind this reloads
    let changed: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var page: TournamentPage?
    @State private var loadError: String?
    @State private var notice: String?
    @State private var actionError: String?
    @State private var editing = false
    @State private var addingGame = false
    @State private var confirmingDelete = false
    @State private var deleting = false

    var body: some View {
        content
            .background(ScreenGround())
            .navigationTitle(page?.tournament.name ?? route.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if page != nil {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Edit") { editing = true }
                            .accessibilityIdentifier("editTournament")
                    }
                }
            }
            .task { await load() }
            .sheet(isPresented: $editing) {
                TournamentFormSheet(team: team, page: page) { _, updated in
                    if let updated { page = updated }
                    notice = updated?.note.map { "Saved. \($0)" } ?? "Saved."
                    changed()
                }
            }
            .sheet(isPresented: $addingGame) {
                GameFormSheet(team: team, target: GameFormTarget(gameId: nil, tournamentId: route.id)) { _ in
                    changed()
                    Task { await load() }
                }
            }
            .alert("Delete \(page?.tournament.name ?? "this tournament")?", isPresented: $confirmingDelete) {
                Button("Delete", role: .destructive) { Task { await delete() } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Its games stay on the schedule.")
            }
    }

    @ViewBuilder
    private var content: some View {
        if let page {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    summary(page.tournament)
                    if let notice {
                        Label(notice, systemImage: "checkmark.circle.fill")
                            .font(.btLabel)
                            .foregroundStyle(Palette.success)
                            .padding(.horizontal, 14).padding(.vertical, 12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Palette.successSoft, in: .rect(cornerRadius: 12))
                            .accessibilityIdentifier("tournamentNotice")
                    }
                    if let actionError { ErrorBanner(message: actionError) }
                    games(page)
                    files(page)
                    Button(role: .destructive) { confirmingDelete = true } label: {
                        BusyLabel(title: "Delete tournament", busy: deleting).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.btQuiet)
                    .foregroundStyle(Palette.danger)
                    .disabled(deleting)
                    .accessibilityIdentifier("deleteTournament")
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .refreshable { await load() }
        } else if let loadError {
            CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load \(route.name)", message: loadError) {
                Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func summary(_ tournament: TournamentPage.Tournament) -> some View {
        Card {
            HStack(alignment: .top, spacing: 14) {
                DateTile(iso: tournament.startDate, kind: .other)
                VStack(alignment: .leading, spacing: 4) {
                    Label("Tournament", systemImage: "trophy.fill").font(.btCaption).textCase(.uppercase).foregroundStyle(Palette.warning)
                    Text(tournament.name).font(.btTitle).foregroundStyle(Palette.ink)
                    Group {
                        Text(tournament.dates)
                        if let place = tournament.location { Text(place) }
                        if let notes = tournament.notes, !notes.isEmpty { Text(notes) }
                    }
                    .font(.btSmall)
                    .foregroundStyle(Palette.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(20)
            .accessibilityElement(children: .combine)
        }
    }

    private func games(_ page: TournamentPage) -> some View {
        Card {
            HStack {
                Text("Games").font(.btLabel).foregroundStyle(Palette.muted).accessibilityAddTraits(.isHeader)
                Chip(text: "\(page.games.count)")
                Spacer()
                Button { addingGame = true } label: {
                    Label("Add a game", systemImage: "plus").font(.btLabel).frame(minHeight: 44)
                }
                .accessibilityIdentifier("tournamentAddGame")
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            if page.games.isEmpty {
                Text("No games yet. Add each one with its time, or pick this tournament when you edit a game already on the schedule.")
                    .font(.btSmall).foregroundStyle(Palette.muted)
                    .padding(.horizontal, 20).padding(.bottom, 16)
            }
            ForEach(Array(page.games.enumerated()), id: \.element.id) { index, game in
                if index > 0 { Divider().overlay(Palette.line).padding(.leading, 20) }
                NavigationLink(value: StaffEventRoute(type: .game, id: game.id, title: game.title)) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(game.title).font(.btBodyStrong).foregroundStyle(Palette.ink).strikethrough(game.cancelled)
                                if game.cancelled { Chip(text: "Cancelled", tone: .danger) }
                            }
                            Text([ScheduleFormat.shortDate(game.date), ScheduleFormat.time(game.time) ?? "Time TBD", game.location].compactMap(\.self).joined(separator: " · "))
                                .font(.btSmall).foregroundStyle(Palette.muted)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Palette.subtle)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tournamentGame")
            }
        }
    }

    @ViewBuilder
    private func files(_ page: TournamentPage) -> some View {
        if let url = app.webURL(page.webPath) {
            Link(destination: url) {
                HStack {
                    Label(page.files == 0 ? "Files" : page.files == 1 ? "1 file" : "\(page.files) files", systemImage: "paperclip")
                        .font(.btBodyStrong).foregroundStyle(Palette.ink)
                    Spacer()
                    Text("Rules, schedules, maps").font(.btSmall).foregroundStyle(Palette.muted)
                    Image(systemName: "safari").font(.footnote).foregroundStyle(Palette.subtle)
                }
                .padding(.horizontal, 20)
                .frame(minHeight: 56)
                .raised(Palette.surface, in: .rect(cornerRadius: 20))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens its files on the web")
        }
    }

    private func load() async {
        do {
            page = try await app.call { () async throws(APIFailure) in try await app.api.tournament(team.id, route.id) }
            loadError = nil
        } catch {
            if page == nil { loadError = error.message }
        }
    }

    private func delete() async {
        deleting = true
        actionError = nil
        defer { deleting = false }
        do {
            _ = try await app.call { () async throws(APIFailure) in try await app.api.deleteTournament(team.id, route.id) }
            changed()
            dismiss()
        } catch {
            actionError = error.message
        }
    }
}
