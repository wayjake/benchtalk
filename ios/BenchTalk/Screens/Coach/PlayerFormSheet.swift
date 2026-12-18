import PhotosUI
import SwiftUI

/// Which player form to open: Add player (nil) or a player's own.
struct PlayerFormTarget: Identifiable, Hashable {
    let playerId: String?
    var id: String { playerId ?? "new" }
}

/// Add player, or edit one: the same fields and rules as the web's forms. The
/// form loads its GET first (the format's positions, the guest's suggested last
/// day, an adult player's contacts), and the server checks what's saved: a
/// refusal comes back in the web's words. Editing also has End guest access now
/// and Remove from team.
struct PlayerFormSheet: View {
    let team: StaffTeam
    let target: PlayerFormTarget
    /// Something changed on the roster: the saved player (nil after End guest or Remove)
    let changed: (PlayerSaved?) -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var form: PlayerForm?
    @State private var loadError: String?
    @State private var name = ""
    @State private var jersey = ""
    @State private var notes = ""
    @State private var positions: Set<String> = []
    @State private var guest = false
    @State private var lastDay = Date.now
    @State private var contacts = PlayerContacts.empty
    @State private var photo: PhotoChange = .keep
    @State private var picked: PhotosPickerItem?
    @State private var uploading = false
    @State private var saving = false
    @State private var working = false
    @State private var confirmRemove = false
    @State private var error: String?

    private var editing: Bool { target.playerId != nil }
    private var busy: Bool { saving || working || uploading }

