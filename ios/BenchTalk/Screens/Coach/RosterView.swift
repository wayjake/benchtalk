import SwiftUI

/// The staff Roster, as the web's (roster.players): every player by name with
/// their number, photo, positions and guest time, then past guests folded away.
/// Add player and tapping a player open the same form. Importing a roster from
/// a file stays on the web (decided 2026-12-18), linked at the bottom.
struct RosterView: View {
    let team: StaffTeam
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL
    @State private var roster: TeamRoster?
    @State private var loadError: String?
    @State private var form: PlayerFormTarget?
    @State private var showPastGuests = false
    /// A youth guest just added: offer to add and invite their family
    @State private var invite: (name: String, playerId: String, url: URL?)?
    @State private var addFamily: HouseholdTarget?

    private var adult: Bool { team.kind == .adult }

    var body: some View {
        Group {
            if let roster {
                content(roster)
            } else if let loadError {
                CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load the roster", message: loadError) {
                    Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(ScreenGround())
        .navigationTitle("Roster")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { form = PlayerFormTarget(playerId: nil) } label: {
                    Label("Add player", systemImage: "plus")
                }
                .accessibilityIdentifier("addPlayer")
            }
        }
        .task { await load() }
        .refreshable { await load() }
        .sheet(item: $form) { target in
            PlayerFormSheet(team: team, target: target) { saved in
                Task { await load() }
                if let saved, let path = saved.familyPath {
                    invite = (saved.player.name, saved.player.id, webURL(path))
                }
            }
        }
        .alert(
            "Invite \(invite?.name.split(separator: " ").first.map(String.init) ?? "their")'s family?",
            isPresented: Binding(get: { invite != nil }, set: { if !$0 { invite = nil } })
        ) {
            if app.isOn(.rosterFamilies) {
                Button("Add their family") { if let invite { addFamily = HouseholdTarget(email: nil, playerId: invite.playerId) } }
            } else {
                Button("Invite on the web") { if let url = invite?.url { openURL(url) } }
            }
            Button("Not now", role: .cancel) {}
        } message: {
            Text(app.isOn(.rosterFamilies)
                 ? "A guest's family is usually invited straight away."
                 : "A guest's family is usually invited straight away. Inviting families is on the web for now.")
        }
        .sheet(item: $addFamily) { target in
            HouseholdFormSheet(team: team, target: target) { _ in Task { await load() } }
        }
    }

    private func content(_ roster: TeamRoster) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if roster.players.isEmpty {
                    Card {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("No players yet").font(.btBodyStrong).foregroundStyle(Palette.ink)
                            Text(roster.words.empty).font(.btSmall).foregroundStyle(Palette.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityElement(children: .combine)
                } else {
                    Text("\(roster.players.count) \(roster.players.count == 1 ? "player" : "players")")
                        .font(.btLabel)
                        .foregroundStyle(Palette.muted)
                        .padding(.horizontal, 4)
                    rows(roster.players)
                }

                if !roster.pastGuests.isEmpty {
                    Card {
                        VStack(alignment: .leading, spacing: 0) {
                            Button {
                                withAnimation(.snappy) { showPastGuests.toggle() }
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "chevron.right")
                                        .font(.footnote.weight(.semibold))
                                        .rotationEffect(.degrees(showPastGuests ? 90 : 0))
                                        .foregroundStyle(Palette.subtle)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Past guests · \(roster.pastGuests.count)").font(.btBodyStrong).foregroundStyle(Palette.ink)
                                        Text(roster.words.pastGuests).font(.btSmall).foregroundStyle(Palette.muted)
                                            .multilineTextAlignment(.leading)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(16)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("pastGuests")
                            .accessibilityValue(showPastGuests ? "Shown" : "Hidden")
                            if showPastGuests {
                                Divider().overlay(Palette.line)
                                rowList(roster.pastGuests)
                            }
                        }
                    }
                }

                if let url = webURL(roster.importPath) {
                    Card {
                        Link(destination: url) {
                            HStack(spacing: 14) {
                                Image(systemName: "square.and.arrow.down")
                                    .font(.body)
                                    .foregroundStyle(Palette.primary)
                                    .frame(width: 30)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Import a roster").font(.btBodyStrong).foregroundStyle(Palette.ink)
                                    Text("From a photo, PDF or CSV file, on the web").font(.btSmall).foregroundStyle(Palette.muted)
                                }
                                .multilineTextAlignment(.leading)
                                Spacer(minLength: 8)
                                Image(systemName: "safari").font(.footnote).foregroundStyle(Palette.subtle)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .contentShape(.rect)
                        }
                        .accessibilityHint("Opens on the web")
                        .accessibilityIdentifier("importRoster")
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }

    private func rows(_ players: [RosterPlayer]) -> some View {
        Card { rowList(players) }
    }

    private func rowList(_ players: [RosterPlayer]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(players.enumerated()), id: \.element.id) { index, player in
                if index > 0 { Divider().overlay(Palette.line).padding(.leading, 72) }
                Button { form = PlayerFormTarget(playerId: player.id) } label: {
                    PlayerRow(player: player)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("player-\(player.name)")
            }
        }
    }

    private func webURL(_ path: String) -> URL? {
        URL(string: path, relativeTo: app.client.apiBase)?.absoluteURL
    }

    private func load() async {
        do {
            roster = try await app.call { () async throws(APIFailure) in try await app.api.roster(team.id) }
            loadError = nil
        } catch {
            if roster == nil { loadError = error.message }
        }
    }
}

/// One player on the roster: photo, number, name, guest time, positions and the coach's note.
struct PlayerRow: View {
    let player: RosterPlayer

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            PlayerAvatar(name: player.name, photo: player.photoUrl, size: 44)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if let number = player.jerseyNumber {
                        Text("\(number)")
                            .font(.btTitle)
                            .monospacedDigit()
                            .foregroundStyle(Palette.primary)
                            .accessibilityLabel("Number \(number)")
                    }
                    Text(player.name).font(.btBodyStrong).foregroundStyle(Palette.ink)
                }
                if let guest = player.guestLabel {
                    Chip(text: guest)
                }
                if let note = player.description {
                    Text(note).font(.btSmall).foregroundStyle(Palette.muted).lineLimit(2)
                }
                if !player.positions.isEmpty {
                    Text(player.positions.joined(separator: " · "))
                        .font(.btCaption)
                        .foregroundStyle(Palette.muted)
                        .accessibilityLabel("Positions: \(player.positions.joined(separator: ", "))")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Palette.subtle).padding(.top, 4)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// A player's photo in a circle, or their initials when there's none (or it won't load).
struct PlayerAvatar: View {
    let name: String
    let photo: URL?
    var size: CGFloat = 44

    var body: some View {
        if let photo {
            AsyncImage(url: photo) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
                    InitialsTile(name: name, round: true, size: size)
                }
            }
            .frame(width: size, height: size)
            .clipShape(.circle)
            .accessibilityHidden(true)
        } else if name.contains(where: \.isLetter) {
            InitialsTile(name: name, round: true, size: size)
        } else {
            // No name yet (Add player): a person, not an empty circle
            Image(systemName: "person.fill")
                .font(.system(size: size * 0.42))
                .foregroundStyle(Palette.onPrimary)
                .frame(width: size, height: size)
                .background(Circle().fill(LinearGradient(colors: [Palette.pitch, Palette.pitchDark], startPoint: .topLeading, endPoint: .bottomTrailing)))
                .accessibilityHidden(true)
        }
    }
}
