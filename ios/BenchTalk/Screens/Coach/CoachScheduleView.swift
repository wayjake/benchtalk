import SwiftUI

/// The coach Schedule (screen coach-02-schedule), as the web's Schedule shows
/// it: games and practices from today on with who's coming, their jobs and
/// expenses, tournaments above their games, and past games. An event opens its
/// page (StaffEventView), a tournament its page (TournamentView), and the Add
/// menu adds games, practices and tournaments (schedule.staff; on the web when
/// that's switched off).
struct CoachScheduleView: View {
    let me: Me
    let team: StaffTeam
    let switchTeam: (() -> Void)?
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @State private var schedule: TeamSchedule?
    @State private var loadError: String?
    @State private var loading = false
    @State private var showPast = false
    @State private var path = NavigationPath()
    @State private var addingGame: GameFormTarget?
    @State private var addingPractice = false
    @State private var addingTournament = false

    private var native: Bool { app.isOn(.scheduleStaff) }

    var body: some View {
        NavigationStack(path: $path) {
            content
                .background(ScreenGround())
                .toolbar { CoachToolbar(me: me, team: team, switchTeam: switchTeam) }
                .navigationDestination(for: StaffEventRoute.self) { route in
                    StaffEventView(team: team, route: route) { Task { await load() } }
                }
                .navigationDestination(for: TournamentRoute.self) { route in
                    TournamentView(team: team, route: route) { Task { await load() } }
                }
                .navigationDestination(for: LineupRoute.self) { route in
                    LineupView(team: team, route: route) { Task { await load() } }
                }
        }
        .sheet(item: $addingGame) { target in
            GameFormSheet(team: team, target: target) { id in
                Task { await load() }
                path.append(StaffEventRoute(type: .game, id: id, title: "Game"))
            }
        }
        .sheet(isPresented: $addingPractice) {
            PracticeFormSheet(team: team, practiceId: nil) { Task { await load() } }
        }
        .sheet(isPresented: $addingTournament) {
            TournamentFormSheet(team: team, page: nil) { id, _ in
                Task { await load() }
                path.append(TournamentRoute(id: id, name: "Tournament"))
            }
        }
        .task { await load() }
        .onChange(of: scenePhase) { _, now in
            if now == .active { Task { await load() } }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let schedule {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    header(schedule.webPaths)
                    if schedule.upcoming.isEmpty {
                        empty(schedule)
                    }
                    ForEach(schedule.upcoming) { item in
                        switch item {
                        case .event(let event):
                            NavigationLink(value: StaffEventRoute(type: event.type, id: event.id, title: event.title)) {
                                StaffEventRow(event: event, today: schedule.today)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("scheduleEvent")
                        case .tournament(let tournament):
                            if native {
                                NavigationLink(value: TournamentRoute(id: tournament.id, name: tournament.name)) {
                                    StaffTournamentRow(tournament: tournament, url: nil, native: true)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("scheduleTournament")
                            } else {
                                StaffTournamentRow(tournament: tournament, url: app.webURL(tournament.webPath))
                            }
                        }
                    }
                    if !schedule.past.isEmpty { past(schedule.past) }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .refreshable { await load() }
        } else if let loadError {
            CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load the schedule", message: loadError) {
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

    private func header(_ paths: TeamSchedule.WebPaths) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Schedule")
                .font(.btDisplay)
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Menu {
                if native {
                    Button { addingGame = GameFormTarget(gameId: nil) } label: { Label("Add a game", systemImage: "soccerball") }
                        .accessibilityIdentifier("addGame")
                    Button { addingPractice = true } label: { Label("Add a practice", systemImage: "figure.run") }
                        .accessibilityIdentifier("addPractice")
                    Button { addingTournament = true } label: { Label("Add a tournament", systemImage: "trophy") }
                        .accessibilityIdentifier("addTournament")
                } else {
                    webItem("Add a game", "soccerball", paths.addGame)
                    webItem("Add a practice", "figure.run", paths.addPractice)
                    webItem("Add a tournament", "trophy", paths.addTournament)
                }
                Divider()
                webItem(team.kind == .adult ? "Jobs by player" : "Jobs by family", "hand.raised", paths.jobsByFamily)
            } label: {
                Label("Add", systemImage: "plus")
                    .font(.btLabel)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .glassEffect(.regular.interactive(), in: .capsule)
            }
            .accessibilityHint(native ? "Add a game, practice or tournament" : "Adding opens on the web")
            .accessibilityIdentifier("scheduleAdd")
        }
        .padding(.horizontal, 4)
        .padding(.top, 8)
    }

    @ViewBuilder
    private func webItem(_ title: String, _ symbol: String, _ path: String?) -> some View {
        if let path, let url = app.webURL(path) {
            Link(destination: url) { Label(title, systemImage: symbol) }
        }
    }

    private func empty(_ schedule: TeamSchedule) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text(schedule.past.isEmpty ? "Nothing scheduled yet" : "Nothing coming up").font(.btTitle).foregroundStyle(Palette.ink)
                Text(schedule.past.isEmpty
                     ? "Schedule a game to start planning lineups, or add your practices."
                     : "Everything scheduled is in the past.")
                    .font(.btBody).foregroundStyle(Palette.muted)
                if native {
                    Button { addingGame = GameFormTarget(gameId: nil) } label: { Label("Add a game", systemImage: "plus") }
                        .buttonStyle(.btRaised)
                } else if let path = schedule.webPaths.addGame, let url = app.webURL(path) {
                    Link(destination: url) { Label("Add a game", systemImage: "safari") }
                        .buttonStyle(.btRaised)
                }
            }
            .padding(20)
        }
    }

