import SwiftUI

/// The event page for staff (screen coach-03-event), as the web's event page
/// shows it: the event's jobs (add, edit, put someone on, take them off,
/// remind, ask for volunteers) and who's coming, with answering for a family
/// and Remind for who hasn't answered. Every change answers with the page as
/// it is now (docs/api/v1/README.md), so the screen redraws from that. Edit
/// opens the game or practice form (schedule.staff), where a practice can also
/// be cancelled, restored or deleted.
struct StaffEventView: View {
    let team: StaffTeam
    let route: StaffEventRoute
    /// Something changed: the Schedule behind this reloads
    let changed: () -> Void
    @Environment(AppModel.self) private var app
    @State private var page: StaffEvent?
    @State private var loadError: String?
    @State private var actionError: String?
    @State private var notice: String?
    @State private var busy: String?
    @State private var editing: JobEditor?
    @State private var deleting: StaffEvent.Job?
    @State private var removing: (job: StaffEvent.Job, holder: StaffEvent.Job.Holder)?
    @State private var reminding = false
    @State private var editingEvent = false
    @Environment(\.dismiss) private var dismiss

    private var adult: Bool { team.kind == .adult }

    var body: some View {
        content
            .background(ScreenGround())
            .navigationTitle(page?.event.title ?? route.title)
            .navigationBarTitleDisplayMode(.inline)
            .task { await load() }
            .toolbar {
                if page != nil, app.isOn(.scheduleStaff) {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Edit") { editingEvent = true }
                            .accessibilityIdentifier("editEvent")
                    }
                }
            }
            .sheet(isPresented: $editingEvent) {
                if route.type == .game {
                    GameFormSheet(team: team, target: GameFormTarget(gameId: route.id)) { _ in edited() }
                } else {
                    PracticeFormSheet(team: team, practiceId: route.id, saved: edited) {
                        changed()
                        dismiss()
                    }
                }
            }
            .sheet(item: $editing) { editor in
                JobFormSheet(editor: editor, adult: adult) { fields in
                    await save(fields, editing: editor.job)
                }
            }
            .sheet(isPresented: $reminding) {
                RemindSheet(team: team, route: route, adult: adult) { message in
                    notice = message
                    Task { await load() }
                }
            }
            .alert("Delete \(deleting?.title ?? "this job")?", isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } }) {
                Button("Delete", role: .destructive) {
                    if let job = deleting { Task { await act("delete-\(job.id)") { () async throws(APIFailure) in
                        try await app.api.deleteJob(job.id, teamId: team.id, route.type, route.id)
                    } } }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Whoever is on it comes off it too.")
            }
            .alert("Take \(removing?.holder.label ?? "them") off \(removing?.job.title ?? "this job")?",
                   isPresented: Binding { removing != nil } set: { if !$0 { removing = nil } }) {
                Button("Take off", role: .destructive) {
                    if let removing {
                        Task {
                            await act("off-\(removing.holder.signupId)") { () async throws(APIFailure) in
                                try await app.api.unassignJob(removing.job.id, signupId: removing.holder.signupId, teamId: team.id, route.type, route.id)
                            }
                        }
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
    }

    @ViewBuilder
    private var content: some View {
        if let page {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    EventSummaryCard(event: page.event, today: page.today)
                    if route.type == .game, app.isOn(.lineupsPlanner) {
                        NavigationLink(value: LineupRoute(gameId: route.id, title: page.event.title)) {
                            Label("Plan the lineup", systemImage: "sportscourt").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.btRaised)
                        .accessibilityIdentifier("eventLineup")
                    }
                    if let notice {
                        Label(notice, systemImage: "checkmark.circle.fill")
                            .font(.btLabel)
                            .foregroundStyle(Palette.success)
                            .padding(.horizontal, 14).padding(.vertical, 12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Palette.successSoft, in: .rect(cornerRadius: 12))
                            .accessibilityIdentifier("eventNotice")
                    }
                    if let actionError { ErrorBanner(message: actionError) }
                    if app.isOn(.scheduleJobs) { jobs(page) }
                    coming(page)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .refreshable { await load() }
        } else if let loadError {
            CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load \(route.title)", message: loadError) {
                Button { Task { await load() } } label: { Text("Try again") }
                    .buttonStyle(.btPrimary)
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: Jobs

    private func jobs(_ page: StaffEvent) -> some View {
        Card {
            HStack {
                Text("Jobs").font(.btLabel).foregroundStyle(Palette.muted).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { editing = JobEditor(job: nil) } label: {
                    Label("Add a job", systemImage: "plus").font(.btLabel).frame(minHeight: 44)
                }
                .accessibilityIdentifier("addJob")
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            if page.jobs.isEmpty {
                Text("Snacks, setting up the goals, bringing the tent: add what this \(route.type == .game ? "game" : "practice") needs.")
                    .font(.btSmall).foregroundStyle(Palette.muted)
                    .padding(.horizontal, 20).padding(.bottom, 16)
            }
            ForEach(Array(page.jobs.enumerated()), id: \.element.id) { index, job in
                if index > 0 { Divider().overlay(Palette.line).padding(.leading, 20) }
                jobRow(job, page)
            }
        }
    }

    private func jobRow(_ job: StaffEvent.Job, _ page: StaffEvent) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(job.title).font(.btBodyStrong).foregroundStyle(Palette.ink)
                    Text(jobDetail(job)).font(.btSmall).foregroundStyle(Palette.muted)
                }
                Spacer()
                jobMenu(job, page)
            }
            ForEach(job.holders) { holder in
                HStack {
                    Image(systemName: holder.kind == "staff" ? "person.badge.shield.checkmark" : "person.2").imageScale(.small).foregroundStyle(Palette.subtle)
                    Text(holder.label).font(.btSmall).foregroundStyle(Palette.ink)
                    Spacer()
                    Button { removing = (job, holder) } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.subtle).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Take \(holder.label) off \(job.title)")
                    .disabled(busy != nil)
                }
            }
            if job.openSpots > 0 {
                Text(job.openSpots == 1 ? "1 spot open" : "\(job.openSpots) spots open").font(.btSmall).foregroundStyle(Palette.warning)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private func jobMenu(_ job: StaffEvent.Job, _ page: StaffEvent) -> some View {
        Menu {
            if job.openSpots > 0, !page.assignable.isEmpty {
                Menu {
                    let taken = Set(job.holders.map(\.label))
                    ForEach(page.assignable.filter { !taken.contains($0.label) }) { person in
                        Button(person.label) {
                            Task { await act("on-\(job.id)") { () async throws(APIFailure) in
                                try await app.api.assignJob(job.id, to: person.key, teamId: team.id, route.type, route.id)
                            } }
                        }
                    }
                } label: { Label("Put someone on it", systemImage: "person.badge.plus") }
            }
            if page.canRemindJobs, !job.holders.isEmpty {
                Button { Task { await act("remind-\(job.id)") { () async throws(APIFailure) in
                    try await app.api.remindJob(job.id, to: "holders", teamId: team.id, route.type, route.id)
                } } } label: {
                    Label("Remind them", systemImage: "bell")
                }
            }
            if page.canRemindJobs, job.mode == .volunteer, job.openSpots > 0 {
                Button { Task { await act("ask-\(job.id)") { () async throws(APIFailure) in
                    try await app.api.remindJob(job.id, to: "volunteers", teamId: team.id, route.type, route.id)
                } } } label: {
                    Label(adult ? "Ask players to sign up" : "Ask families to sign up", systemImage: "megaphone")
                }
            }
            Button { editing = JobEditor(job: job) } label: { Label("Edit", systemImage: "pencil") }
            Button(role: .destructive) { deleting = job } label: { Label("Delete", systemImage: "trash") }
        } label: {
            Group {
                if busy?.hasSuffix(job.id) == true {
                    ProgressView()
                } else {
                    Image(systemName: "ellipsis.circle").font(.title3)
                }
            }
            .frame(width: 44, height: 44)
        }
        .accessibilityLabel("\(job.title) options")
        .accessibilityIdentifier("jobMenu")
        .disabled(busy != nil)
    }

    private func jobDetail(_ job: StaffEvent.Job) -> String {
        var parts: [String] = []
        if let when = ScheduleFormat.timing(job.timing, route.type) { parts.append(when.prefix(1).uppercased() + when.dropFirst()) }
        parts.append(job.mode == .assigned ? "Staff assign" : "Volunteers")
        parts.append(job.spots == 1 ? "1 person" : "\(job.spots) people")
        if let details = job.details, !details.isEmpty { parts.append(details) }
        return parts.joined(separator: " · ")
    }

    // MARK: Who's coming

    private func coming(_ page: StaffEvent) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Self.groups, id: \.title) { group in
                let players = page.players.filter { group.matches($0.status) }
                if !players.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(group.title).font(.btLabel).foregroundStyle(group.tint)
                            Text("\(players.count)").font(.btLabel).foregroundStyle(Palette.subtle)
                            Spacer()
                            if group.status == nil, page.canAnswer {
                                Button { reminding = true } label: {
                                    Label("Remind", systemImage: "bell").font(.btLabel).padding(.horizontal, 12).frame(minHeight: 44)
                                        .glassEffect(.regular.interactive(), in: .capsule)
                                }
                                .accessibilityIdentifier("remindWaiting")
                            }
                        }
                        .padding(.horizontal, 4)
                        .accessibilityElement(children: .contain)
                        Card {
                            ForEach(Array(players.enumerated()), id: \.element.id) { index, player in
                                if index > 0 { Divider().overlay(Palette.line).padding(.leading, 20) }
                                playerRow(player, page)
                            }
                        }
                    }
                }
            }
        }
    }

    private func playerRow(_ player: StaffEvent.Player, _ page: StaffEvent) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(player.jerseyNumber.map { "\(player.name) #\($0)" } ?? player.name).font(.btBodyStrong).foregroundStyle(Palette.ink)
                if let answerer = player.answeredBy {
                    Text("Answered by \(answerer)").font(.btSmall).foregroundStyle(Palette.muted)
                } else if player.onApp {
                    Text(adult ? "On the app" : "Family is on the app").font(.btSmall).foregroundStyle(Palette.muted)
                } else {
                    Chip(text: adult ? "Not on the app" : "Family not on the app")
                }
            }
            Spacer()
            if page.canAnswer {
                Menu {
                    ForEach(RSVPStatus.choices, id: \.self) { status in
                        Button {
                            Task { await act("rsvp-\(player.id)") { () async throws(APIFailure) in
                                try await app.api.answerFor(player.id, status: status, teamId: team.id, route.type, route.id)
                            } }
                        } label: {
                            if player.status == status { Label(status.label, systemImage: "checkmark") } else { Text(status.label) }
                        }
                    }
                } label: {
                    Group {
                        if busy == "rsvp-\(player.id)" {
                            ProgressView()
                        } else {
                            HStack(spacing: 4) {
                                Text(player.status?.label ?? "Answer")
                                Image(systemName: "chevron.up.chevron.down").imageScale(.small)
                            }
                        }
                    }
                    .font(.btLabel)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                }
                .accessibilityLabel("Answer for \(player.name), now \(player.status?.label ?? "no reply")")
                .accessibilityIdentifier("answerFor")
                .disabled(busy != nil)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
    }

    private struct StatusGroup {
        let title: String
        let status: RSVPStatus?
        let tint: Color
        func matches(_ other: RSVPStatus?) -> Bool { status == nil ? (other == nil || other == .unknown) : other == status }
    }

    private static let groups = [
        StatusGroup(title: "Going", status: .yes, tint: Palette.success),
        StatusGroup(title: "Maybe", status: .maybe, tint: Palette.muted),
        StatusGroup(title: "Can't go", status: .no, tint: Palette.muted),
        StatusGroup(title: "No reply yet", status: nil, tint: Palette.warning),
    ]

    // MARK: Loading and changes

    private func load() async {
        do {
            page = try await app.call { () async throws(APIFailure) in try await app.api.staffEvent(team.id, route.type, route.id) }
            loadError = nil
        } catch {
            if page == nil { loadError = error.message }
        }
    }

    /// One change; the answer is the page as it is now.
    private func act(_ key: String, _ call: @escaping () async throws(APIFailure) -> StaffEvent) async {
        busy = key
        actionError = nil
        notice = nil
        defer { busy = nil }
        do {
            let updated = try await app.call(call)
            withAnimation(.snappy) { page = updated }
            notice = updated.message
            changed()
        } catch {
            actionError = error.message
        }
    }

    /// The game or practice was saved, cancelled or restored
    private func edited() {
        notice = nil
        actionError = nil
        changed()
        Task { await load() }
    }

    /// The job form's Save: nil when it worked, otherwise what to show in the form
    private func save(_ fields: JobFields, editing job: StaffEvent.Job?) async -> String? {
        do {
            let updated = try await app.call { () async throws(APIFailure) in
                if let job {
                    try await app.api.editJob(job.id, fields, teamId: team.id, route.type, route.id)
                } else {
                    try await app.api.addJob(fields, teamId: team.id, route.type, route.id)
                }
            }
            page = updated
            changed()
            return nil
        } catch {
            return error.message
        }
    }
}

