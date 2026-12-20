import SwiftUI

/// A team's Home for staff (schedule.overview), as the web's overview shows
/// it: the next game with its lineup and RSVPs, Needs you, the next two
/// weeks and the roster. Needs you rows open on the web until their screens
/// are in the app.
struct TeamHomeView: View {
    let me: Me
    let team: StaffTeam
    let switchTeam: (() -> Void)?
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var home: TeamHome?
    @State private var loadError: String?
    @State private var loading = false

    var body: some View {
        NavigationStack {
            content
                .background(ScreenGround())
                .toolbar { CoachToolbar(me: me, team: team, switchTeam: switchTeam) }
                .navigationDestination(for: StaffEventRoute.self) { route in
                    StaffEventView(team: team, route: route) { Task { await load() } }
                }
                .navigationDestination(for: LineupRoute.self) { route in
                    LineupView(team: team, route: route) { Task { await load() } }
                }
        }
        .task { await load() }
        .onChange(of: scenePhase) { _, now in
            if now == .active { Task { await load() } }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let home {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if app.updateAvailable { UpdateAvailableCard() }
                    NextGameCard(game: home.nextGame, today: home.today, hasPastGames: home.hasPastGames, eventsOn: app.isOn(.scheduleEvent), lineupOn: app.isOn(.lineupsPlanner), web: web)
                    NeedsYouCard(items: home.needsYou) { item in open(item.webPath) }
                    if !home.comingUp.isEmpty || !home.laterGames.isEmpty {
                        ComingUpCard(events: home.comingUp, later: home.laterGames, today: home.today, eventsOn: app.isOn(.scheduleEvent))
                    }
                    RosterCard(players: home.roster, team: team, native: app.isOn(.rosterPlayers)) { open("/dashboard/team/\(team.code)/roster") }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .refreshable { await load() }
        } else if let loadError {
            CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load \(team.name)", message: loadError) {
                Button {
                    Task { await load() }
                } label: {
                    BusyLabel(title: "Try again", busy: loading)
                }
                .buttonStyle(.btPrimary)
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func web(_ path: String) -> URL {
        app.client.apiBase.appending(path: "dashboard/team/\(team.code)/\(path)")
    }

    private func open(_ path: String) {
        if let url = app.webURL(path) { openURL(url) }
    }

    private func load() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            home = try await app.call { () async throws(APIFailure) in try await app.api.teamHome(team.id) }
            loadError = nil
        } catch {
            if home == nil { loadError = error.message }
            // Taken off the team's staff since: /me no longer lists it, and the coach side moves on
            if error.code == .notFound { await app.refresh() }
        }
    }
}

/// The next game, its lineup quarter by quarter, and who's coming.
private struct NextGameCard: View {
    let game: TeamHome.Game?
    let today: String
    let hasPastGames: Bool
    /// The event page is in the app (schedule.event)
    let eventsOn: Bool
    /// The lineup planner is in the app (lineups.planner)
    let lineupOn: Bool
    let web: (String) -> URL

