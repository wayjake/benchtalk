import SwiftUI

/// Remind about tasks, as the web's: the families with something still open,
/// a push and an email as picked, the subject and message, Send a test to
/// yourself, and Send (asked first). Each family gets the message in their
/// thread with you, with a card listing their open tasks.
struct RemindTasksSheet: View {
    let team: StaffTeam
    /// What the send did, for the Tasks screen to show
    let sent: (String) -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var form: RemindForm?
    @State private var loadError: String?
    @State private var picked: Set<String> = []
    @State private var push = true
    @State private var email = true
    @State private var subject = ""
    @State private var message = ""
    @State private var working: Working?
    @State private var error: String?
    @State private var tested = false
    @State private var confirmSend = false

    enum Working { case test, send }

    var body: some View {
        NavigationStack {
            Group {
                if let form {
                    fields(form)
                } else if let loadError {
                    CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load the reminder", message: loadError) {
                        Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(ScreenGround())
            .navigationTitle("Remind about tasks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button { confirmSend = true } label: {
                        if working == .send { ProgressView() } else { Text("Send") }
                    }
                    .disabled(!canSend)
                    .accessibilityIdentifier("sendReminder")
                }
            }
        }
        .task { await load() }
        .confirmationDialog(sendQuestion, isPresented: $confirmSend, titleVisibility: .visible) {
            Button("Send") { Task { await send(test: false) } }
                .accessibilityIdentifier("confirmSendReminder")
            Button("Not now", role: .cancel) {}
        } message: {
            Text("Tasks stay as they are until families tick them off.")
        }
    }

    private var selected: [RemindForm.Family] { form?.families.filter { picked.contains($0.email) } ?? [] }
    private var canSend: Bool {
        working == nil && !selected.isEmpty && (push || email)
            && !subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    private var sendQuestion: String {
        let words = form?.words ?? RemindForm.Words(family: "family", families: "families")
        return "Send to \(selected.count) \(selected.count == 1 ? words.family : words.families) now?"
    }

    @ViewBuilder
    private func fields(_ form: RemindForm) -> some View {
        if form.families.isEmpty {
            CenteredMessage(systemImage: "checkmark.circle", title: "Nothing open", message: "Nothing is still open for any \(form.words.family).") {
                EmptyView()
            }
        } else {
            Form {
                notices(form)
                whoSection(form)
                howSection(form)
                Section("Message") {
                    TextField("Subject", text: $subject)
                        .accessibilityIdentifier("reminderSubject")
                    TextField("Message", text: $message, axis: .vertical)
                        .lineLimit(4...10)
                        .accessibilityIdentifier("reminderBody")
                }
                .listRowBackground(Palette.surface)
                if form.emailConfigured {
                    Section {
                        Button {
                            Task { await send(test: true) }
                        } label: {
                            HStack {
                                Label("Send a test to me", systemImage: "envelope")
                                if working == .test { Spacer(); ProgressView() }
                            }
                        }
                        .disabled(working != nil || selected.isEmpty)
                        .accessibilityIdentifier("testReminder")
                    } footer: {
                        Text(tested ? "Test sent to your inbox. It's how \(form.words.families) will see it." : "The email one of them would get, to your own inbox.")
                    }
                    .listRowBackground(Palette.surface)
                }
            }
            .scrollContentBackground(.hidden)
        }
    }

    @ViewBuilder
    private func notices(_ form: RemindForm) -> some View {
        if let error {
            Section { ErrorBanner(message: error).listRowInsets(EdgeInsets()) }
                .accessibilityIdentifier("reminderError")
        }
        if !form.emailConfigured {
            Section { Text("Email isn't set up on this server, so only the app can be used.").font(.btSmall).foregroundStyle(Palette.muted) }
                .listRowBackground(Palette.surface)
        }
        if let redirected = form.redirectedTo {
            Section {
                Text("Test mode (not production): every \(form.words.family)'s email goes to \(redirected) instead.")
                    .font(.btSmall)
                    .foregroundStyle(Palette.warning)
            }
            .listRowBackground(Palette.warningSoft)
        }
    }

    private func whoSection(_ form: RemindForm) -> some View {
        Section {
            ForEach(form.families) { family in
                Button {
                    if picked.contains(family.email) { picked.remove(family.email) } else { picked.insert(family.email) }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: picked.contains(family.email) ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 22))
                            .foregroundStyle(picked.contains(family.email) ? Palette.primary : Palette.field)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(family.label).font(.btBody).foregroundStyle(Palette.ink)
                            Text(family.summary).font(.btCaption).foregroundStyle(Palette.muted)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(picked.contains(family.email) ? .isSelected : [])
                .accessibilityIdentifier("remind-\(family.label)")
            }
        } header: {
            HStack {
                Text("Who")
                Spacer()
                Button(picked.count == form.families.count ? "Clear all" : "Select all") {
                    picked = picked.count == form.families.count ? [] : Set(form.families.map(\.email))
                }
                .font(.btCaption)
                .textCase(nil)
            }
        }
        .listRowBackground(Palette.surface)
    }

    private func howSection(_ form: RemindForm) -> some View {
        Section {
            Toggle(isOn: $push) {
                Label("A notification in the app (\(selected.filter(\.onApp).count))", systemImage: "bell")
            }
            .accessibilityIdentifier("reminderPush")
            Toggle(isOn: $email) {
                Label("An email (\(selected.count))", systemImage: "envelope")
            }
            .disabled(!form.emailConfigured)
            .accessibilityIdentifier("reminderEmail")
        } header: {
            Text("How")
        } footer: {
            Text(form.hint + (email && form.emailConfigured ? " Emails come from \(form.from), with the same list and a link to their to do page." : ""))
        }
        .listRowBackground(Palette.surface)
    }

    private func load() async {
        do {
            let loaded = try await app.call { () async throws(APIFailure) in try await app.api.remindForm(team.id) }
            if form == nil {
                picked = Set(loaded.families.map(\.email))
                push = loaded.families.contains(where: \.onApp)
                email = loaded.emailConfigured
                subject = loaded.defaults.subject
                message = loaded.defaults.body
            }
            form = loaded
            loadError = nil
        } catch {
            if form == nil { loadError = error.message } else { self.error = error.message }
        }
    }

    /// Messages, pushes and emails families: never retried by itself
    private func send(test: Bool) async {
        working = test ? .test : .send
        defer { working = nil }
        error = nil
        tested = false
        let body = TaskRemindBody(subject: subject, body: message, push: push, email: email, families: selected.map(\.email), test: test)
        do {
            let result = try await app.call { () async throws(APIFailure) in try await app.api.remindTasks(team.id, body) }
            if test {
                tested = true
            } else {
                sent(result.message ?? "Sent.")
                dismiss()
            }
        } catch {
            self.error = error.message
        }
    }
}