    private func past(_ games: [TeamSchedule.PastGame]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(.snappy) { showPast.toggle() }
            } label: {
                HStack {
                    Text("Past games").font(.btLabel).foregroundStyle(Palette.muted)
                    Chip(text: "\(games.count)")
                    Spacer()
                    Image(systemName: showPast ? "chevron.up" : "chevron.down").font(.footnote).foregroundStyle(Palette.subtle)
                }
                .padding(.horizontal, 4)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(showPast ? "Hide past games" : "Show \(games.count) past games")
            .accessibilityIdentifier("pastGames")
            if showPast {
                Card {
                    ForEach(Array(games.enumerated()), id: \.element.id) { index, game in
                        if index > 0 { Divider().overlay(Palette.line).padding(.leading, 86) }
                        PastGameRow(game: game, url: game.lineupPath.flatMap(app.webURL), native: app.isOn(.lineupsPlanner))
                    }
                }
            }
        }
        .padding(.top, 8)
    }

    private func load() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            schedule = try await app.call { () async throws(APIFailure) in try await app.api.teamSchedule(team.id) }
            loadError = nil
        } catch {
            if schedule == nil { loadError = error.message }
            if error.code == .notFound { await app.refresh() }
        }
    }
}

/// Which event page to open
nonisolated struct StaffEventRoute: Hashable, Sendable {
    let type: EventType
    let id: String
    /// Shown while the page loads
    let title: String
}

