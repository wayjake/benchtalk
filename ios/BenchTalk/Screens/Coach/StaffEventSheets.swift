import SwiftUI

// The event page's sheets (StaffEventView): a job's form, and Remind who
// hasn't answered.

/// Which job the form is for: nil adds one.
struct JobEditor: Identifiable {
    let job: StaffEvent.Job?
    var id: String { job?.id ?? "new" }
}

/// Add or edit a job, the same fields as the web's job form.
struct JobFormSheet: View {
    let editor: JobEditor
    let adult: Bool
    let save: (JobFields) async -> String?
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var details: String
    @State private var timing: String
    @State private var mode: String
    @State private var spots: Int
    @State private var saving = false
    @State private var error: String?

    init(editor: JobEditor, adult: Bool, save: @escaping (JobFields) async -> String?) {
        self.editor = editor
        self.adult = adult
        self.save = save
        let job = editor.job
        _title = State(initialValue: job?.title ?? "")
        _details = State(initialValue: job?.details ?? "")
        _timing = State(initialValue: job?.timing.flatMap { $0 == .unknown ? nil : $0.rawValue } ?? "")
        _mode = State(initialValue: job?.mode == .assigned ? "assigned" : "volunteer")
        _spots = State(initialValue: job?.spots ?? 1)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name, like Snacks", text: $title)
                        .accessibilityIdentifier("jobTitle")
                    TextField("Details (optional)", text: $details, axis: .vertical)
                        .lineLimit(2...4)
                }
                Section {
                    Picker("When", selection: $timing) {
                        Text("Any time").tag("")
                        Text("Before").tag("before")
                        Text("During").tag("during")
                        Text("After").tag("after")
                    }
                    Picker("Who fills it", selection: $mode) {
                        Text(adult ? "Players sign up" : "Families sign up").tag("volunteer")
                        Text("Staff assign").tag("assigned")
                    }
                    Stepper(spots == 1 ? "1 person" : "\(spots) people", value: $spots, in: 1...20)
                }
                if let error {
                    Section { ErrorBanner(message: error).listRowInsets(EdgeInsets()) }
                }
            }
            .navigationTitle(editor.job == nil ? "New job" : "Edit job")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task {
                            saving = true
                            let trimmed = details.trimmingCharacters(in: .whitespacesAndNewlines)
                            error = await save(JobFields(title: title, details: trimmed.isEmpty ? nil : trimmed, timing: timing.isEmpty ? nil : timing, mode: mode, spots: spots))
                            saving = false
                            if error == nil { dismiss() }
                        }
                    } label: {
                        if saving { ProgressView() } else { Text("Save") }
                    }
                    .disabled(saving || title.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("saveJob")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Remind who hasn't answered: a message in each family's private thread
/// with you, plus a notification and/or an email, as the web's Remind page.
struct RemindSheet: View {
    let team: StaffTeam
    let route: StaffEventRoute
    let adult: Bool
    let sent: (String) -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var reminder: EventReminder?
    @State private var picked: Set<String> = []
    @State private var push = true
    @State private var email = false
    @State private var subject = ""
    @State private var message = ""
    @State private var sending = false
    @State private var confirming = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Group {
                if let reminder {
                    form(reminder)
                } else if let error {
                    CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load who's waiting", message: error) { EmptyView() }
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationTitle("Remind")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button { confirming = true } label: {
                        if sending { ProgressView() } else { Text("Send") }
                    }
                    .disabled(!canSend)
                    .accessibilityIdentifier("sendReminder")
                }
            }
        }
        .task { await load() }
        // As the web asks: one tap shouldn't message every waiting family
        .alert("Send to \(picked.count) \(picked.count == 1 ? (adult ? "player" : "family") : (adult ? "players" : "families")) now?", isPresented: $confirming) {
            Button("Send") { Task { await send() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text([push ? "a notification" : nil, email ? "an email" : nil, "a message in their thread with you"].compactMap(\.self).joined(separator: ", ").capitalizedFirst)
        }
    }

    private var canSend: Bool {
        !sending && !picked.isEmpty && (push || email)
            && !subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func form(_ reminder: EventReminder) -> some View {
        Form {
            if reminder.families.isEmpty {
                Section {
                    Text(reminder.unreachable.isEmpty
                         ? "Everyone has answered."
                         : "Nobody can be reached from here: no contact email on file for \(reminder.unreachable.joined(separator: ", ")).")
                }
            } else {
                Section {
                    let labels = reminder.families.map(\.label)
                    ForEach(reminder.families) { family in
                        familyToggle(family, sharesName: labels.filter { $0 == family.label }.count > 1)
                    }
                } header: {
                    Text("Who hasn't answered")
                } footer: {
                    if !reminder.unreachable.isEmpty {
                        Text("No contact email for \(reminder.unreachable.joined(separator: ", ")), so they can't be reached from here.")
                    }
                }
                Section {
                    Toggle("Notification in the app", isOn: $push)
                    Toggle("Email", isOn: $email).disabled(!reminder.emailConfigured)
                } header: {
                    Text("How")
                } footer: {
                    if !reminder.emailConfigured {
                        Text("Email isn't set up on this server, so only the app can be used.")
                    } else if reminder.testMode {
                        Text("Test mode (not production): every email goes to you instead.")
                    } else {
                        Text("Either way it's also a message in each \(adult ? "player" : "family")'s thread with you, so their reply comes back to you.")
                    }
                }
                Section("Message") {
                    TextField("Subject", text: $subject)
                    TextField("Message", text: $message, axis: .vertical).lineLimit(4...12)
                }
                if let error { Section { ErrorBanner(message: error).listRowInsets(EdgeInsets()) } }
            }
        }
    }

    private func familyToggle(_ family: EventReminder.Family, sharesName: Bool) -> some View {
        Toggle(isOn: Binding { picked.contains(family.key) } set: { isOn in
            if isOn { picked.insert(family.key) } else { picked.remove(family.key) }
        }) {
            VStack(alignment: .leading, spacing: 2) {
                Text(family.label).font(.btBodyStrong)
                // Two rows with one name are two contact emails: say which
                if sharesName {
                    Text(family.key).font(.btSmall).foregroundStyle(Palette.muted)
                }
                Text("Waiting on \(family.waitingNames.joined(separator: ", "))\(family.onApp ? "" : " · not on the app")")
                    .font(.btSmall).foregroundStyle(Palette.muted)
            }
        }
    }

    private func load() async {
        do {
            let loaded = try await app.call { () async throws(APIFailure) in try await app.api.eventReminder(teamId: team.id, route.type, route.id) }
            reminder = loaded
            picked = Set(loaded.families.map(\.key))
            push = loaded.families.contains { $0.onApp }
            email = loaded.emailConfigured
            subject = loaded.subject
            message = loaded.body
        } catch {
            self.error = error.message
        }
    }

    private func send() async {
        sending = true
        error = nil
        defer { sending = false }
        let body = RemindBody(subject: subject, body: message, push: push, email: email, families: Array(picked))
        do {
            let done = try await app.call { () async throws(APIFailure) in try await app.api.sendReminder(body, teamId: team.id, route.type, route.id) }
            sent(done.message)
            dismiss()
        } catch {
            self.error = error.message
        }
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
