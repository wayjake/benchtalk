import SwiftUI

/// The coach side (Decision 5, decided 2026-12-15): Home · Schedule ·
/// Messages · Finances · Team, with the team's name at the top opening the
/// team switcher. A tab that isn't in the app yet says so and opens the same
/// page on the web.
struct CoachHome: View {
    let me: Me
    @Environment(AppModel.self) private var app
    @State private var tab: CoachTab = .home
    @State private var teamCode: String
    @State private var switching = false

    init(me: Me, team: StaffTeam) {
        self.me = me
        _teamCode = State(initialValue: team.code)
    }

    /// The team picked, or the first one if it's gone (archived, or they left its staff)
    private var team: StaffTeam { me.staff.first { $0.code == teamCode } ?? me.staff[0] }

    var body: some View {
        TabView(selection: $tab) {
            Tab("Home", systemImage: "house", value: CoachTab.home) {
                TeamHomeView(me: me, team: team, switchTeam: switchTeam)
                    .id(team.id)
            }
            Tab("Schedule", systemImage: "calendar", value: CoachTab.schedule) {
                if app.isOn(.scheduleEvent) {
                    CoachScheduleView(me: me, team: team, switchTeam: switchTeam)
                        .id(team.id)
                } else {
                    CoachWebTab(me: me, team: team, switchTeam: switchTeam, title: "Schedule", systemImage: "calendar", path: "games",
                                message: "Who's coming, the jobs on each event, and adding and editing games and practices are coming to the app. Until then, they're on the web.")
                }
            }
            Tab("Messages", systemImage: "bubble.left", value: CoachTab.messages) {
                if app.isOn(.messagesStaff) {
                    CoachMessagesView(me: me, team: team, switchTeam: switchTeam)
                        .id(team.id)
                } else {
                    CoachWebTab(me: me, team: team, switchTeam: switchTeam, title: "Messages", systemImage: "bubble.left", path: "messages",
                                message: "The team chat, your threads with families and announcements are coming to the app soon. Until then, they're on the web.")
                }
            }
            Tab("Finances", systemImage: "creditcard", value: CoachTab.finances) {
                if app.isOn(.financesOverview) {
                    CoachFinancesView(me: me, team: team, switchTeam: switchTeam)
                        .id(team.id)
                } else {
                    CoachWebTab(me: me, team: team, switchTeam: switchTeam, title: "Finances", systemImage: "creditcard", path: "finances",
                                message: "Payments to confirm, expenses and invoices are coming to the app soon. Until then, they're on the web.")
                }
            }
            Tab("Team", systemImage: "person.3", value: CoachTab.team) {
                TeamTabView(me: me, team: team, switchTeam: switchTeam)
            }
        }
        .sheet(isPresented: $switching) {
            TeamSwitcher(teams: me.staff, current: team.code) { picked in
                teamCode = picked.code
                app.lastPick = .staff(teamCode: picked.code)
            }
        }
        .onAppear { app.lastPick = .staff(teamCode: team.code) }
        .onChange(of: app.coachThreadToOpen) { _, id in
            if id != nil, app.isOn(.messagesStaff) { tab = .messages }
        }
    }

    /// Nil with one team: nothing to switch to
    private var switchTeam: (() -> Void)? {
        me.staff.count > 1 && app.isOn(.accountTeams) ? { switching = true } : nil
    }
}

extension AppModel {
    /// A same-site path from the API ("/dashboard/team/…?filter=unread") on the web.
    func webURL(_ path: String) -> URL? {
        guard var parts = URLComponents(url: client.apiBase, resolvingAgainstBaseURL: false),
              let target = URLComponents(string: path) else { return nil }
        parts.path = target.path
        parts.query = target.query
        return parts.url
    }
}

nonisolated enum CoachTab: Hashable {
    case home, schedule, messages, finances, team
}

/// The team's name at the top left. With more than one team it opens the switcher.
struct TeamTitle: View {
    let team: StaffTeam
    let switchTeam: (() -> Void)?