/// One game or practice on the Schedule.
struct StaffEventRow: View {
    let event: TeamSchedule.Event
    let today: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            DateTile(iso: event.date, kind: event.type == .game ? .game : .practice)
                .opacity(event.cancelled ? 0.6 : 1)
            VStack(alignment: .leading, spacing: 4) {
                badges
                Text(event.type == .game ? event.title : ScheduleFormat.longDate(event.date))
                    .font(.btTitle)
                    .foregroundStyle(event.cancelled ? Palette.muted : Palette.ink)
                    .strikethrough(event.cancelled)
                details
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Palette.subtle).padding(.top, 4)
        }
        .padding(16)
        .background {
            HStack(spacing: 0) {
                (event.type == .game ? Palette.game : Palette.practice).frame(width: 4)
                Palette.surface
            }
            .clipShape(.rect(cornerRadius: 20))
            .raised(Palette.surface, in: .rect(cornerRadius: 20))
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens who's coming and the jobs")
    }

    private var badges: some View {
        FlowRow {
            Label(event.type == .game ? "Game" : "Practice", systemImage: event.type == .game ? "soccerball" : "figure.run")
                .font(.btCaption)
                .textCase(.uppercase)
                .foregroundStyle(event.type == .game ? Palette.game : Palette.practice)
            if let side = event.homeAway, side != .unknown { Chip(text: side == .home ? "Home" : "Away") }
            if event.weekly { Chip(text: "Weekly", systemImage: "arrow.trianglehead.2.clockwise") }
            if event.cancelled {
                Chip(text: "Cancelled", tone: .danger)
            } else if let soon = ScheduleFormat.relative(event.date, today: today) {
                Chip(text: soon, tone: .primary)
            }
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 3) {
            if event.type == .game { line("calendar", ScheduleFormat.longDate(event.date)) }
            line("clock", ScheduleFormat.eventTime(event.type, start: event.time, end: event.endTime) ?? "Time TBD")
            if let arrive = ScheduleFormat.time(event.arriveBy) { line("timer", "Arrive \(arrive)") }
            if let place = event.location { line("mappin.and.ellipse", place) }
            if let tournament = event.tournament { line("trophy", "Part of \(tournament.name)") }
            if let notes = event.familyNotes, !notes.isEmpty { line("note.text", notes, limit: 2) }
            if let notes = event.coachNotes, !notes.isEmpty {
                line("lock", notes, limit: 2).accessibilityLabel("Coach notes, only staff see these: \(notes)")
            }
            if let rsvps = event.rsvps {
                Label(rsvps.summary, systemImage: "person.2")
                    .font(.btSmall.weight(.semibold))
                    .foregroundStyle(rsvps.none > 0 ? Palette.ink : Palette.success)
                    .padding(.top, 2)
            }
            ForEach(event.jobs) { job in line("hand.raised", job.summary) }
            ForEach(event.expenses) { expense in line("dollarsign.circle", "\(expense.name) · \(Money.format(expense.cents))") }
        }
        .font(.btSmall)
        .foregroundStyle(Palette.muted)
    }

    private func line(_ symbol: String, _ text: String, limit: Int? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: symbol).imageScale(.small).frame(width: 16).accessibilityHidden(true)
            Text(text).lineLimit(limit).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// A tournament above its games: opens its page, or the web's when schedule.staff is off.
private struct StaffTournamentRow: View {
    let tournament: TeamSchedule.Tournament
    let url: URL?
    var native = false

    var body: some View {
        let row = HStack(alignment: .top, spacing: 12) {
            DateTile(iso: tournament.startDate, kind: .other)
            VStack(alignment: .leading, spacing: 4) {
                Label("Tournament", systemImage: "trophy.fill").font(.btCaption).textCase(.uppercase).foregroundStyle(Palette.warning)
                Text(tournament.name).font(.btTitle).foregroundStyle(Palette.ink)
                Text([ScheduleFormat.dateSpan(tournament.startDate, tournament.endDate), games, tournament.location].compactMap(\.self).joined(separator: " · "))
                    .font(.btSmall).foregroundStyle(Palette.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: native ? "chevron.right" : "safari").font(.footnote).foregroundStyle(Palette.subtle).padding(.top, 4)
        }
        .padding(16)
        .raised(Palette.surface, in: .rect(cornerRadius: 20))
        .contentShape(.rect)
        .accessibilityElement(children: .combine)

        if let url {
            Link(destination: url) { row }
                .buttonStyle(.plain)
                .accessibilityHint("Opens its games and details on the web")
        } else {
            row
        }
    }

    private var games: String {
        tournament.games == 0 ? "No games yet" : tournament.games == 1 ? "1 game" : "\(tournament.games) games"
    }
}

private struct PastGameRow: View {
    let game: TeamSchedule.PastGame
    let url: URL?
    /// The lineup opens in the app (lineups.planner)
    let native: Bool

    var body: some View {
        let row = HStack(alignment: .top, spacing: 14) {
            DateTile(iso: game.date, kind: .game).opacity(0.7)
            VStack(alignment: .leading, spacing: 3) {
                Text(game.title).font(.btBodyStrong).foregroundStyle(Palette.muted)
                Text([ScheduleFormat.shortDate(game.date), ScheduleFormat.time(game.time), game.location].compactMap(\.self).joined(separator: " · "))
                    .font(.btSmall).foregroundStyle(Palette.subtle)
                if let notes = game.coachNotes, !notes.isEmpty {
                    Text(notes).font(.btSmall).foregroundStyle(Palette.subtle).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if native {
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Palette.subtle)
            } else if url != nil {
                Image(systemName: "safari").font(.footnote).foregroundStyle(Palette.subtle)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)

        if native {
            NavigationLink(value: LineupRoute(gameId: game.id, title: game.title)) { row }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the lineup")
        } else if let url {
            Link(destination: url) { row }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the lineup on the web")
        } else {
            row
        }
    }
}
