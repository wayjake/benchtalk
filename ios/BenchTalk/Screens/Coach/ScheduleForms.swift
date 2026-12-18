import SwiftUI

// Adding and editing games, practices and tournaments (schedule.staff), the
// same fields and rules as the web's forms. Each form loads its GET first (the
// values, the Arrive choices, the tournaments, who a change reaches), and the
// server checks what's saved: a refusal comes back as the web form's message.

/// Which game form to open: a new one (in a tournament, from its page) or an edit.
struct GameFormTarget: Identifiable, Hashable {
    let gameId: String?
    var tournamentId: String? = nil
    var id: String { gameId ?? "new-\(tournamentId ?? "")" }
}

/// Schedule game, or Edit game.
struct GameFormSheet: View {
    let team: StaffTeam
    let target: GameFormTarget
    /// Saved, with the game's id
    let saved: (String) -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var form: GameForm?
    @State private var loadError: String?
    @State private var opponent = ""
    @State private var date = Date.now
    @State private var hasTime = false
    @State private var time = FormDates.time("09:00") ?? .now
    @State private var homeAway = ""
    @State private var field = ""
    @State private var familyNotes = ""
    @State private var coachNotes = ""
    @State private var arrive: Int?
    @State private var tournamentId: String?
    @State private var notify = false
    @State private var saving = false
    @State private var error: String?

    private var families: String { team.kind == .adult ? "players" : "families" }
    private var editing: Bool { target.gameId != nil }

    var body: some View {
        NavigationStack {
            Group {
                if let form {
                    fields(form)
                } else if let loadError {
                    CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load the game", message: loadError) {
                        Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(ScreenGround())
            .navigationTitle(editing ? "Edit game" : "Schedule game")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button { Task { await save() } } label: {
                        if saving { ProgressView() } else { Text(editing ? "Save" : "Add") }
                    }
                    .disabled(form == nil || saving || FormDates.text(opponent) == nil || homeAway.isEmpty)
                    .accessibilityIdentifier("saveGame")
                }
            }
        }
        .task { await load() }
    }

