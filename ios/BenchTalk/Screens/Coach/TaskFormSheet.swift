import SwiftUI

/// New task and Edit task, as the web's form: what to do, details, a link, a
/// due date, once per family (not on an adult team), whether a coach confirms
/// it, and for a new task who it's for. The server checks it and says what to fix.
struct TaskFormSheet: View {
    let team: StaffTeam
    /// The task being edited; nil makes a new one
    let editing: TaskDetail?
    /// The roster, to pick from for a new task
    let players: [FamilyPlayer]
    let adult: Bool
    /// The task's page as saved
    let saved: (TaskDetail?) -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var details = ""
    @State private var link = ""
    @State private var hasDue = false
    @State private var due = Date()
    @State private var perFamily = false
    @State private var coachConfirms = false
    @State private var everyone = true
    @State private var picked: Set<String> = []
    @State private var saving = false
    @State private var error: String?
    @State private var filled = false

    private var isNew: Bool { editing == nil }
    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty && !saving && (!isNew || everyone || !picked.isEmpty)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let error {
                    Section { ErrorBanner(message: error).listRowInsets(EdgeInsets()) }
                        .accessibilityIdentifier("taskError")
                }
                whatSection
                optionsSection
                if isNew { whoSection }
            }
            .scrollContentBackground(.hidden)
            .background(ScreenGround())
            .navigationTitle(isNew ? "New task" : "Edit task")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button { Task { await save() } } label: {
                        if saving { ProgressView() } else { Text(isNew ? "Add" : "Save") }
                    }
                    .disabled(!canSave)
                    .accessibilityIdentifier("saveTask")
                }
            }
        }
        .onAppear(perform: fill)
    }

    private var whatSection: some View {
        Section {
            TextField("Pay the $85 uniform fee", text: $title, axis: .vertical)
                .accessibilityIdentifier("taskTitle")
            TextField("Details (optional)", text: $details, axis: .vertical)
                .lineLimit(2...6)
                .accessibilityIdentifier("taskDetails")
            TextField("Link (optional)", text: $link)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("taskLink")
            Toggle("Due date", isOn: $hasDue.animation())
                .accessibilityIdentifier("taskHasDue")
            if hasDue {
                DatePicker("Due", selection: $due, displayedComponents: .date)
            }
        } header: {
            Text(adult ? "What players need to do" : "What families need to do")
        } footer: {
            Text("A link can be a payment page or the form to sign.")
        }
        .listRowBackground(Palette.surface)
    }

    private var optionsSection: some View {
        Section {
            // No two players on an adult team share an email, so nothing fans out
            if !adult {
                Toggle(isOn: $perFamily) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Once per family")
                        Text("Siblings share it: checking it for one kid checks it for all of them. Leave off for things each player needs, like a fee per player.")
                            .font(.btCaption)
                            .foregroundStyle(Palette.muted)
                    }
                }
                .accessibilityIdentifier("taskPerFamily")
            }
            Toggle(isOn: $coachConfirms) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("A coach confirms it")
                    Text("It only counts as done once a coach checks it, e.g. after the payment arrives. Coaches can confirm any task either way.")
                        .font(.btCaption)
                        .foregroundStyle(Palette.muted)
                }
            }
            .accessibilityIdentifier("taskCoachConfirms")
        }
        .listRowBackground(Palette.surface)
    }

    private var whoSection: some View {
        Section {
            Picker("Who it's for", selection: $everyone) {
                Text("Everyone (\(players.count))").tag(true)
                Text("Pick players (\(picked.count))").tag(false)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("taskWho")
            if !everyone {
                ForEach(players) { player in
                    Button {
                        if picked.contains(player.id) { picked.remove(player.id) } else { picked.insert(player.id) }
                    } label: {
                        HStack {
                            Text(player.name).foregroundStyle(Palette.ink)
                            Spacer()
                            if picked.contains(player.id) { Image(systemName: "checkmark").foregroundStyle(Palette.primary) }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(picked.contains(player.id) ? .isSelected : [])
                }
            }
        } header: {
            Text("Who it's for")
        } footer: {
            if everyone { Text("Players you add to the roster later get it too.") }
        }
        .listRowBackground(Palette.surface)
    }

    private func fill() {
        guard !filled else { return }
        filled = true
        guard let task = editing?.task else { return }
        title = task.title
        details = task.details ?? ""
        link = task.link?.absoluteString ?? ""
        if let dueDate = task.dueDate, let day = FormDates.day(dueDate) {
            hasDue = true
            due = day
        }
        perFamily = task.perFamily
        coachConfirms = task.coachConfirms
    }

    private var requestBody: TaskBody {
        let trim = { (text: String) -> String? in
            let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? nil : value
        }
        return TaskBody(
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            details: trim(details),
            link: trim(link),
            dueDate: hasDue ? FormDates.iso(due) : nil,
            perFamily: adult ? false : perFamily,
            coachConfirms: coachConfirms,
            everyone: isNew ? everyone : nil,
            playerIds: isNew && !everyone ? players.map(\.id).filter(picked.contains) : nil
        )
    }

    private func save() async {
        saving = true
        defer { saving = false }
        error = nil
        let body = requestBody
        do {
            let result: TaskDetail
            if let editing {
                result = try await app.call { () async throws(APIFailure) in try await app.api.updateTask(team.id, editing.task.id, body) }
            } else {
                result = try await app.call { () async throws(APIFailure) in try await app.api.createTask(team.id, body) }
            }
            saved(result)
            dismiss()
        } catch {
            self.error = error.message
        }
    }
}