    var body: some View {
        if let switchTeam {
            Button(action: switchTeam) {
                HStack(spacing: 6) {
                    InitialsTile(name: team.name, size: 28)
                    Text(team.name).font(.btBodyStrong).foregroundStyle(Palette.ink).lineLimit(1).truncationMode(.tail)
                    Image(systemName: "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(Palette.muted)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(team.name), switch team")
            .accessibilityIdentifier("teamSwitcher")
        } else {
            HStack(spacing: 6) {
                InitialsTile(name: team.name, size: 28)
                Text(team.name).font(.btBodyStrong).foregroundStyle(Palette.ink).lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("teamName")
        }
    }
}

/// The toolbar every coach tab shares: the team at the left, the menu at the right.
struct CoachToolbar: ToolbarContent {
    let me: Me
    let team: StaffTeam
    let switchTeam: (() -> Void)?

    var body: some ToolbarContent {
        // A set width, not fixedSize: a long name would push the bar into iOS's overflow menu, and the bar gives a flexible one no room
        ToolbarItem(placement: .topBarLeading) { TeamTitle(team: team, switchTeam: switchTeam).frame(width: 220, alignment: .leading) }
            .sharedBackgroundVisibility(.hidden)
        ToolbarItem(placement: .topBarTrailing) { AccountMenu(me: me) }
    }
}

/// Every team they coach (archived ones aren't listed: /me leaves them out).
struct TeamSwitcher: View {
    let teams: [StaffTeam]
    let current: String
    let pick: (StaffTeam) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(teams) { team in
                Button {
                    pick(team)
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        InitialsTile(name: team.name)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(team.name).font(.btBodyStrong).foregroundStyle(Palette.ink)
                            if !team.detail.isEmpty { Text(team.detail).font(.btSmall).foregroundStyle(Palette.muted) }
                        }
                        Spacer()
                        if team.code == current {
                            Image(systemName: "checkmark").foregroundStyle(Palette.primary).accessibilityLabel("Current team")
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .listRowBackground(Palette.surface)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(team.code == current ? [.isButton, .isSelected] : .isButton)
            }
            .scrollContentBackground(.hidden)
            .background(ScreenGround())
            .navigationTitle("Your teams")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// A coach tab that isn't in the app yet: what's coming, and the page on the web.
struct CoachWebTab: View {
    let me: Me
    let team: StaffTeam
    let switchTeam: (() -> Void)?
    let title: String
    let systemImage: String
    let path: String
    let message: String
    @Environment(AppModel.self) private var app

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(title)
                        .font(.btDisplay)
                        .foregroundStyle(Palette.ink)
                        .padding(.horizontal, 4)
                        .padding(.top, 8)
                        .accessibilityAddTraits(.isHeader)
                    Card {
                        VStack(alignment: .leading, spacing: 16) {
                            Chip(text: "On its way", tone: .primary, systemImage: systemImage)
                            Text(message).font(.btBody).foregroundStyle(Palette.ink)
                            Link(destination: app.client.apiBase.appending(path: "dashboard/team/\(team.code)/\(path)")) {
                                Label("Open on the web", systemImage: "safari")
                            }
                            .buttonStyle(.btPrimary)
                        }
                        .padding(20)
                    }
                }
                .padding(.horizontal, 16)
            }
            .background(ScreenGround())
            .toolbar { CoachToolbar(me: me, team: team, switchTeam: switchTeam) }
        }
    }
}

/// The Team tab: the Roster, then the rest of the team's pages, each on the web until it's in the app.
struct TeamTabView: View {
    let me: Me
    let team: StaffTeam
    let switchTeam: (() -> Void)?
    @Environment(AppModel.self) private var app

    private struct Row: Identifiable {
        let title: String
        let detail: String
        let systemImage: String
        let path: String
        var id: String { path }
    }

