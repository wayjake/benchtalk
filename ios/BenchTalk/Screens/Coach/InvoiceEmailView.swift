import SwiftUI

/// The invoice or receipt email in the team's own words, as on the web's
/// Invoices page: the subject and message, Insert for the details filled in
/// for each family, Back to the default, and a preview of it as it would go
/// out, made by the server from the words not saved yet.
struct InvoiceEmailView: View {
    let team: StaffTeam
    let email: TeamEmail
    let editor: EmailEditor
    /// The page as it is after a save
    let saved: (InvoicesPage) -> Void
    @Environment(AppModel.self) private var app
    @State private var subject = ""
    @State private var message = ""
    @State private var stored: (subject: String, body: String) = ("", "")
    @State private var selection: TextSelection?
    @FocusState private var focus: Field?
    @State private var lastField: Field = .message
    @State private var family: String?
    @State private var preview: EmailPreview?
    @State private var previewError: String?
    @State private var saving = false
    @State private var error: String?
    @State private var savedNote = false
    @State private var started = false

    enum Field { case subject, message }

    private var dirty: Bool { subject != stored.subject || message != stored.body }
    private var isDefault: Bool { subject == editor.defaultSubject && message == editor.defaultBody }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(editor.intro)
                    .font(.btSmall)
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                fields
                insert
                previewCard
            }
            .padding(16)
        }
        .background(ScreenGround())
        .navigationTitle(email.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            KeyboardDone()
            // Always there (a toolbar that changes while typing drops keystrokes), off while it's the default
            ToolbarItem(placement: .secondaryAction) {
                Button("Back to the default", systemImage: "arrow.counterclockwise") {
                    subject = editor.defaultSubject
                    message = editor.defaultBody
                }
                .disabled(isDefault)
                .accessibilityIdentifier("emailDefault")
            }
        }
        .safeAreaInset(edge: .bottom) { saveBar }
        .onAppear(perform: start)
        .onChange(of: focus) { _, field in if let field { lastField = field } }
        .task(id: "\(subject)\u{1}\(message)\u{1}\(family ?? "")") { await refreshPreview() }
    }

    // MARK: Writing it

    private var fields: some View {
        Card {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Subject").font(.btLabel).foregroundStyle(Palette.ink)
                    TextField("Subject", text: $subject)
                        .focused($focus, equals: .subject)
                        .modifier(FieldFrame(focused: focus == .subject))
                        .accessibilityIdentifier("emailSubject")
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Message").font(.btLabel).foregroundStyle(Palette.ink)
                    TextEditor(text: $message, selection: $selection)
                        .focused($focus, equals: .message)
                        .font(.btBody)
                        .foregroundStyle(Palette.ink)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 240)
                        .padding(8)
                        .background(Palette.surface, in: .rect(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(focus == .message ? Palette.primary : Palette.field, lineWidth: focus == .message ? 2 : 1))
                        .accessibilityIdentifier("emailBody")
                }
            }
            .padding(16)
        }
    }

    private var insert: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Insert").font(.btLabel).foregroundStyle(Palette.ink).padding(.horizontal, 4)
            FlowRow(spacing: 8) {
                ForEach(editor.placeholders) { placeholder in
                    Button(placeholder.label) { put(placeholder.token) }
                        .buttonStyle(PillButtonStyle())
                        .accessibilityHint(placeholder.hint)
                        .accessibilityIdentifier("insert-\(placeholder.key)")
                }
            }
            Text(editor.insertHint)
                .font(.btCaption)
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }

    /// Puts a placeholder where the cursor was in the message, or at the end of the subject when that was the last field typed in
    private func put(_ token: String) {
        if lastField == .subject {
            subject += token
        } else {
            message = Self.inserting(token, into: message, at: &selection)
        }
    }

    static func inserting(_ token: String, into text: String, at selection: inout TextSelection?) -> String {
        var text = text
        if case let .selection(range)? = selection?.indices,
           range.lowerBound >= text.startIndex, range.upperBound <= text.endIndex {
            let start = text.distance(from: text.startIndex, to: range.lowerBound)
            text.replaceSubrange(range, with: token)
            selection = TextSelection(insertionPoint: text.index(text.startIndex, offsetBy: start + token.count))
        } else {
            text += token
            selection = TextSelection(insertionPoint: text.endIndex)
        }
        return text
    }

    // MARK: Preview

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeading(title: "Preview", count: nil)
                Spacer()
                if editor.previewFor.count > 1 {
                    Picker("Preview for", selection: $family) {
                        ForEach(editor.previewFor) { option in Text(option.name).tag(Optional(option.key)) }
                    }
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("previewFor")
                }
            }
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    if let preview {
                        PreviewHeader(label: "For", value: preview.forWhom)
                        PreviewHeader(label: "To", value: preview.to)
                        PreviewHeader(label: "Subject", value: preview.subject, strong: true)
                        Divider()
                        Text(preview.text)
                            .font(.btSmall)
                            .foregroundStyle(Palette.ink)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("emailPreview")
                    } else if let previewError {
                        Text(previewError).font(.btSmall).foregroundStyle(Palette.danger)
                    } else {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func refreshPreview() async {
        guard started else { return }
        // Wait for a pause in typing
        try? await Task.sleep(for: .milliseconds(preview == nil ? 0 : 500))
        if Task.isCancelled { return }
        let action = InvoiceAction.preview(email, subject: subject, body: message, family: family)
        do {
            let made = try await app.call { () async throws(APIFailure) in try await app.api.previewEmail(team.id, action) }
            if Task.isCancelled { return }
            preview = made.preview
            previewError = nil
        } catch {
            if !Task.isCancelled { previewError = error.message }
        }
    }

    // MARK: Saving

    private var saveBar: some View {
        VStack(spacing: 8) {
            if let error { ErrorBanner(message: error) }
            Text(dirty ? (email == .invoice ? "Not saved yet. Invoices go out with the saved email." : "Not saved yet.") : savedNote ? "Saved" : " ")
                .font(.btCaption)
                .foregroundStyle(Palette.muted)
            Button { Task { await save() } } label: { BusyLabel(title: "Save email", busy: saving) }
                .buttonStyle(.btPrimary)
                .disabled(!dirty || saving)
                .accessibilityIdentifier("saveEmail")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.bar)
    }

    private func start() {
        guard !started else { return }
        subject = editor.subject
        message = editor.body
        stored = (editor.subject, editor.body)
        family = editor.previewFor.first?.key
        started = true
    }

    private func save() async {
        saving = true
        defer { saving = false }
        let action = InvoiceAction.save(email, subject: subject, body: message)
        do {
            let done = try await app.call { () async throws(APIFailure) in try await app.api.invoicesAction(team.id, action) }
            let now = email == .invoice ? done.page.invoiceEmail : done.page.receiptEmail
            // The server tidies it (and puts the default back for an empty one)
            subject = now.subject
            message = now.body
            stored = (now.subject, now.body)
            error = nil
            savedNote = true
            saved(done.page)
        } catch {
            self.error = error.message
        }
    }
}

private struct PreviewHeader: View {
    let label: String
    let value: String
    var strong = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label).font(.btCaption).foregroundStyle(Palette.muted).frame(width: 56, alignment: .leading)
            Text(value).font(strong ? .btLabel : .btSmall).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
        }
    }
}
