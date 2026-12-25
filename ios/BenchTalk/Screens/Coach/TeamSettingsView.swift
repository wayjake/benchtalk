import SwiftUI

/// A team's Settings, as the web's page (settings.team, settings.staff): the
/// team's details, arrival times and kind, then the staff (TeamStaffSection),
/// then Archive. Anyone on the staff edits the details and arrival times; the
/// server says what only the owner can do. Each card shows what its own Save
/// did, so a message is never off screen.
struct TeamSettingsView: View {
    let team: StaffTeam
    @Environment(AppModel.self) private var app
    @State private var page: TeamSettings?
    @State private var loadError: String?
    /// Which card's action is running ("details", "arrival", "kind", "staff", "archive")
    @State private var working: String?
    /// What the last action said, in the card it came from
    @State private var said: Said?
    @State private var name = ""
    @State private var ageGroup = ""
    @State private var season = ""
    @State private var region = ""
    @State private var teamNumber = ""
    @State private var game: Int?
    @State private var practice: Int?
    @State private var kind: TeamKind = .youth
    @State private var archiving = false

    struct Said: Equatable {
        let card: String
        let text: String
        let error: Bool
        /// Done, but something needs doing (an invite that wasn't emailed)
        var warn = false
    }

    var body: some View {
        Group {
            if let page {
                content(page)
            } else if let loadError {
                CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load the settings", message: loadError) {
                    Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(ScreenGround())
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { KeyboardDone() }
        .task { await load() }
        .confirmationDialog("Hide it from everyone's team list?", isPresented: $archiving, titleVisibility: .visible) {
            Button("Archive team", role: .destructive) { Task { await act(.archive(true), card: "archive") } }
                .accessibilityIdentifier("confirmArchive")
            Button("Keep it", role: .cancel) {}
        } message: {
            Text("Nothing is deleted. You can bring it back from All teams on the web.")
        }
    }

    private func content(_ page: TeamSettings) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                detailsCard(page.details)
                arrivalCard(page.arrival)
                kindCard(page.kind)
                TeamStaffSection(page: page, working: $working, said: $said) { await act($0, card: $1) }
                archiveCard(page.archive)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await load() }
    }

    // MARK: Details

    private func detailsChanged(_ saved: TeamSettings.Details) -> Bool {
        name != saved.name || ageGroup != (saved.ageGroup ?? "") || season != (saved.season ?? "")
            || (saved.league && (region != (saved.region ?? "") || teamNumber != (saved.teamNumber ?? "")))
    }