    private var rows: [Row] {
        let adult = team.kind == .adult
        // The Roster is in the app unless /config turns it off
        let roster = app.isOn(.rosterPlayers) ? [] : [
            Row(title: "Roster", detail: "Players, photos and positions", systemImage: "person.crop.rectangle.stack", path: "roster"),
        ]
        let families = app.isOn(.rosterFamilies) ? [] : [
            Row(title: familiesTitle, detail: familiesDetail, systemImage: "figure.2.and.child.holdinghands", path: "families"),
        ]
        let tasks = app.isOn(.tasksStaff) ? [] : [
            Row(title: "Tasks", detail: "Forms, fees and sign-ups", systemImage: "checklist", path: "tasks"),
        ]
        let settings = app.isOn(.settingsTeam) ? [] : [
            Row(title: "Team settings", detail: "Details, arrival times and staff", systemImage: "gearshape", path: "settings"),
        ]
        return roster + families + tasks + [
            Row(title: adult ? "Jobs by player" : "Jobs by family", detail: "Who's done what, and who's signed up", systemImage: "hands.and.sparkles", path: "jobs"),
            Row(title: "Feed", detail: "The team's photos and videos", systemImage: "photo.on.rectangle", path: "feed"),
        ] + settings
    }

    /// The team's pages that are in the app, in the order they're listed
    private enum Native: String, Identifiable {
        case roster, families, tasks, settings
        var id: String { rawValue }
    }

    private var native: [Native] {
        [
            app.isOn(.rosterPlayers) ? .roster : nil,
            app.isOn(.rosterFamilies) ? .families : nil,
            app.isOn(.tasksStaff) ? .tasks : nil,
            app.isOn(.settingsTeam) ? .settings : nil,
        ].compactMap(\.self)
    }

    @ViewBuilder private func nativeRow(_ page: Native) -> some View {
        switch page {
        case .roster:
            nativeRow("Roster", "Players, photos and positions", systemImage: "person.crop.rectangle.stack", id: "teamRoster") { RosterView(team: team) }
        case .families:
            nativeRow(familiesTitle, familiesDetail, systemImage: "figure.2.and.child.holdinghands", id: "teamFamilies") { FamiliesView(team: team) }
        case .tasks:
            nativeRow("Tasks", "Forms, fees and sign-ups", systemImage: "checklist", id: "teamTasks") { TasksView(team: team) }
        case .settings:
            nativeRow("Team settings", "Details, arrival times and staff", systemImage: "gearshape", id: "teamSettings") { TeamSettingsView(team: team) }
        }
    }

    private var familiesTitle: String { team.kind == .adult ? "Players on the app" : "Families" }
    private var familiesDetail: String { team.kind == .adult ? "Invite players and see who's joined" : "Invite families and see who's joined" }

    /// A page that's in the app: pushes its screen
    private func nativeRow(_ title: String, _ detail: String, systemImage: String, id: String, @ViewBuilder destination: () -> some View) -> some View {
        NavigationLink {
            destination()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.body)
                    .foregroundStyle(Palette.primary)
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.btBodyStrong).foregroundStyle(Palette.ink)
                    Text(detail).font(.btSmall).foregroundStyle(Palette.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Palette.subtle)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Team")
                        .font(.btDisplay)
                        .foregroundStyle(Palette.ink)
                        .padding(.horizontal, 4)
                        .padding(.top, 8)
                        .accessibilityAddTraits(.isHeader)
                    if !native.isEmpty {
                        Card {
                            VStack(spacing: 0) {
                                ForEach(Array(native.enumerated()), id: \.element.id) { index, page in
                                    if index > 0 { Divider().overlay(Palette.line).padding(.leading, 60) }
                                    nativeRow(page)
                                }
                            }
                        }
                    }
                    Card {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                            if index > 0 { Divider().overlay(Palette.line).padding(.leading, 60) }
                            Link(destination: app.client.apiBase.appending(path: "dashboard/team/\(team.code)/\(row.path)")) {
                                HStack(spacing: 14) {
                                    Image(systemName: row.systemImage)
                                        .font(.body)
                                        .foregroundStyle(Palette.primary)
                                        .frame(width: 30)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(row.title).font(.btBodyStrong).foregroundStyle(Palette.ink)
                                        Text(row.detail).font(.btSmall).foregroundStyle(Palette.muted)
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
                        }
                    }
                    Text("These open on the web until they're in the app.")
                        .font(.btCaption)
                        .foregroundStyle(Palette.subtle)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(ScreenGround())
            .toolbar { CoachToolbar(me: me, team: team, switchTeam: switchTeam) }
        }
    }
}
