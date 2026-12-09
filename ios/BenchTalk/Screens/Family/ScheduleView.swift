import SwiftUI

/// The family Schedule tab: the next game on plum at the top, then every
/// tournament, game and practice from today on, on every team the family has
/// kids on. Reloads on pull, and when the app comes back to the foreground
/// (there's no realtime in the app yet).
struct ScheduleView: View {
    let me: Me
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: ScheduleModel?

    var body: some View {
        NavigationStack {
            Group {
                if let model {
                    content(model)
                } else {
                    Color.clear
                }
            }
            .background(ScreenGround())
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Lockup(tile: 32).fixedSize() }
                    .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .topBarTrailing) { AccountMenu(me: me) }
            }
        }
        .task {
            if model == nil { model = ScheduleModel(app: app) }
            await model?.load()
        }
        .onChange(of: scenePhase) { _, now in
            if now == .active { Task { await model?.load() } }
        }
    }

    @ViewBuilder
    private func content(_ model: ScheduleModel) -> some View {
        if let schedule = model.schedule {
            list(schedule, model: model)
        } else if let error = model.loadError {
            CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load the schedule", message: error) {
                Button {
                    Task { await model.load() }
                } label: {
                    BusyLabel(title: "Try again", busy: model.loading)
                }
                .buttonStyle(.btPrimary)
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func list(_ schedule: FamilySchedule, model: ScheduleModel) -> some View {
        let teams = Set(schedule.kids.map(\.teamId))
        let teamName = { (teamId: String) in teams.count > 1 ? schedule.kids.first { $0.teamId == teamId }?.teamName : nil }
        let next = schedule.events.first { $0.type == .game && !$0.cancelled }
        let items = ScheduleItem.list(schedule, leaving: next?.key)

        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                Text("Schedule")
                    .font(.btDisplay)
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, 4)
                    .padding(.top, 8)
                    .accessibilityAddTraits(.isHeader)

                if app.updateAvailable { UpdateAvailableCard() }

                ForEach(schedule.guestTeams, id: \.teamId) { guest in
                    Text("You're a guest \(teams.count > 1 ? "on \(guest.teamName) " : "")through \(ScheduleFormat.shortDate(guest.lastDay)), so the schedule ends there.")
                        .font(.btSmall)
                        .foregroundStyle(Palette.muted)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Palette.surface2, in: .rect(cornerRadius: 14))
                }

                if let next {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Next game").font(.btLabel).foregroundStyle(Palette.muted).padding(.horizontal, 4)
                        card(next, schedule: schedule, teamName: teamName(next.teamId), hero: true, model: model)
                    }
                }

                if items.isEmpty && next == nil {
                    CenteredCard(systemImage: "calendar", title: "Nothing scheduled yet", message: "New games and practices show up here as soon as the coach adds them.")
                }

                ForEach(items) { item in
                    switch item {
                    case .tournament(let tournament):
                        TournamentCard(tournament: tournament, teamName: teamName(tournament.teamId))
                    case .event(let event):
                        card(event, schedule: schedule, teamName: teamName(event.teamId), hero: false, model: model)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .refreshable { await model.load() }
        .alert("That didn't work", isPresented: Binding(get: { model.actionError != nil }, set: { if !$0 { model.actionError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.actionError ?? "")
        }
    }

    private func card(_ event: ScheduleEvent, schedule: FamilySchedule, teamName: String?, hero: Bool, model: ScheduleModel) -> some View {
        EventCard(
            event: event,
            kids: schedule.kids,
            today: schedule.today,
            teamName: teamName,
            hero: hero,
            rsvpOn: app.isOn(.scheduleRSVP),
            jobsOn: app.isOn(.scheduleJobs),
            model: model
        )
    }
}

/// A row on the schedule: a tournament above its first day's games, or one event.
nonisolated enum ScheduleItem: Identifiable, Equatable {
    case tournament(Tournament)
    case event(ScheduleEvent)

    var id: String {
        switch self {
        case .tournament(let tournament): "tournament-\(tournament.id)"
        case .event(let event): event.key
        }
    }

    /// Events in the server's order (date, then time), each tournament just
    /// before its first day; one already under way goes at the top.
    /// `leaving` is the event shown on its own above the list.
    static func list(_ schedule: FamilySchedule, leaving key: String?) -> [ScheduleItem] {
        var items: [ScheduleItem] = []
        var placed = Set<String>()
        for event in schedule.events {
            for tournament in schedule.tournaments where !placed.contains(tournament.id) && max(tournament.startDate, schedule.today) <= event.date {
                items.append(.tournament(tournament))
                placed.insert(tournament.id)
            }
            if event.key != key { items.append(.event(event)) }
        }
        items += schedule.tournaments.filter { !placed.contains($0.id) }.map(ScheduleItem.tournament)
        return items
    }
}

/// An empty state inside a card.
struct CenteredCard: View {
    let systemImage: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(Palette.primary)
                .frame(width: 52, height: 52)
                .background(Palette.primarySoft, in: .rect(cornerRadius: 14))
                .accessibilityHidden(true)
            Text(title).font(.btBodyStrong).foregroundStyle(Palette.ink)
            Text(message).font(.btSmall).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(Palette.surface, in: .rect(cornerRadius: 20))
        .elevation(1)
    }
}