    var body: some View {
        Card {
            if let game {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 6) {
                        Text("Next game").font(.btLabel).foregroundStyle(Palette.primary)
                        if let relative = ScheduleFormat.relative(game.date, today: today) {
                            Text("· \(relative)").font(.btLabel).foregroundStyle(Palette.ink)
                        }
                    }
                    HStack(alignment: .top, spacing: 14) {
                        DateTile(iso: game.date, kind: .game)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Text(game.title).font(.btTitle).foregroundStyle(Palette.ink)
                                if let side = game.homeAway, side != .unknown {
                                    Chip(text: side == .home ? "Home" : "Away", tone: side == .home ? .primary : .neutral)
                                }
                            }
                            Text([ScheduleFormat.longDate(game.date), ScheduleFormat.time(game.time)].compactMap { $0 }.joined(separator: " · "))
                                .font(.btSmall).foregroundStyle(Palette.muted)
                            if let arrive = ScheduleFormat.time(game.arriveBy) {
                                Label("Arrive \(arrive)", systemImage: "timer").font(.btSmall).foregroundStyle(Palette.ink)
                                    .accessibilityIdentifier("nextGameArrive")
                            }
                            if let field = game.field {
                                Label(field, systemImage: "mappin.and.ellipse").font(.btSmall).foregroundStyle(Palette.muted)
                            }
                        }
                    }
                    LineupProgress(planned: Set(game.plannedQuarters ?? []), label: game.lineup ?? "Not started")
                    if let rsvps = game.rsvps {
                        Label(rsvps.summary, systemImage: "person.2").font(.btSmall).foregroundStyle(Palette.ink)
                            .accessibilityIdentifier("nextGameRsvps")
                    }
                    if eventsOn {
                        NavigationLink(value: StaffEventRoute(type: .game, id: game.id, title: game.title)) {
                            Label("Who's coming and jobs", systemImage: "person.2.badge.gearshape")
                        }
                        .buttonStyle(.btRaised)
                        .accessibilityIdentifier("nextGameEvent")
                    }
                    if lineupOn {
                        NavigationLink(value: LineupRoute(gameId: game.id, title: game.title)) {
                            Label("Plan the lineup", systemImage: "sportscourt")
                        }
                        .buttonStyle(.btRaised)
                        .accessibilityIdentifier("nextGameLineup")
                    } else {
                        Link(destination: web("games/\(game.id)/lineup")) {
                            Label("Plan the lineup", systemImage: "safari")
                        }
                        .buttonStyle(.btRaised)
                    }
                }
                .padding(20)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text("No games coming up").font(.btTitle).foregroundStyle(Palette.ink)
                    Text(hasPastGames ? "Every scheduled game is in the past." : "Schedule a game to start planning lineups.")
                        .font(.btBody).foregroundStyle(Palette.muted)
                    Link(destination: web("games/new")) {
                        Label("Add a game", systemImage: "safari")
                    }
                    .buttonStyle(.btRaised)
                }
                .padding(20)
            }
        }
    }
}

/// One segment per quarter, green once it has players on the field.
private struct LineupProgress: View {
    let planned: Set<Int>
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Lineup").font(.btSmall.weight(.semibold)).foregroundStyle(Palette.ink)
                Spacer()
                Text(label).font(.btSmall).foregroundStyle(Palette.muted)
            }
            HStack(spacing: 6) {
                ForEach(1...4, id: \.self) { quarter in
                    VStack(alignment: .leading, spacing: 3) {
                        Capsule()
                            .fill(planned.contains(quarter) ? Palette.success : Palette.surface2)
                            .overlay(Capsule().strokeBorder(planned.contains(quarter) ? .clear : Palette.line))
                            .frame(height: 6)
                        Text("Q\(quarter)").font(.btCaption)
                            .foregroundStyle(planned.contains(quarter) ? Palette.success : Palette.subtle)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Lineup: \(label)")
    }
}

/// What's waiting on this staff member; each opens on the web for now.
private struct NeedsYouCard: View {
    let items: [TeamHome.NeedsYou]
    let open: (TeamHome.NeedsYou) -> Void

    var body: some View {
        Card {
            HStack {
                Text("Needs you").font(.btLabel).foregroundStyle(Palette.muted).accessibilityAddTraits(.isHeader)
                if !items.isEmpty { Chip(text: "\(items.count)", tone: .primary) }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 4)
            if items.isEmpty {
                Label("You're all caught up.", systemImage: "checkmark.circle.fill")
                    .font(.btBody)
                    .foregroundStyle(Palette.muted)
                    .symbolRenderingMode(.multicolor)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
            } else {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { Divider().overlay(Palette.line).padding(.leading, 56) }
                    Button { open(item) } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: item.systemImage)
                                .foregroundStyle(item.kind == .unmatched ? Palette.warning : Palette.primary)
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title).font(.btBodyStrong).foregroundStyle(Palette.ink).lineLimit(2)
                                if let detail = item.detail {
                                    Text(detail).font(.btSmall).foregroundStyle(Palette.muted).lineLimit(2)
                                }
                            }
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Palette.subtle)
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityHint("Opens on the web")
                    .accessibilityIdentifier("needsYou")
                }
                Spacer(minLength: 6)
            }
        }
    }
}