    var body: some View {
        NavigationStack {
            Group {
                if let form {
                    fields(form)
                } else if let loadError {
                    CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load the player", message: loadError) {
                        Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(ScreenGround())
            .navigationTitle(editing ? (form?.player?.name ?? "Player") : "Add player")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button { Task { await save() } } label: {
                        if saving { ProgressView() } else { Text(editing ? "Save" : "Add") }
                    }
                    .disabled(form == nil || busy || FormDates.text(name) == nil)
                    .accessibilityIdentifier("savePlayer")
                }
            }
        }
        .task { await load() }
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task { await upload(item) }
        }
        .confirmationDialog(
            "Remove \(form?.player?.name ?? "this player") from the team?",
            isPresented: $confirmRemove,
            titleVisibility: .visible
        ) {
            Button("Remove from team", role: .destructive) { Task { await remove() } }
                .accessibilityIdentifier("confirmRemovePlayer")
            Button("Keep them", role: .cancel) {}
        } message: {
            Text("Their family's link to the team, RSVPs, task checks and job spots go with them.")
        }
    }

    private func fields(_ form: PlayerForm) -> some View {
        Form {
            if let error {
                Section { ErrorBanner(message: error).listRowInsets(EdgeInsets()) }
                    .accessibilityIdentifier("playerError")
            }
            photoSection
            Section {
                TextField("Name, like Alex Johnson", text: $name)
                    .textInputAutocapitalization(.words)
                    .textContentType(.name)
                    .accessibilityIdentifier("playerName")
                LabeledContent("Jersey number") {
                    TextField("Optional", text: $jersey)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .onChange(of: jersey) { _, now in
                            let digits = String(now.filter(\.isNumber).prefix(2))
                            if digits != now { jersey = digits }
                        }
                        .accessibilityIdentifier("playerJersey")
                }
            }
            .listRowBackground(Palette.surface)

            if form.adult { contactSections }

            guestSection(form)

            Section {
                TextField("Fast runner, good at defense", text: $notes, axis: .vertical)
                    .lineLimit(2...5)
                    .accessibilityIdentifier("playerNotes")
            } header: {
                Text("Notes (optional)")
            } footer: {
                Text(form.words.notes)
            }
            .listRowBackground(Palette.surface)

            ForEach(Array(form.positionGroups.enumerated()), id: \.element.id) { index, group in
                Section {
                    ForEach(group.positions) { position in
                        positionRow(position)
                    }
                } header: {
                    if index == 0 {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Preferred positions (optional)")
                            Text(group.label)
                        }
                    } else {
                        Text(group.label)
                    }
                } footer: {
                    if index == form.positionGroups.count - 1 { Text(form.words.positions) }
                }
                .listRowBackground(Palette.surface)
            }

            if editing {
                Section {
                    Button(role: .destructive) { confirmRemove = true } label: {
                        if working { ProgressView() } else { Text("Remove from team") }
                    }
                    .disabled(busy)
                    .accessibilityIdentifier("removePlayer")
                }
                .listRowBackground(Palette.surface)
            }
        }
        .scrollContentBackground(.hidden)
        // The number pad has no return key: a scroll puts it away
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: Sections

    private var shownPhoto: URL? {
        switch photo {
        case .keep: form?.player?.photoUrl
        case .remove: nil
        case .set(let url): url
        }
    }

    private var photoSection: some View {
        Section {
            HStack(spacing: 16) {
                PlayerAvatar(name: name, photo: shownPhoto, size: 64)
                    .overlay {
                        if uploading { ProgressView().frame(width: 64, height: 64).background(.ultraThinMaterial, in: .circle) }
                    }
                VStack(alignment: .leading, spacing: 8) {
                    PhotosPicker(selection: $picked, matching: .images) {
                        Text(shownPhoto == nil ? "Add photo" : "Change photo")
                    }
                    .disabled(busy)
                    .accessibilityIdentifier("choosePlayerPhoto")
                    if shownPhoto != nil {
                        Button("Remove photo", role: .destructive) { photo = .remove }
                            .disabled(busy)
                            .accessibilityIdentifier("removePlayerPhoto")
                    }
                }
                .buttonStyle(.borderless)
            }
            .padding(.vertical, 4)
        } header: {
            Text("Photo (optional)")
        }
        .listRowBackground(Palette.surface)
    }

    @ViewBuilder
    private var contactSections: some View {
        Section {
            TextField("Email", text: $contacts.email)
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("playerEmail")
            TextField("Phone", text: $contacts.phone)
                .keyboardType(.phonePad)
                .textContentType(.telephoneNumber)
        } header: {
            Text("The player's own contact")
        } footer: {
            Text("They sign in with this email to get the team's schedule and messages.")
        }
        .listRowBackground(Palette.surface)
        Section("Emergency contact (optional)") {
            TextField("Name", text: $contacts.emergencyName)
                .textContentType(.name)
            TextField("Phone", text: $contacts.emergencyPhone)
                .keyboardType(.phonePad)
            TextField("Email", text: $contacts.emergencyEmail)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
        .listRowBackground(Palette.surface)
    }

    private func guestSection(_ form: PlayerForm) -> some View {
        Section {
            if let archived = form.words.archived {
                Text(archived)
                    .font(.btSmall)
                    .foregroundStyle(Palette.primaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("archivedGuestNote")
            }
            Toggle("Guest player", isOn: $guest.animation())
                .accessibilityIdentifier("playerGuest")
            if guest {
                DatePicker("Last day", selection: $lastDay, in: lastDayRange(form)..., displayedComponents: .date)
                    .accessibilityIdentifier("playerLastDay")
            }
            if form.player?.guestStatus == .guest, let note = form.words.endGuest {
                VStack(alignment: .leading, spacing: 4) {
                    Button("End guest access now") { Task { await endGuest() } }
                        .disabled(busy)
                        .accessibilityIdentifier("endGuest")
                    Text(note).font(.btSmall).foregroundStyle(Palette.muted)
                }
            }
        } footer: {
            Text(guest ? "\(form.words.guest) \(form.words.lastDay)" : form.words.guest)
        }
        .listRowBackground(Palette.surface)
    }

    private func positionRow(_ position: PlayerForm.Position) -> some View {
        let on = positions.contains(position.abbreviation)
        return Button {
            if on { positions.remove(position.abbreviation) } else { positions.insert(position.abbreviation) }
        } label: {
            HStack {
                Text(position.abbreviation).font(.btBodyStrong).foregroundStyle(Palette.ink).frame(minWidth: 44, alignment: .leading)
                Text(position.name).foregroundStyle(Palette.muted)
                Spacer()
                if on { Image(systemName: "checkmark").foregroundStyle(Palette.primary).font(.body.weight(.semibold)) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("position-\(position.abbreviation)")
    }

    /// Today or later; a past guest's own last day can stay as it was
    private func lastDayRange(_ form: PlayerForm) -> Date {
        let today = FormDates.day(form.today) ?? .now
        guard let current = FormDates.day(form.player?.guestUntil) else { return today }
        return min(today, current)
    }

    // MARK: Loading and saving

    private func fill(_ loaded: PlayerForm) {
        let player = loaded.player
        name = player?.name ?? ""
        jersey = player?.jerseyNumber.map(String.init) ?? ""
        notes = player?.description ?? ""
        positions = Set(player?.positions ?? [])
        guest = player?.guestUntil != nil
        lastDay = FormDates.day(player?.guestUntil ?? loaded.suggestedGuestUntil) ?? .now
        contacts = player?.contacts ?? .empty
        photo = .keep
        form = loaded
        loadError = nil
    }

    private func load() async {
        do {
            let loaded = try await app.call { () async throws(APIFailure) in
                if let playerId = target.playerId {
                    try await app.api.playerForm(team.id, playerId)
                } else {
                    try await app.api.newPlayerForm(team.id)
                }
            }
            fill(loaded)
        } catch {
            loadError = error.message
        }
    }

    /// The picked photo, squared and sent to the file host; saved with the player.
    private func upload(_ item: PhotosPickerItem) async {
        uploading = true
        error = nil
        defer {
            uploading = false
            picked = nil
        }
        let part: PreparedMedia.Part
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else { throw PlayerPhoto.Failure.unreadable }
            part = try PlayerPhoto.prepare(data)
        } catch {
            self.error = "That photo couldn't be read. Try another one."
            return
        }
        do {
            let url = try await app.call { () async throws(APIFailure) -> URL in
                let target = try await app.api.playerPhotoTarget(team.id, file: UploadFile(name: part.name, size: part.size, type: part.type))
                let boundary = "BenchTalk-\(UUID().uuidString)"
                guard let body = try? MultipartFile.write(part, field: target.field, boundary: boundary) else { throw APIFailure.unreadable }
                defer { try? FileManager.default.removeItem(at: body) }
                let answer = try await app.api.upload(body, to: target, boundary: boundary) { _ in }
                guard let file = try? JSONDecoder().decode(UploadedFile.self, from: answer) else { throw APIFailure.unreadable }
                return file.ufsUrl
            }
            photo = .set(url)
        } catch {
            self.error = error.message
        }
        try? FileManager.default.removeItem(at: part.file.deletingLastPathComponent())
    }

    private func playerBody(_ form: PlayerForm) -> PlayerBody {
        PlayerBody(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            jerseyNumber: Int(jersey),
            description: FormDates.text(notes),
            // In the format's order, as the web saves them
            positions: form.positionGroups.flatMap(\.positions).map(\.abbreviation).filter { positions.contains($0) },
            guestUntil: guest ? FormDates.iso(lastDay) : nil,
            photo: photo,
            contacts: form.adult ? trimmed(contacts) : nil
        )
    }

    private func trimmed(_ given: PlayerContacts) -> PlayerContacts {
        let tidy = { (value: String) in value.trimmingCharacters(in: .whitespacesAndNewlines) }
        return PlayerContacts(
            email: tidy(given.email), phone: tidy(given.phone), emergencyName: tidy(given.emergencyName),
            emergencyPhone: tidy(given.emergencyPhone), emergencyEmail: tidy(given.emergencyEmail)
        )
    }

    private func save() async {
        guard let form else { return }
        saving = true
        error = nil
        defer { saving = false }
        let body = playerBody(form)
        do {
            let saved = try await app.call { () async throws(APIFailure) -> PlayerSaved in
                if let playerId = target.playerId {
                    try await app.api.savePlayer(team.id, playerId, body)
                } else {
                    try await app.api.addPlayer(team.id, body)
                }
            }
            changed(saved)
            dismiss()
        } catch {
            self.error = error.message
        }
    }

    private func endGuest() async {
        guard let playerId = target.playerId else { return }
        working = true
        error = nil
        defer { working = false }
        do {
            let now = try await app.call { () async throws(APIFailure) in try await app.api.endGuest(team.id, playerId) }
            // Only the guest fields change; anything else typed stays
            guest = now.player?.guestUntil != nil
            lastDay = FormDates.day(now.player?.guestUntil) ?? lastDay
            form = now
            changed(nil)
        } catch {
            self.error = error.message
        }
    }

    private func remove() async {
        guard let playerId = target.playerId else { return }
        working = true
        error = nil
        defer { working = false }
        do {
            try await app.call { () async throws(APIFailure) in try await app.api.removePlayer(team.id, playerId) }
            changed(nil)
            dismiss()
        } catch {
            self.error = error.message
        }
    }
}
