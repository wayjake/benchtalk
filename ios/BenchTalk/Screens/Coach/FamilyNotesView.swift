import SwiftUI

/// Coaches' private notes on one family, as the web's FamilyNotes: any staff
/// member reads and adds them, and deletes their own. Families never see
/// them. Opened from a private thread (FamilyNotesSheet) and from a family's
/// card on an announcement's tracker. Notes are kept under the family's email.
struct FamilyNotesView: View {
    let teamId: String
    let family: String
    /// Called with the new count after adding or deleting, for a badge
    var changed: (Int) -> Void = { _ in }
    @Environment(AppModel.self) private var app
    @State private var notes: FamilyNotes?
    @State private var draft = ""
    @State private var error: String?
    @State private var adding = false
    @State private var deleting: String?
    @FocusState private var typing: Bool

    var body: some View {
        List {
            Section {
                TextField(notes?.words.placeholder ?? "Prefers texts, works nights…", text: $draft, axis: .vertical)
                    .lineLimit(2...6)
                    .focused($typing)
                    .accessibilityLabel("Add a note")
                    .accessibilityIdentifier("noteDraft")
                Button {
                    Task { await add() }
                } label: {
                    BusyLabel(title: "Add note", busy: adding)
                }
                .disabled(adding || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || notes == nil)
                .accessibilityIdentifier("addNote")
            } footer: {
                Text("Only the team's staff see these.")
            }
            if let error {
                Section { ErrorBanner(message: error).listRowInsets(EdgeInsets()) }
            }
            if let notes {
                if notes.notes.isEmpty {
                    Section {
                        Text(notes.words.empty).font(.btSmall).foregroundStyle(Palette.muted)
                    }
                } else {
                    Section {
                        ForEach(notes.notes) { note in
                            row(note)
                        }
                    }
                }
            } else {
                Section { ProgressView().frame(maxWidth: .infinity) }
            }
        }
        .navigationTitle("Notes")
        .navigationSubtitle("Coaches only")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
    }

    private func row(_ note: FamilyNotes.Note) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(note.body)
                .font(.btBody)
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(note.authorName) · \(MessageFormat.messageTime(note.createdAt))")
                .font(.btCaption)
                .foregroundStyle(Palette.muted)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("familyNote")
        .swipeActions(edge: .trailing) {
            if note.mine {
                Button(role: .destructive) {
                    Task { await delete(note) }
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
        }
        .contextMenu {
            if note.mine {
                Button(role: .destructive) {
                    Task { await delete(note) }
                } label: {
                    Label("Delete note", systemImage: "trash")
                }
                .accessibilityIdentifier("deleteNote")
            }
        }
        .opacity(deleting == note.id ? 0.4 : 1)
    }

    private func load() async {
        do {
            notes = try await app.call { () async throws(APIFailure) -> FamilyNotes in
                try await app.api.familyNotes(teamId, family: family)
            }
            error = nil
        } catch {
            self.error = error.message
        }
    }

    private func add() async {
        let body = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        adding = true
        defer { adding = false }
        do {
            let updated = try await app.call { () async throws(APIFailure) -> FamilyNotes in
                try await app.api.addFamilyNote(teamId, NewFamilyNote(family: family, body: String(body.prefix(notes?.max ?? 2000))))
            }
            notes = updated
            draft = ""
            typing = false
            error = nil
            changed(updated.notes.count)
        } catch {
            self.error = error.message
        }
    }

    private func delete(_ note: FamilyNotes.Note) async {
        deleting = note.id
        defer { deleting = nil }
        do {
            let updated = try await app.call { () async throws(APIFailure) -> FamilyNotes in
                try await app.api.deleteFamilyNote(teamId, note.id, family: family)
            }
            notes = updated
            error = nil
            changed(updated.notes.count)
        } catch {
            self.error = error.message
        }
    }
}

/// The notes in a sheet of their own, from a private thread's toolbar.
struct FamilyNotesSheet: View {
    let teamId: String
    let family: String
    var changed: (Int) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            FamilyNotesView(teamId: teamId, family: family, changed: changed)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }.accessibilityIdentifier("notesDone")
                    }
                }
        }
        .presentationDetents([.medium, .large])
    }
}