/// The next two weeks of games and practices, with who's answered.
private struct ComingUpCard: View {
    let events: [TeamHome.Event]
    let later: [TeamHome.Game]
    let today: String
    let eventsOn: Bool

    var body: some View {
        Card {
            Text("Coming up").font(.btLabel).foregroundStyle(Palette.muted)
                .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 4)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                if index > 0 { Divider().overlay(Palette.line).padding(.leading, 86) }
                if eventsOn, let route = row.route {
                    NavigationLink(value: route) { line(row, chevron: true) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("comingUp")
                } else {
                    line(row, chevron: false)
                }
            }
            Spacer(minLength: 6)
        }
    }

    private func line(_ row: Row, chevron: Bool) -> some View {
        HStack(alignment: .top, spacing: 14) {
            DateTile(iso: row.date, kind: row.kind)
            VStack(alignment: .leading, spacing: 3) {
                Text(row.title).font(.btBodyStrong).foregroundStyle(Palette.ink)
                Text(row.when).font(.btSmall).foregroundStyle(Palette.muted)
                if let place = row.place { Text(place).font(.btSmall).foregroundStyle(Palette.muted).lineLimit(1) }
                if let rsvps = row.rsvps { Text(rsvps.summary).font(.btCaption).foregroundStyle(Palette.subtle) }
            }
            Spacer(minLength: 0)
            if chevron { Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Palette.subtle).padding(.top, 4) }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private struct Row: Identifiable {
        let id: String
        let date: String
        let kind: DateTile.Kind
        let title: String
        let when: String
        let place: String?
        let rsvps: TeamHome.Counts?
        let route: StaffEventRoute?
    }

    /// The next two weeks, then later games not already in them
    private var rows: [Row] {
        let listed = Set(events.filter { $0.type == .game }.map(\.id))
        let near = events.map { event in
            Row(id: event.key, date: event.date, kind: event.type == .practice ? .practice : .game, title: event.title,
                when: [ScheduleFormat.shortDate(event.date), ScheduleFormat.timeRange(event.time, event.endTime), ScheduleFormat.time(event.arriveBy).map { "Arrive \($0)" }].compactMap { $0 }.joined(separator: " · "),
                place: event.location, rsvps: event.rsvps,
                route: event.type == .unknown ? nil : StaffEventRoute(type: event.type, id: event.id, title: event.title))
        }
        let far = later.filter { !listed.contains($0.id) }.map { game in
            Row(id: "later-\(game.id)", date: game.date, kind: .game, title: game.title,
                when: [ScheduleFormat.shortDate(game.date), ScheduleFormat.time(game.time)].compactMap { $0 }.joined(separator: " · "),
                place: game.field, rsvps: nil, route: StaffEventRoute(type: .game, id: game.id, title: game.title))
        }
        return near + far
    }
}

/// How many players, and their names.
private struct RosterCard: View {
    let players: [TeamHome.Player]
    let team: StaffTeam
    /// The Roster is in the app; otherwise the card opens it on the web
    let native: Bool
    let openWeb: () -> Void

    var body: some View {
        Card {
            if native {
                NavigationLink { RosterView(team: team) } label: { summary(chevron: "chevron.right") }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("homeRoster")
            } else {
                Button(action: openWeb) { summary(chevron: "safari") }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens on the web")
            }
        }
    }

    private func summary(chevron: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Roster").font(.btLabel).foregroundStyle(Palette.muted)
                Chip(text: "\(players.count)", tone: .neutral)
                Spacer()
                Image(systemName: chevron).font(.footnote).foregroundStyle(Palette.subtle)
            }
            if players.isEmpty {
                Text(native ? "No players yet. Tap to add them." : "No players yet. Add them on the web.").font(.btBody).foregroundStyle(Palette.muted)
            } else {
                Text(players.map { player in player.jerseyNumber.map { "\(player.name) #\($0)" } ?? player.name }.joined(separator: ", "))
                    .font(.btSmall).foregroundStyle(Palette.ink).lineLimit(4)
            }
        }
        .padding(20)
        .contentShape(.rect)
    }
}
