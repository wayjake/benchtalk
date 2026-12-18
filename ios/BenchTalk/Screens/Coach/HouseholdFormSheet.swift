import SwiftUI

/// Add family (from Families, or for one player) or Edit family, on a youth team.
struct HouseholdTarget: Identifiable, Hashable {
    /// Any parent's email in the household; nil adds a family
    let email: String?
    /// A player to start a new family with
    var playerId: String?
    var id: String { email ?? "new-\(playerId ?? "")" }
}

/// The web's Edit family page: every parent or guardian of the same players,
/// each with their own email and invite, one shared Players list, each picked
/// player's guest time, and (for the owner) each one's team role. The server
/// checks everything and saves all of it or nothing. Save and invite also
/// invites everyone who hasn't had a working invite yet.
struct HouseholdFormSheet: View {
    let team: StaffTeam
    let target: HouseholdTarget
    /// Saved (what was saved) or removed (nil)
    let changed: (HouseholdSaved?) -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var form: HouseholdForm?
    @State private var loadError: String?
    @State private var guardians: [GuardianRow] = []
    @State private var picked: Set<String> = []
    @State private var guests: [String: GuestRow] = [:]
    @State private var saving: SaveKind?
    @State private var removing = false
    @State private var confirmRemove = false
    @State private var error: String?

    enum SaveKind { case save, invite }

    struct GuardianRow: Identifiable, Equatable {
        let id: UUID
        let original: HouseholdForm.Guardian?
        var name: String
        var email: String
        var phone: String
        var role: String
        var removed = false

        static func blank() -> GuardianRow { GuardianRow(id: UUID(), original: nil, name: "", email: "", phone: "", role: "parent") }
    }

    struct GuestRow: Equatable {
        var guest: Bool
        var lastDay: Date
    }

    private var busy: Bool { saving != nil || removing }
    private var live: [GuardianRow] { guardians.filter { !$0.removed } }

    /// Someone here still needs an invite, including a parent whose coach invite
    /// is being taken back (they'll need a parent invite instead)
    private var canInvite: Bool {
        live.contains { row in
            guard let original = row.original else { return true }
            return original.needsInvite || (original.staffInvitePending && row.role == "parent")
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if let form {
                    fields(form)
                } else if let loadError {
                    CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load the family", message: loadError) {
                        Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(ScreenGround())
            .navigationTitle(form?.words.title ?? (target.email == nil ? "Add family" : "Edit family"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button { Task { await save(invite: false) } } label: {
                        if saving == .save { ProgressView() } else { Text(form?.isNew == false ? "Save" : "Add") }
                    }
                    .disabled(form == nil || busy)
                    .accessibilityIdentifier("saveFamily")
                }
            }
        }
        .task { await load() }
        .confirmationDialog("Remove this family from the team?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove family", role: .destructive) { Task { await remove() } }
                .accessibilityIdentifier("confirmRemoveFamily")
            Button("Keep them", role: .cancel) {}
        } message: {
            Text(form?.words.deleteHint ?? "")
        }
    }

    private func fields(_ form: HouseholdForm) -> some View {
        ScrollViewReader { proxy in
            formFields(form)
                // Save and invite and Remove family are at the bottom: show a refusal where it's written
                .onChange(of: error) { _, now in
                    if now != nil { withAnimation { proxy.scrollTo("familyError", anchor: .top) } }
                }
        }
    }

    private func formFields(_ form: HouseholdForm) -> some View {
        Form {
            if let error {
                Section { ErrorBanner(message: error).listRowInsets(EdgeInsets()) }
                    .id("familyError")
                    .accessibilityIdentifier("familyError")
            }
            Section {
                Text(form.words.description).font(.btSmall).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))

            ForEach($guardians) { $row in
                guardianSection($row, form: form)
            }
            Section {
                Button {
                    withAnimation { guardians.append(.blank()) }
                } label: {
                    Label("Add another parent or guardian", systemImage: "plus")
                }
                .disabled(guardians.count >= 20)
                .accessibilityIdentifier("addGuardian")
            }
            .listRowBackground(Palette.surface)

            Section {
                ForEach(form.roster) { player in
                    playerRow(player)
                }
            } header: {
                Text("Players")
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    Text(form.words.playersHint)
                    if !form.related.isEmpty {
                        Text("\(form.words.related) \(form.related.map(\.name).joined(separator: ", "))")
                    }
                }
            }
            .listRowBackground(Palette.surface)