/// The event's details at the top of its page.
private struct EventSummaryCard: View {
    let event: StaffEvent.Event
    let today: String

    var body: some View {
        Card {
            HStack(alignment: .top, spacing: 14) {
                DateTile(iso: event.date, kind: event.type == .game ? .game : .practice)
                VStack(alignment: .leading, spacing: 4) {
                    FlowRow {
                        if let side = event.homeAway, side != .unknown { Chip(text: side == .home ? "Home" : "Away") }
                        if event.cancelled {
                            Chip(text: "Cancelled", tone: .danger)
                        } else if let soon = ScheduleFormat.relative(event.date, today: today) {
                            Chip(text: soon, tone: .primary)
                        }
                    }
                    Text(event.title).font(.btTitle).foregroundStyle(Palette.ink).strikethrough(event.cancelled)
                    Group {
                        Text(ScheduleFormat.longDate(event.date))
                        Text(ScheduleFormat.eventTime(event.type, start: event.time, end: event.endTime) ?? "Time TBD")
                        if let arrive = ScheduleFormat.time(event.arriveBy) { Text("Arrive \(arrive)") }
                        if let place = event.location { Text(place) }
                        if let tournament = event.tournament { Text("Part of \(tournament.name)") }
                        if let notes = event.notes, !notes.isEmpty { Text(notes) }
                    }
                    .font(.btSmall)
                    .foregroundStyle(Palette.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(20)
            .accessibilityElement(children: .combine)
            if event.cancelled {
                Text("This \(event.type == .game ? "game" : "practice") is cancelled.")
                    .font(.btLabel).foregroundStyle(Palette.warning)
                    .padding(.horizontal, 20).padding(.bottom, 16)
            }
        }
    }
}