    private func fields(_ form: GameForm) -> some View {
        Form {
            if let error {
                Section { ErrorBanner(message: error).listRowInsets(EdgeInsets()) }
            }
            if !form.tournaments.isEmpty {
                Section {
                    Picker("Tournament", selection: $tournamentId) {
                        Text("Not part of a tournament").tag(String?.none)
                        ForEach(form.tournaments) { choice in
                            Text("\(choice.name) (\(choice.dates))").tag(String?.some(choice.id))
                        }
                    }
                    .accessibilityIdentifier("gameTournament")
                }
                .listRowBackground(Palette.surface)
            }
            Section {
                TextField("Opponent, like Eagles", text: $opponent)
                    .textInputAutocapitalization(.words)
                    .accessibilityIdentifier("gameOpponent")
                Picker("Home or away", selection: $homeAway) {
                    Text("Home").tag("home")
                    Text("Away").tag("away")
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("gameHomeAway")
            }
            .listRowBackground(Palette.surface)
            Section {
                DatePicker("Date", selection: $date, displayedComponents: .date)
                    .accessibilityIdentifier("gameDate")
                Toggle("Kickoff time", isOn: $hasTime.animation())
                    .accessibilityIdentifier("gameHasTime")
                if hasTime {
                    DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                        .accessibilityIdentifier("gameTime")
                }
                ArrivePicker(options: form.arriveOptions, selection: $arrive)
            } footer: {
                Text(hasTime ? "How long before kickoff \(families) should get there. The team default is in Settings on the web." : "No time yet: it shows as Time TBD.")
            }
            .listRowBackground(Palette.surface)
            Section("Field or location (optional)") {
                TextField("Field 1, Central Park", text: $field)
                    .accessibilityIdentifier("gameField")
            }
            .listRowBackground(Palette.surface)
            Section {
                TextField("Wear the white jerseys, bring extra water", text: $familyNotes, axis: .vertical)
                    .lineLimit(2...5)
                    .onChange(of: familyNotes) { _, now in
                        let limit = form.limits?.familyNotes ?? 1000
                        if now.count > limit { familyNotes = String(now.prefix(limit)) }
                    }
            } header: {
                Text("Notes for \(families) (optional)")
            } footer: {
                Text("Shown on \(families)' schedules and in synced calendars.")
            }
            .listRowBackground(Palette.surface)
            Section {
                TextField("Ricardo leaves at halftime, try Mia in goal", text: $coachNotes, axis: .vertical)
                    .lineLimit(2...5)
                    .accessibilityIdentifier("gameCoachNotes")
            } header: {
                Text("Coach notes (optional)")
            } footer: {
                Text("Only the team staff see these.")
            }
            .listRowBackground(Palette.surface)
            if let box = form.notify {
                Section {
                    Toggle("Notify \(families) about this change", isOn: $notify)
                        .font(.btBodyStrong)
                        .accessibilityIdentifier("notifyFamilies")
                } footer: {
                    Text(box.hint)
                }
                .listRowBackground(Palette.surface)
            }
        }
        .scrollContentBackground(.hidden)
    }

    private func load() async {
        do {
            let loaded = try await app.call { () async throws(APIFailure) in
                if let gameId = target.gameId {
                    try await app.api.gameForm(team.id, gameId)
                } else {
                    try await app.api.newGameForm(team.id, tournament: target.tournamentId)
                }
            }
            let values = loaded.values
            opponent = values.opponent ?? ""
            if let day = FormDates.day(values.date) { date = day }
            hasTime = values.time != nil
            if let kickoff = FormDates.time(values.time) { time = kickoff }
            homeAway = values.homeAway ?? ""
            field = values.field ?? ""
            familyNotes = values.familyNotes ?? ""
            coachNotes = values.coachNotes ?? ""
            arrive = values.arriveMinutes
            tournamentId = values.tournamentId
            form = loaded
            loadError = nil
        } catch {
            loadError = error.message
        }
    }

    private func save() async {
        guard let form else { return }
        saving = true
        error = nil
        defer { saving = false }
        let body = GameBody(
            opponent: opponent.trimmingCharacters(in: .whitespacesAndNewlines),
            date: FormDates.iso(date),
            time: hasTime ? FormDates.hhmm(time) : nil,
            homeAway: homeAway,
            field: FormDates.text(field),
            familyNotes: FormDates.text(familyNotes),
            coachNotes: FormDates.text(coachNotes),
            arriveMinutes: arrive,
            tournamentId: form.tournaments.isEmpty ? nil : tournamentId,
            notifyFamilies: form.notify == nil ? nil : notify
        )
        do {
            let id = try await app.call { () async throws(APIFailure) -> String in
                if let gameId = target.gameId {
                    _ = try await app.api.updateGame(team.id, gameId, body)
                    return gameId
                } else {
                    return try await app.api.createGame(team.id, body).id
                }
            }
            saved(id)
            dismiss()
        } catch {
            self.error = error.message
        }
    }
}

/// How early to arrive: the team default first, then none, then each choice.
struct ArrivePicker: View {
    let options: [ArriveOption]
    @Binding var selection: Int?

    var body: some View {
        Picker("Arrive", selection: $selection) {
            ForEach(options) { option in
                Text(option.label).tag(option.minutes)
            }
        }
        .accessibilityIdentifier("arrive")
    }
}

/// Add practice (one, or every week), or Edit practice with Cancel, Restore and Delete.
struct PracticeFormSheet: View {
    let team: StaffTeam
    /// nil adds practices
    let practiceId: String?
    /// Saved or cancelled or restored
    let saved: () -> Void
    /// Deleted: the event page behind this closes
    var deleted: () -> Void = {}
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var form: PracticeForm?
    @State private var loadError: String?
    @State private var weekly = true
    @State private var weekdays: Set<Int> = []
    @State private var date = Date.now
    @State private var through = Date.now
    @State private var hasStart = true
    @State private var start = FormDates.time("17:30") ?? .now
    @State private var hasEnd = true
    @State private var end = FormDates.time("19:00") ?? .now
    @State private var arrive: Int?
    @State private var location = ""
    @State private var notes = ""
    @State private var applyToSeries = false
    @State private var notify = false
    @State private var saving = false
    @State private var error: String?
    @State private var changingStatus = false
    @State private var deleting: Bool?

    private var families: String { team.kind == .adult ? "players" : "families" }
    private var editing: Bool { practiceId != nil }

