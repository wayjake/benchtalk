import Observation
import SwiftUI

// The coach Messages tab's Announcements segment, as the web's: the team's
// announcements with how many did what was asked, and New announcement.
// A row opens its tracker (AnnouncementTrackerView).

@Observable
final class AnnouncementsModel {
    let teamId: String
    private(set) var list: AnnouncementList?
    private(set) var loadError: String?
    private(set) var loading = false
    private let app: AppModel

    init(app: AppModel, teamId: String) {
        self.app = app
        self.teamId = teamId
    }

    func load() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            list = try await app.call { () async throws(APIFailure) in try await app.api.announcements(teamId) }
            loadError = nil
        } catch {
            if list == nil { loadError = error.message }
        }
    }
}

/// The list under the segment. `compose` opens New announcement (nil when the app can't).
struct AnnouncementsSection: View {
    let model: AnnouncementsModel
    let compose: (() -> Void)?
    let open: (String) -> Void

    var body: some View {
        if let list = model.list {
            if list.announcements.isEmpty {
                empty
            } else {
                Card {
                    ForEach(Array(list.announcements.enumerated()), id: \.element.id) { index, row in
                        if index > 0 { Divider().overlay(Palette.line).padding(.leading, 20) }
                        Button {
                            open(row.id)
                        } label: {
                            AnnouncementRowView(row: row)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("announcement")
                    }
                }
            }
        } else if let error = model.loadError {
            ErrorBanner(message: error)
        } else {
            ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
        }
    }

    private var empty: some View {
        Card {
            VStack(spacing: 12) {
                Image(systemName: "megaphone")
                    .font(.system(size: 28))
                    .foregroundStyle(Palette.muted)
                Text("No announcements yet").font(.btTitle).foregroundStyle(Palette.ink)
                Text("Email every family at once, then see who opened it, who replied, and who still needs a nudge.")
                    .font(.btSmall)
                    .foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.center)
                if let compose {
                    Button("Write the first one", action: compose).buttonStyle(.btPrimary)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
    }
}

struct AnnouncementRowView: View {
    let row: AnnouncementList.Row

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(row.subject)
                    .font(.btBodyStrong)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Text(MessageFormat.listTime(row.createdAt))
                    .font(.btCaption)
                    .foregroundStyle(Palette.subtle)
            }
            HStack(spacing: 10) {
                Text(row.askLabel)
                Text(row.respondedLabel).monospacedDigit()
                if row.replied > 0 && row.ask != "reply" { Text("\(row.replied) replied").monospacedDigit() }
            }
            .font(.btSmall)
            .foregroundStyle(Palette.muted)
            if row.failed > 0 || row.bounced > 0 {
                HStack(spacing: 6) {
                    if row.failed > 0 { Chip(text: "\(row.failed) didn't send", tone: .danger, systemImage: "exclamationmark.triangle") }
                    if row.bounced > 0 { Chip(text: "\(row.bounced) bounced", tone: .danger, systemImage: "exclamationmark.triangle") }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}

// MARK: New announcement

/// The compose form, as the web's: who gets it, the subject and message, what
/// to ask for, Send a test to me, and Send behind a confirm. `sent` gets the
/// new announcement's id.
struct ComposeAnnouncementView: View {
    let teamId: String
    let sent: (String) -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var form: AnnouncementCompose?
    @State private var loadError: String?
    @State private var audience: Audience = .all
    @State private var picked: Set<String> = []
    @State private var subject = ""
    @State private var message = ""
    @State private var ask: AnnouncementAsk = "none"
    @State private var busy: Busy?
    @State private var confirming = false
    @State private var askingTerms = false
    @State private var agreedToTerms = false
    @State private var error: String?
    @State private var tested: String?
    /// A send whose answer never came: it may have gone out, so no second Send from here
    @State private var unsure = false

    enum Audience: String, CaseIterable, Identifiable {
        case all, app, email, pick
        var id: String { rawValue }
    }

    enum Busy { case test, send }

    var body: some View {
        NavigationStack {
            Group {
                if let form { content(form) } else if let loadError {
                    CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load the form", message: loadError) {
                        Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationTitle("New announcement")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(busy == .send)
                }
            }
        }
        .interactiveDismissDisabled(busy == .send || !subject.isEmpty || !message.isEmpty)
        .task { if form == nil { await load() } }
        // The confirm comes once the terms sheet is gone: an alert asked for while it closes is lost
        .sheet(isPresented: $askingTerms, onDismiss: {
            if agreedToTerms { confirming = true }
            agreedToTerms = false
        }, content: {
            TermsSheet { agreed in
                agreedToTerms = agreed
                askingTerms = false
            }
        })
    }

    private func load() async {
        do {
            form = try await app.call { () async throws(APIFailure) in try await app.api.announcementCompose(teamId) }
            loadError = nil
        } catch {
            loadError = error.message
        }
    }

    // MARK: Form

    private func content(_ form: AnnouncementCompose) -> some View {
        let chosen = selected(form)
        return Form {
            if !form.emailConfigured {
                Section { ErrorBanner(message: "Email isn't set up on this server, so announcements can't be sent.").listRowInsets(EdgeInsets()) }
            }
            if let to = form.redirectedTo {
                Section {
                    Text("Test mode (not production): every \(form.words.family)'s copy goes to \(to) instead of the \(form.words.family).")
                        .font(.btSmall)
                        .foregroundStyle(Palette.warning)
                }
            }
            if let error {
                Section { ErrorBanner(message: error).listRowInsets(EdgeInsets()) }
            }
            if unsure {
                Section {
                    Button("Close and check the list") { dismiss() }
                        .accessibilityIdentifier("checkList")
                }
            }
            if let tested {
                Section {
                    Label("Test sent to \(tested). It's how \(form.words.families) will see it.", systemImage: "checkmark.circle")
                        .font(.btSmall)
                        .foregroundStyle(Palette.success)
                        .accessibilityIdentifier("testSent")
                }
            }
            audienceSection(form, chosen: chosen)
            writing(form)
            sending(form, chosen: chosen)
        }
        .scrollDismissesKeyboard(.immediately)
        .alert("Email \(form.words.count(chosen.count))?", isPresented: $confirming) {
            Button("Cancel", role: .cancel) {}
            Button("Send") { Task { await send(form, chosen: chosen, test: false) } }
        } message: {
            Text(AnnouncementCopy.audienceNote(picked: chosen.count, everyone: form.families.count, words: form.words) ?? "")
        }
    }

    @ViewBuilder
    private func writing(_ form: AnnouncementCompose) -> some View {
        Section {
            TextField("Subject, like Picture day is Saturday", text: $subject)
                .accessibilityIdentifier("announcementSubject")
                .onChange(of: subject) { _, now in if now.count > form.limits.subject { subject = String(now.prefix(form.limits.subject)) } }
            TextField("Message", text: $message, axis: .vertical)
                .lineLimit(6...14)
                .accessibilityIdentifier("announcementBody")
                .onChange(of: message) { _, now in if now.count > form.limits.body { message = String(now.prefix(form.limits.body)) } }
        } header: {
            Text("From \(form.from)").textCase(nil)
        } footer: {
            Text("Each \(form.words.family) gets their own email. Replies come back to you here, never to the other \(form.words.families).")
        }
        Section("Ask \(form.words.families) for") {
            Picker("Ask for", selection: $ask) {
                ForEach(form.asks) { option in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(option.title)
                        Text(option.hint).font(.btCaption).foregroundStyle(Palette.muted)
                    }
                    .tag(option.value)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        }
    }

    private func sending(_ form: AnnouncementCompose, chosen: [AnnouncementCompose.Family]) -> some View {
        Section {
            Button {
                Task { await send(form, chosen: chosen, test: true) }
            } label: {
                BusyLabel(title: "Send a test to me", busy: busy == .test)
            }
            .disabled(!ready(form, chosen: chosen, test: true))
            .accessibilityIdentifier("sendTest")
            Button {
                if app.needsTerms { askingTerms = true } else { confirming = true }
            } label: {
                BusyLabel(title: busy == .send ? "Sending one email per \(form.words.family)…" : "Send to \(form.words.count(chosen.count))", busy: busy == .send)
                    .fontWeight(.semibold)
            }
            .disabled(!ready(form, chosen: chosen, test: false))
            .accessibilityIdentifier("sendAnnouncement")
        }
    }

    private func audienceSection(_ form: AnnouncementCompose, chosen: [AnnouncementCompose.Family]) -> some View {
        Section {
            Picker("To", selection: $audience) {
                ForEach(Audience.allCases) { option in
                    Text("\(label(option, form)) \(count(option, form))").tag(option)
                }
            }
            .accessibilityIdentifier("audience")
            if audience == .pick {
                ForEach(form.families) { family in
                    Button {
                        if picked.contains(family.email) { picked.remove(family.email) } else { picked.insert(family.email) }
                    } label: {
                        HStack {
                            Image(systemName: picked.contains(family.email) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(picked.contains(family.email) ? Palette.primary : Palette.subtle)
                            Text(family.label).foregroundStyle(Palette.ink)
                            Spacer()
                            if family.onApp { Chip(text: "App", tone: .success) }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("pickFamily")
                }
            }
        } header: {
            Text("To")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text(AnnouncementCopy.reach(chosen, words: form.words))
                if let note = AnnouncementCopy.audienceNote(picked: chosen.count, everyone: form.families.count, words: form.words) {
                    Text(note)
                }
            }
        }
    }

    private func label(_ audience: Audience, _ form: AnnouncementCompose) -> String {
        switch audience {
        case .all: "Everyone"
        case .app: "On the app"
        case .email: "Not on the app"
        case .pick: "Pick \(form.words.families)"
        }
    }

    private func count(_ audience: Audience, _ form: AnnouncementCompose) -> Int {
        switch audience {
        case .all: form.families.count
        case .app: form.families.filter(\.onApp).count
        case .email: form.families.filter { !$0.onApp }.count
        case .pick: picked.count
        }
    }

    private func selected(_ form: AnnouncementCompose) -> [AnnouncementCompose.Family] {
        switch audience {
        case .all: form.families
        case .app: form.families.filter(\.onApp)
        case .email: form.families.filter { !$0.onApp }
        case .pick: form.families.filter { picked.contains($0.email) }
        }
    }

    private func ready(_ form: AnnouncementCompose, chosen: [AnnouncementCompose.Family], test: Bool) -> Bool {
        let written = !subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return written && form.emailConfigured && busy == nil && (test || (!chosen.isEmpty && !unsure))
    }

    private func send(_ form: AnnouncementCompose, chosen: [AnnouncementCompose.Family], test: Bool) async {
        let draft = AnnouncementDraft(
            subject: subject.trimmingCharacters(in: .whitespacesAndNewlines),
            body: message.trimmingCharacters(in: .whitespacesAndNewlines),
            ask: ask,
            familyEmails: chosen.map(\.email)
        )
        busy = test ? .test : .send
        defer { busy = nil }
        error = nil
        tested = nil
        do {
            if test {
                tested = try await app.call { () async throws(APIFailure) in try await app.api.sendAnnouncementTest(teamId, draft) }.sentTo
            } else {
                let made = try await app.call { () async throws(APIFailure) in try await app.api.sendAnnouncement(teamId, draft) }
                dismiss()
                sent(made.id)
            }
        } catch {
            // A send that timed out or lost the connection may still have gone
            // out: never send again from here. Say so, and leave it to the list.
            if !test, Self.unclear(error) {
                unsure = true
                self.error = "We couldn't tell whether it went out. Check the Announcements list before sending again."
            } else {
                self.error = error.message
            }
        }
    }
}

extension ComposeAnnouncementView {
    /// No answer, or a gateway's: the server may have sent it all the same
    nonisolated static func unclear(_ error: APIFailure) -> Bool {
        switch error {
        case .offline, .unreadable: true
        case .server(let answer): answer.status == 502 || answer.status == 504
        }
    }
}

/// The compose form's words, as the web's (announcement-json.ts on the server)
nonisolated enum AnnouncementCopy {
    static func audienceNote(picked: Int, everyone: Int, words: FamilyWords) -> String? {
        guard picked > 0 else { return nil }
        return picked == everyone
            ? "Going to every \(words.family), so it's also posted in the team chat. Replies, by email too, show under it where everyone on the app can see them."
            : "Each \(words.family) gets it privately, in their thread with you, and their replies stay private."
    }

    static func reach(_ chosen: [AnnouncementCompose.Family], words: FamilyWords) -> String {
        guard !chosen.isEmpty else { return "No \(words.families) selected." }
        let onApp = chosen.filter(\.onApp).count
        let also = onApp > 0 ? ", and \(onApp) also in the app with a notification" : ""
        return "\(words.count(chosen.count)) by email\(also). \(words.families.capitalized) with no email on file aren't listed."
    }
}