    private func detailsCard(_ details: TeamSettings.Details) -> some View {
        SettingsCard(title: "Team details", hint: details.hint) {
            field("Team name", text: $name, placeholder: "", id: "teamName")
            if details.league {
                HStack(alignment: .top, spacing: 12) {
                    field("Region", text: $region, placeholder: details.placeholders.region, id: "teamRegion")
                    field("Team number", text: $teamNumber, placeholder: details.placeholders.teamNumber, id: "teamNumber")
                }
            }
            HStack(alignment: .top, spacing: 12) {
                field(details.ageGroupLabel, text: $ageGroup, placeholder: details.placeholders.ageGroup, id: "teamAgeGroup")
                field("Season", text: $season, placeholder: details.placeholders.season, id: "teamSeason")
            }
            HStack(spacing: 8) {
                Text("Format").font(.btLabel).foregroundStyle(Palette.muted)
                Chip(text: details.format, tone: .primary)
            }
            .accessibilityElement(children: .combine)
            message("details")
            Button {
                Task {
                    await act(.details(name: name, ageGroup: ageGroup, season: season, region: region, teamNumber: teamNumber), card: "details")
                }
            } label: {
                BusyLabel(title: "Save details", busy: working == "details")
            }
            .buttonStyle(.btPrimary)
            .disabled(working != nil || !detailsChanged(details) || name.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityIdentifier("saveDetails")
        }
    }

    private func field(_ label: String, text: Binding<String>, placeholder: String, id: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.btLabel).foregroundStyle(Palette.muted)
            TextField(placeholder, text: text)
                .textInputAutocapitalization(.words)
                .fieldFrame()
                .accessibilityLabel(label)
                .accessibilityIdentifier(id)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Arrival times

    private func arrivalCard(_ arrival: TeamSettings.Arrival) -> some View {
        SettingsCard(title: "Arrival times", hint: arrival.intro) {
            arrivePicker("Games", selection: $game, choices: arrival.choices, id: "arriveGames")
            arrivePicker("Practices", selection: $practice, choices: arrival.choices, id: "arrivePractices")
            Text(arrival.hint).font(.btCaption).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            message("arrival")
            Button {
                Task { await act(.arrival(game: game, practice: practice), card: "arrival") }
            } label: {
                BusyLabel(title: "Save arrival times", busy: working == "arrival")
            }
            .buttonStyle(.btPrimary)
            .disabled(working != nil || (game == arrival.gameMinutes && practice == arrival.practiceMinutes))
            .accessibilityIdentifier("saveArrival")
        }
    }

    private func arrivePicker(_ label: String, selection: Binding<Int?>, choices: [TeamSettings.Choice], id: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.btLabel).foregroundStyle(Palette.muted)
            Menu {
                Picker(label, selection: selection) {
                    ForEach(choices, id: \.self) { Text($0.label).tag($0.minutes) }
                }
            } label: {
                HStack {
                    Text(choices.first { $0.minutes == selection.wrappedValue }?.label ?? "No arrival time").font(.btBody).foregroundStyle(Palette.ink)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(Palette.muted)
                }
                .fieldFrame()
            }
            .accessibilityLabel(label)
            .accessibilityIdentifier(id)
        }
    }

    // MARK: Kind of team

    private func kindCard(_ kinds: TeamSettings.Kind) -> some View {
        let picked = kinds.choices.first { $0.id == (kinds.canChange ? kind : kinds.current) }
        return SettingsCard(title: "Kind of team", hint: nil) {
            if kinds.canChange {
                Picker("Who gets the app?", selection: $kind) {
                    ForEach(kinds.choices) { Text($0.label).tag($0.id) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("teamKind")
            } else if let picked {
                Text(picked.label).font(.btBodyStrong).foregroundStyle(Palette.ink)
            }
            if let picked {
                Text(picked.hint).font(.btSmall).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            }
            Text(kinds.note).font(.btCaption).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            message("kind")
            if kinds.canChange {
                Button {
                    Task { await act(.kind(kind), card: "kind") }
                } label: {
                    BusyLabel(title: "Save", busy: working == "kind")
                }
                .buttonStyle(.btPrimary)
                .disabled(working != nil || kind == kinds.current)
                .accessibilityIdentifier("saveKind")
            }
        }
    }

    // MARK: Archive

    private func archiveCard(_ archive: TeamSettings.Archive) -> some View {
        SettingsCard(title: archive.title, hint: archive.text) {
            if let note = archive.note {
                Text(note).font(.btCaption).foregroundStyle(Palette.muted)
            }
            message("archive")
            if archive.canChange {
                if archive.archived {
                    Button {
                        Task { await act(.archive(false), card: "archive") }
                    } label: {
                        BusyLabel(title: "Unarchive team", busy: working == "archive")
                    }
                    .buttonStyle(.btRaised)
                    .disabled(working != nil)
                    .accessibilityIdentifier("unarchiveTeam")
                } else {
                    Button { archiving = true } label: { BusyLabel(title: "Archive team", busy: working == "archive") }
                        .buttonStyle(.btRaised)
                        .disabled(working != nil)
                        .accessibilityIdentifier("archiveTeam")
                }
            }
        }
    }

    @ViewBuilder private func message(_ card: String) -> some View {
        if let said, said.card == card {
            if said.error { ErrorBanner(message: said.text) } else { BannerText(text: said.text, warn: said.warn) }
        }
    }

    // MARK: Loading and saving

    private func load() async {
        do {
            let now = try await app.call { () async throws(APIFailure) -> TeamSettings in
                try await app.api.teamSettings(team.id)
            }
            fill(now, cards: ["details", "arrival", "kind"])
            page = now
            loadError = nil
        } catch {
            if page == nil { loadError = error.message }
        }
    }

    /// Puts the saved values in a card's fields; other cards keep what's being typed
    private func fill(_ page: TeamSettings, cards: Set<String>) {
        if cards.contains("details") {
            let details = page.details
            name = details.name
            ageGroup = details.ageGroup ?? ""
            season = details.season ?? ""
            region = details.region ?? ""
            teamNumber = details.teamNumber ?? ""
        }
        if cards.contains("arrival") {
            game = page.arrival.gameMinutes
            practice = page.arrival.practiceMinutes
        }
        if cards.contains("kind") { kind = page.kind.current }
    }

    /// Runs one change; what it did, or nil when it was refused. The team's
    /// name and kind show elsewhere in the app, so those reload who's signed in too.
    @discardableResult
    func act(_ action: TeamSettingsAction, card: String) async -> TeamSettingsActed? {
        // A save closes the keyboard, so the card's message and the next card show
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        working = card
        defer { working = nil }
        do {
            let done = try await app.call { () async throws(APIFailure) -> TeamSettingsActed in
                try await app.api.teamSettingsAction(team.id, action)
            }
            fill(done.page, cards: [card])
            withAnimation {
                page = done.page
                said = Said(card: card, text: done.message, error: false)
            }
            if card == "details" || card == "kind" { await app.reloadMe() }
            return done
        } catch {
            withAnimation { said = Said(card: card, text: error.message, error: true) }
            return nil
        }
    }
}

/// A titled card with an optional line under the title
struct SettingsCard<Content: View>: View {
    let title: String
    let hint: String?
    @ViewBuilder let content: Content

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.btTitle).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
                    if let hint {
                        Text(hint).font(.btSmall).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                    }
                }
                content
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