    /// Monday first, as the web's form
    private static let days: [(value: Int, short: String, name: String)] = [
        (1, "Mon", "Monday"), (2, "Tue", "Tuesday"), (3, "Wed", "Wednesday"), (4, "Thu", "Thursday"),
        (5, "Fri", "Friday"), (6, "Sat", "Saturday"), (0, "Sun", "Sunday"),
    ]

    var body: some View {
        NavigationStack {
            Group {
                if let form {
                    fields(form)
                } else if let loadError {
                    CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load the practice", message: loadError) {
                        Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(ScreenGround())
            .navigationTitle(editing ? "Edit practice" : "Add practice")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button { Task { await save() } } label: {
                        if saving { ProgressView() } else { Text(editing ? "Save" : "Add") }
                    }
                    .disabled(form == nil || saving || (!editing && weekly && weekdays.isEmpty))
                    .accessibilityIdentifier("savePractice")
                }
            }
            .sheet(isPresented: $changingStatus) {
                if let form, let change = form.statusChange, let practiceId {
                    PracticeStatusSheet(team: team, practiceId: practiceId, change: change) { updated in
                        self.form = updated
                        saved()
                    }
                }
            }
            .confirmationDialog(deleteTitle, isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } }, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if let andLater = deleting { Task { await delete(andLater: andLater) } }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("RSVPs and jobs for it are deleted too. Nobody is notified.")
            }
        }
        .task { await load() }
    }

    private var deleteTitle: String {
        guard deleting == true, let later = form?.laterInSeries else { return "Delete this practice?" }
        return "Delete this and the \(later) later \(later == 1 ? "practice" : "practices")?"
    }

    private func fields(_ form: PracticeForm) -> some View {
        Form {
            if let error {
                Section { ErrorBanner(message: error).listRowInsets(EdgeInsets()) }
            }
            if form.cancelled {
                Section {
                    Label("This practice is cancelled. \(families.capitalized) see it crossed out.", systemImage: "exclamationmark.triangle")
                        .font(.btLabel).foregroundStyle(Palette.warning)
                }
                .listRowBackground(Palette.surface)
            }
            if !editing {
                Section {
                    Picker("How often", selection: $weekly.animation()) {
                        Text("Every week").tag(true)
                        Text("Just once").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("practiceRepeat")
                    if weekly { weekdayPicker }
                }
                .listRowBackground(Palette.surface)
            }
            Section {
                DatePicker(editing ? "Date" : weekly ? "Starting" : "Date", selection: $date, displayedComponents: .date)
                    .accessibilityIdentifier("practiceDate")
                if !editing && weekly {
                    DatePicker("Through", selection: $through, in: date..., displayedComponents: .date)
                        .accessibilityIdentifier("practiceThrough")
                }
            }
            .listRowBackground(Palette.surface)
            Section {
                Toggle("Start time", isOn: $hasStart.animation())
                if hasStart {
                    DatePicker("Starts", selection: $start, displayedComponents: .hourAndMinute)
                        .accessibilityIdentifier("practiceStart")
                    Toggle("End time", isOn: $hasEnd.animation())
                    if hasEnd {
                        DatePicker("Ends", selection: $end, displayedComponents: .hourAndMinute)
                            .accessibilityIdentifier("practiceEnd")
                    }
                }
                ArrivePicker(options: form.arriveOptions, selection: $arrive)
            }
            .listRowBackground(Palette.surface)
            Section("Field or location") {
                TextField("Hart Park, Field 3", text: $location)
                    .accessibilityIdentifier("practiceLocation")
                    .onChange(of: location) { _, now in
                        let limit = form.limits?.location ?? 200
                        if now.count > limit { location = String(now.prefix(limit)) }
                    }
            }
            .listRowBackground(Palette.surface)
            Section("Notes for \(families) (optional)") {
                TextField("Bring shin guards and a full water bottle", text: $notes, axis: .vertical)
                    .lineLimit(2...5)
                    .onChange(of: notes) { _, now in
                        let limit = form.limits?.notes ?? 1000
                        if now.count > limit { notes = String(now.prefix(limit)) }
                    }
            }
            .listRowBackground(Palette.surface)
            if let box = form.notify {
                Section {
                    Toggle("Notify \(families) about this change", isOn: $notify)
                        .font(.btBodyStrong)
                        .accessibilityIdentifier("notifyFamilies")
                } footer: {
                    Text(box.hint)
                }
                .listRowBackground(Palette.surface)
            }
            if form.laterInSeries > 0 {
                Section {
                    Toggle("Also change the \(form.laterInSeries) later \(form.laterInSeries == 1 ? "practice" : "practices") in this series", isOn: $applyToSeries)
                        .font(.btBodyStrong)
                        .accessibilityIdentifier("applyToSeries")
                } footer: {
                    Text("Updates time, arrival, location and notes. Their dates stay the same.")
                }
                .listRowBackground(Palette.surface)
            }
            if editing { manage(form) }
        }
        .scrollContentBackground(.hidden)
    }

    private var weekdayPicker: some View {
        HStack(spacing: 6) {
            ForEach(Self.days, id: \.value) { day in
                let on = weekdays.contains(day.value)
                Button {
                    if on { weekdays.remove(day.value) } else { weekdays.insert(day.value) }
                } label: {
                    Text(day.short)
                        .font(.btSmall.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(on ? Palette.onPrimary : Palette.ink)
                        .background(on ? Palette.primary : Palette.surface2, in: .rect(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(day.name)
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                .accessibilityIdentifier("weekday-\(day.value)")
            }
        }
        .padding(.vertical, 4)
    }

    /// Cancel or restore, and delete, as the web's "Cancel or remove" card
    @ViewBuilder
    private func manage(_ form: PracticeForm) -> some View {
        Section {
            if form.statusChange != nil {
                Button {
                    changingStatus = true
                } label: {
                    Label(form.cancelled ? "Restore practice" : "Cancel practice", systemImage: form.cancelled ? "arrow.uturn.backward" : "nosign")
                }
                .accessibilityIdentifier("practiceStatus")
            }
            Button(role: .destructive) { deleting = false } label: {
                Label("Delete", systemImage: "trash")
            }
            .accessibilityIdentifier("deletePractice")
            if form.laterInSeries > 0 {
                Button(role: .destructive) { deleting = true } label: {
                    Label("Delete this and \(form.laterInSeries) later", systemImage: "trash")
                }
                .accessibilityIdentifier("deletePracticeSeries")
            }
        } header: {
            Text(form.cancelled ? "Restore or remove" : "Cancel or remove")
        } footer: {
            Text("Cancelling keeps it on the schedule, crossed out, and you choose whether to notify \(families). Deleting removes it quietly, along with its RSVPs.")
        }
        .listRowBackground(Palette.surface)
    }

    private func load() async {
        do {
            let loaded = try await app.call { () async throws(APIFailure) in
                if let practiceId {
                    try await app.api.practiceForm(team.id, practiceId)
                } else {
                    try await app.api.newPracticeForm(team.id)
                }
            }
            let values = loaded.values
            if let day = FormDates.day(values.date) { date = day }
            hasStart = values.startTime != nil
            if let starts = FormDates.time(values.startTime) { start = starts }
            hasEnd = values.endTime != nil
            if let ends = FormDates.time(values.endTime) { end = ends }
            arrive = values.arriveMinutes
            location = values.location ?? ""
            notes = values.notes ?? ""
            if let series = loaded.series {
                weekly = series.repeatKind == "weekly"
                weekdays = Set(series.weekdays)
                if let last = FormDates.day(series.endDate) { through = last }
            }
            form = loaded
            loadError = nil
        } catch {
            loadError = error.message
        }
    }

    private func save() async {
        guard let form else { return }
        saving = true
        error = nil
        defer { saving = false }
        let startTime = hasStart ? FormDates.hhmm(start) : nil
        let endTime = hasStart && hasEnd ? FormDates.hhmm(end) : nil
        do {
            try await app.call { () async throws(APIFailure) in
                if let practiceId {
                    let body = PracticeBody(
                        date: FormDates.iso(date), startTime: startTime, endTime: endTime,
                        location: FormDates.text(location), notes: FormDates.text(notes), arriveMinutes: arrive,
                        applyToSeries: form.laterInSeries > 0 ? applyToSeries : nil,
                        notifyFamilies: form.notify == nil ? nil : notify
                    )
                    _ = try await app.api.updatePractice(team.id, practiceId, body)
                } else {
                    let body = NewPracticeBody(
                        repeat: weekly ? "weekly" : "once", startDate: FormDates.iso(date),
                        endDate: weekly ? FormDates.iso(through) : nil, weekdays: weekly ? weekdays.sorted() : nil,
                        startTime: startTime, endTime: endTime,
                        location: FormDates.text(location), notes: FormDates.text(notes), arriveMinutes: arrive
                    )
                    _ = try await app.api.createPractices(team.id, body)
                }
            }
            saved()
            dismiss()
        } catch {
            self.error = error.message
        }
    }

    private func delete(andLater: Bool) async {
        guard let practiceId else { return }
        saving = true
        error = nil
        defer { saving = false }
        do {
            _ = try await app.call { () async throws(APIFailure) in try await app.api.deletePractice(team.id, practiceId, andLater: andLater) }
            deleted()
            dismiss()
        } catch {
            self.error = error.message
        }
    }
}

/// Cancel a practice, or put it back on: whether to tell families, and
/// exactly what they'll see, before anything happens. The notification is a
/// push to everyone on the app with notifications on, and the message is
/// posted in the team chat.
struct PracticeStatusSheet: View {
    let team: StaffTeam
    let practiceId: String
    let change: PracticeForm.StatusChange
    let done: (PracticeForm) -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var notify: Bool
    @State private var title: String
    @State private var message: String
    @State private var saving = false
    @State private var error: String?

    private let titleLimit = 60
    private let messageLimit = 240

    init(team: StaffTeam, practiceId: String, change: PracticeForm.StatusChange, done: @escaping (PracticeForm) -> Void) {
        self.team = team
        self.practiceId = practiceId
        self.change = change
        self.done = done
        _notify = State(initialValue: change.notifyByDefault)
        _title = State(initialValue: change.title)
        _message = State(initialValue: change.body)
    }

    private var restoring: Bool { change.to == "scheduled" }
    private var verb: String { restoring ? "Restore" : "Cancel" }
    private var families: String { team.kind == .adult ? "players" : "families" }
    private var ready: Bool { !notify || (FormDates.text(title) != nil && FormDates.text(message) != nil) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(restoring ? "It goes back on the schedule as normal." : "It stays on the schedule, crossed out, so \(families) can see it's off.")
                        .font(.btBody).foregroundStyle(Palette.muted)
                } header: {
                    Text(change.summary)
                }
                .listRowBackground(Palette.surface)
                if let error {
                    Section { ErrorBanner(message: error).listRowInsets(EdgeInsets()) }
                }
                Section {
                    Toggle("Notify \(families)", isOn: $notify.animation())
                        .font(.btBodyStrong)
                        .accessibilityIdentifier("statusNotify")
                } footer: {
                    Text(change.hint)
                }
                .listRowBackground(Palette.surface)
                if notify {
                    Section("Title") {
                        TextField("Title", text: $title)
                            .onChange(of: title) { _, now in if now.count > titleLimit { title = String(now.prefix(titleLimit)) } }
                    }
                    .listRowBackground(Palette.surface)
                    Section {
                        TextField("Message", text: $message, axis: .vertical)
                            .lineLimit(3...6)
                            .onChange(of: message) { _, now in if now.count > messageLimit { message = String(now.prefix(messageLimit)) } }
                    } header: {
                        Text("Message")
                    } footer: {
                        Text("\(messageLimit - message.count) characters left")
                    }
                    .listRowBackground(Palette.surface)
                }
                Section {
                    Button {
                        Task { await submit() }
                    } label: {
                        BusyLabel(title: notify ? "\(verb) and notify \(families)" : "\(verb) without notifying", busy: saving)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(restoring ? AnyButtonStyle(.btPrimary) : AnyButtonStyle(.btDanger))
                    .disabled(saving || !ready)
                    .accessibilityIdentifier("confirmStatus")
                    Button {
                        dismiss()
                    } label: {
                        Text(restoring ? "Keep it cancelled" : "Keep the practice").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.btRaised)
                    .padding(.top, 8)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            .scrollContentBackground(.hidden)
            .background(ScreenGround())
            .navigationTitle("\(verb) practice")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.large])
    }

    private func submit() async {
        saving = true
        error = nil
        defer { saving = false }
        let body = PracticeStatusBody(status: change.to, notify: notify, title: notify ? FormDates.text(title) : nil, body: notify ? FormDates.text(message) : nil)
        do {
            let updated = try await app.call { () async throws(APIFailure) in try await app.api.setPracticeStatus(team.id, practiceId, body) }
            done(updated)
            dismiss()
        } catch {
            self.error = error.message
        }
    }
}

/// Add tournament, or edit its details.
struct TournamentFormSheet: View {
    let team: StaffTeam
    /// nil adds one
    let page: TournamentPage?
    /// Saved, with the tournament's id and, after an edit, the page as it is now
    let saved: (String, TournamentPage?) -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var start: Date
    @State private var end: Date
    @State private var location: String
    @State private var notes: String
    @State private var saving = false
    @State private var error: String?

    init(team: StaffTeam, page: TournamentPage?, saved: @escaping (String, TournamentPage?) -> Void) {
        self.team = team
        self.page = page
        self.saved = saved
        let tournament = page?.tournament
        let today = Calendar.current.startOfDay(for: .now)
        _name = State(initialValue: tournament?.name ?? "")
        _start = State(initialValue: FormDates.day(tournament?.startDate) ?? today)
        _end = State(initialValue: FormDates.day(tournament?.endDate) ?? today)
        _location = State(initialValue: tournament?.location ?? "")
        _notes = State(initialValue: tournament?.notes ?? "")
    }

    private var families: String { team.kind == .adult ? "players" : "families" }

    var body: some View {
        NavigationStack {
            Form {
                if let error {
                    Section { ErrorBanner(message: error).listRowInsets(EdgeInsets()) }
                }
                Section("Name") {
                    TextField("Winter Kickoff Cup", text: $name)
                        .textInputAutocapitalization(.words)
                        .accessibilityIdentifier("tournamentName")
                        .onChange(of: name) { _, now in if now.count > 100 { name = String(now.prefix(100)) } }
                }
                .listRowBackground(Palette.surface)
                Section {
                    DatePicker("First day", selection: $start, displayedComponents: .date)
                        .accessibilityIdentifier("tournamentStart")
                        .onChange(of: start) { _, now in if end < now { end = now } }
                    DatePicker("Last day", selection: $end, in: start..., displayedComponents: .date)
                        .accessibilityIdentifier("tournamentEnd")
                } footer: {
                    Text("Up to 14 days. Each game keeps its own time and RSVPs.")
                }
                .listRowBackground(Palette.surface)
                Section("Where (optional)") {
                    TextField("Oak Valley Sports Complex", text: $location)
                        .accessibilityIdentifier("tournamentLocation")
                }
                .listRowBackground(Palette.surface)
                Section {
                    TextField("Check-in opens 7:30 AM at the tournament tent", text: $notes, axis: .vertical)
                        .lineLimit(2...6)
                        .onChange(of: notes) { _, now in if now.count > 1000 { notes = String(now.prefix(1000)) } }
                } header: {
                    Text("Notes for \(families) (optional)")
                }
                .listRowBackground(Palette.surface)
            }
            .scrollContentBackground(.hidden)
            .background(ScreenGround())
            .navigationTitle(page == nil ? "Add tournament" : "Edit tournament")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button { Task { await save() } } label: {
                        if saving { ProgressView() } else { Text(page == nil ? "Add" : "Save") }
                    }
                    .disabled(saving || FormDates.text(name) == nil)
                    .accessibilityIdentifier("saveTournament")
                }
            }
        }
    }

    private func save() async {
        saving = true
        error = nil
        defer { saving = false }
        let body = TournamentBody(name: name, startDate: FormDates.iso(start), endDate: FormDates.iso(end), location: FormDates.text(location), notes: FormDates.text(notes))
        do {
            if let page {
                let updated = try await app.call { () async throws(APIFailure) in try await app.api.updateTournament(team.id, page.tournament.id, body) }
                saved(page.tournament.id, updated)
            } else {
                let created = try await app.call { () async throws(APIFailure) in try await app.api.createTournament(team.id, body) }
                saved(created.id, nil)
            }
            dismiss()
        } catch {
            self.error = error.message
        }
    }
}

/// A button style picked at run time
struct AnyButtonStyle: ButtonStyle {
    private let make: (Configuration) -> AnyView

    init<S: ButtonStyle>(_ style: S) {
        make = { AnyView(style.makeBody(configuration: $0)) }
    }

    func makeBody(configuration: Configuration) -> some View { make(configuration) }
}