            let guestPlayers = form.roster.filter { picked.contains($0.id) }
            if !guestPlayers.isEmpty {
                Section {
                    ForEach(guestPlayers) { player in
                        guestRow(player, form: form)
                    }
                } header: {
                    Text("Guest players")
                } footer: {
                    Text("A guest is with the team for a short time. Their family sees the schedule only up to the last day, and loses the team after it.")
                }
                .listRowBackground(Palette.surface)
            }

            if canInvite {
                Section {
                    Button { Task { await save(invite: true) } } label: {
                        HStack {
                            Label(form.words.saveInvite, systemImage: "paperplane")
                            Spacer()
                            if saving == .invite { ProgressView() }
                        }
                    }
                    .disabled(busy)
                    .accessibilityIdentifier("saveInviteFamily")
                }
                .listRowBackground(Palette.surface)
            }

            if let hint = form.words.deleteHint {
                Section {
                    Button(role: .destructive) { confirmRemove = true } label: {
                        if removing { ProgressView() } else { Text("Remove family") }
                    }
                    .disabled(busy)
                    .accessibilityIdentifier("removeFamily")
                } footer: {
                    Text(hint)
                }
                .listRowBackground(Palette.surface)
            }
        }
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }

    @ViewBuilder
    private func guardianSection(_ row: Binding<GuardianRow>, form: HouseholdForm) -> some View {
        let index = guardians.firstIndex { $0.id == row.wrappedValue.id } ?? 0
        if row.wrappedValue.removed, let original = row.wrappedValue.original {
            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(original.name.isEmpty ? original.email : original.name).font(.btBodyStrong).strikethrough()
                        Text("Removed when you save").font(.btSmall).foregroundStyle(Palette.muted)
                    }
                    Spacer()
                    Button("Undo") { withAnimation { row.wrappedValue.removed = false } }
                        .accessibilityIdentifier("undoRemoveGuardian-\(index)")
                }
            }
            .listRowBackground(Palette.surface)
        } else {
            Section {
                TextField("Name", text: row.name)
                    .textInputAutocapitalization(.words)
                    .textContentType(.name)
                    .accessibilityIdentifier("guardianName-\(index)")
                TextField("Email", text: row.email)
                    .keyboardType(.emailAddress)
                    .textContentType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("guardianEmail-\(index)")
                TextField("Phone (optional)", text: row.phone)
                    .keyboardType(.phonePad)
                    .textContentType(.telephoneNumber)
                    .accessibilityIdentifier("guardianPhone-\(index)")
                if form.isOwner {
                    rolePicker(row, form: form, index: index)
                }
                if live.count > 1 || row.wrappedValue.original == nil {
                    Button("Remove", role: .destructive) {
                        withAnimation {
                            if row.wrappedValue.original == nil {
                                guardians.removeAll { $0.id == row.wrappedValue.id }
                            } else {
                                row.wrappedValue.removed = true
                            }
                        }
                    }
                    .disabled(live.count <= 1 && row.wrappedValue.original != nil)
                    .accessibilityIdentifier("removeGuardian-\(index)")
                }
            } header: {
                HStack {
                    Text(index == 0 ? "Parent or guardian" : "Another parent or guardian")
                    Spacer()
                    if let badge = row.wrappedValue.original?.badge {
                        Chip(text: badge.text, tone: Chip.Tone(named: badge.tone))
                    }
                }
            } footer: {
                if let original = row.wrappedValue.original, original.onApp {
                    Text(form.words.onAppEmail)
                }
            }
            .listRowBackground(Palette.surface)
        }
    }

    @ViewBuilder
    private func rolePicker(_ row: Binding<GuardianRow>, form: HouseholdForm, index: Int) -> some View {
        let original = row.wrappedValue.original
        let hints = original?.roleHints ?? form.newGuardianRoleHints
        VStack(alignment: .leading, spacing: 6) {
            Picker("Team role", selection: row.role) {
                ForEach(form.roles.filter { !(original?.roleLocked == true && $0.value == "parent") }) { choice in
                    Text(choice.label).tag(choice.value)
                }
            }
            .disabled(original?.roleLocked == true)
            .accessibilityIdentifier("guardianRole-\(index)")
            if let hint = hints[row.wrappedValue.role] {
                Text(hint).font(.btSmall).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func playerRow(_ player: HouseholdForm.RosterRow) -> some View {
        let on = picked.contains(player.id)
        return Button {
            if on { picked.remove(player.id) } else { picked.insert(player.id) }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(player.name).font(.btBody).foregroundStyle(Palette.ink)
                    if let label = player.guestLabel {
                        Text(label).font(.btSmall).foregroundStyle(Palette.muted)
                    }
                }
                Spacer()
                if on { Image(systemName: "checkmark").foregroundStyle(Palette.primary).fontWeight(.semibold) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("familyPlayer-\(player.name)")
    }

    @ViewBuilder
    private func guestRow(_ player: HouseholdForm.RosterRow, form: HouseholdForm) -> some View {
        let fallback = GuestRow(guest: false, lastDay: FormDates.day(form.suggestedGuestUntil) ?? .now)
        let binding = Binding(get: { guests[player.id] ?? fallback }, set: { guests[player.id] = $0 })
        let today = FormDates.day(form.today) ?? .now
        Toggle(player.name, isOn: binding.guest.animation())
            .accessibilityIdentifier("familyGuest-\(player.name)")
        if binding.wrappedValue.guest {
            DatePicker("Last day", selection: binding.lastDay, in: today..., displayedComponents: .date)
                .accessibilityIdentifier("familyGuestLastDay-\(player.name)")
        }
    }

    // MARK: Loading and saving

    private func load() async {
        loadError = nil
        do {
            let form = try await app.call { () async throws(APIFailure) in
                try await app.api.householdForm(team.id, email: target.email, playerId: target.playerId)
            }
            self.form = form
            guardians = form.guardians.isEmpty
                ? [.blank()]
                : form.guardians.map { GuardianRow(id: UUID(), original: $0, name: $0.name, email: $0.email, phone: $0.phone, role: $0.role) }
            picked = Set(form.playerIds)
            let suggested = FormDates.day(form.suggestedGuestUntil) ?? .now
            guests = Dictionary(uniqueKeysWithValues: form.roster.map { player in
                let day = FormDates.day(player.guestUntil)
                return (player.id, GuestRow(guest: day != nil, lastDay: day ?? suggested))
            })
        } catch {
            loadError = error.message
        }
    }

    private func householdBody(invite: Bool) -> FamilyHouseholdBody {
        let isOwner = form?.isOwner == true
        return FamilyHouseholdBody(
            guardians: guardians.map { row in
                FamilyHouseholdBody.Guardian(
                    originalEmail: row.original?.originalEmail,
                    name: row.name.trimmingCharacters(in: .whitespacesAndNewlines),
                    email: row.email.trimmingCharacters(in: .whitespacesAndNewlines),
                    phone: row.phone.trimmingCharacters(in: .whitespacesAndNewlines),
                    remove: row.removed,
                    // Only the owner's role counts; a role left as it was changes nothing
                    role: isOwner ? row.role : nil
                )
            },
            playerIds: (form?.roster ?? []).map(\.id).filter { picked.contains($0) },
            // Every picked player's guest choice is shown, like the web's form
            guests: (form?.roster ?? []).filter { picked.contains($0.id) }.map { player in
                let row = guests[player.id] ?? GuestRow(guest: false, lastDay: .now)
                return FamilyHouseholdBody.Guest(playerId: player.id, guest: row.guest, lastDay: row.guest ? FormDates.iso(row.lastDay) : "")
            },
            invite: invite
        )
    }

    private func save(invite: Bool) async {
        saving = invite ? .invite : .save
        defer { saving = nil }
        error = nil
        let payload = householdBody(invite: invite)
        do {
            // Save and invite emails families: never retried by itself
            let saved = try await app.call { () async throws(APIFailure) -> HouseholdSaved in try await app.api.saveHousehold(team.id, payload) }
            changed(saved)
            dismiss()
        } catch {
            self.error = error.message
        }
    }

    private func remove() async {
        guard let email = form?.guardians.first?.originalEmail else { return }
        removing = true
        defer { removing = false }
        do {
            try await app.call { () async throws(APIFailure) in try await app.api.removeHousehold(team.id, email: email) }
            changed(nil)
            dismiss()
        } catch {
            self.error = error.message
        }
    }
}

extension Chip.Tone {
    /// The server's tone names ("success", "warning", ...)
    init(named name: String) {
        self = switch name {
        case "danger": .danger
        case "success": .success
        case "primary": .primary
        case "warning": .warning
        default: .neutral
        }
    }
}
