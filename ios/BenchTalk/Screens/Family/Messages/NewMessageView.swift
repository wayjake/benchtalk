import SwiftUI

/// New message, as on the web: pick a coach for a private message, or other
/// families and staff for a group chat that only the people in it see. One
/// staff member and no name opens the private thread; the server decides.
/// Staff (`staff: true`) pick from their own team the other way round: one
/// family opens their private thread with that family.
struct NewMessageView: View {
    struct Team: Hashable, Identifiable {
        let id: String
        let name: String
    }

    let teams: [Team]
    /// Staff starting it from the coach side of one team
    let staff: Bool
    let open: (String) -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var teamId: String
    @State private var people: [PickerOption]?
    @State private var loadError: String?
    @State private var picked: [String] = []
    @State private var search = ""
    @State private var name = ""
    @State private var starting = false
    @State private var error: String?

    init(teams: [Team], staff: Bool = false, open: @escaping (String) -> Void) {
        self.teams = teams
        self.staff = staff
        self.open = open
        _teamId = State(initialValue: teams.first?.id ?? "")
    }

    private var pickedOptions: [PickerOption] {
        picked.compactMap { key in people?.first { $0.key == key } }
    }

    private var privateThread: Bool { NewMessage.opensPrivateThread(pickedOptions, name: name, staff: staff) }

    var body: some View {
        NavigationStack {
            Group {
                if let people {
                    list(people)
                } else if let loadError {
                    CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load the team", message: loadError) {
                        Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(ScreenGround())
            .navigationTitle("New message")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                if !picked.isEmpty { startBar }
            }
        }
        .task(id: teamId) { await load() }
        .interactiveDismissDisabled(starting)
    }

    private func list(_ people: [PickerOption]) -> some View {
        List {
            Section {
                if teams.count > 1 {
                    Picker("Team", selection: $teamId) {
                        ForEach(teams) { Text($0.name).tag($0.id) }
                    }
                    .accessibilityIdentifier("newMessageTeam")
                }
                Text(staff
                     ? "Pick one family for a private message, or several people for a group chat. Only the people in a group see it."
                     : "Pick a coach for a private message, or other families and staff for a group chat. Only the people in a group see it.")
                    .font(.btSmall)
                    .foregroundStyle(Palette.muted)
            }
            .listRowBackground(Palette.surface)

            let shown = NewMessage.matching(people, search)
            let staff = shown.filter { $0.kind == .staff }
            let families = shown.filter { $0.kind != .staff }
            if !staff.isEmpty {
                Section("Staff") { ForEach(staff) { row($0) } }
            }
            if !families.isEmpty {
                Section(families.contains(where: \.player) ? "Players" : "Families") { ForEach(families) { row($0) } }
            }
            if shown.isEmpty {
                Text("Nobody on the team matches “\(search)”.").font(.btSmall).foregroundStyle(Palette.muted)
            }
        }
        .scrollContentBackground(.hidden)
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search names")
    }

    private func row(_ option: PickerOption) -> some View {
        let on = picked.contains(option.key)
        return Button {
            if on { picked.removeAll { $0 == option.key } } else { picked.append(option.key) }
            error = nil
        } label: {
            HStack(spacing: 12) {
                InitialsTile(name: option.name, round: true)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(option.name).font(.btBodyStrong).foregroundStyle(Palette.ink)
                        if let role = option.role?.label { Chip(text: role, tone: .primary) }
                    }
                    if !option.detail.isEmpty || !option.onApp {
                        Text([option.detail, option.onApp ? "" : "Not on the app yet"].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.btSmall).foregroundStyle(Palette.muted)
                    }
                }
                Spacer(minLength: 8)
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(on ? Palette.primary : Palette.field)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .listRowBackground(Palette.surface)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("person")
    }

    /// Who's picked, a name for a group, and the button
    private var startBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(pickedOptions.map { $0.name.split(separator: " ").first.map(String.init) ?? $0.name }.joined(separator: ", "))
                .font(.btSmall).foregroundStyle(Palette.muted).lineLimit(2)
            if !(pickedOptions.count == 1 && pickedOptions[0].kind == (staff ? .family : .staff)) || !name.isEmpty {
                TextField("Group name (optional)", text: $name)
                    .fieldFrame()
                    .onChange(of: name) { if name.count > NewMessage.maxName { name = String(name.prefix(NewMessage.maxName)) } }
                    .accessibilityIdentifier("groupName")
            }
            if let error { ErrorBanner(message: error) }
            Button {
                Task { await start() }
            } label: {
                BusyLabel(title: privateThread ? "Message \(pickedOptions[0].name.split(separator: " ").first.map(String.init) ?? "")" : "Start group chat", busy: starting)
            }
            .buttonStyle(.btPrimary)
            .disabled(starting)
            .accessibilityIdentifier("startConversation")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.bar)
    }

    private func load() async {
        people = nil
        picked = []
        loadError = nil
        do {
            people = try await app.call { () async throws(APIFailure) in
                staff ? try await app.api.teamPeople(teamId) : try await app.api.peopleToMessage(teamId: teamId)
            }.people
        } catch {
            loadError = error.message
        }
    }

    private func start() async {
        starting = true
        defer { starting = false }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        do {
            let opened = try await app.call { () async throws(APIFailure) in
                staff
                    ? try await app.api.startTeamConversation(teamId, keys: picked, name: trimmed.isEmpty ? nil : trimmed)
                    : try await app.api.startConversation(StartBody(teamId: teamId, keys: picked, name: trimmed.isEmpty ? nil : trimmed))
            }
            dismiss()
            open(opened.id)
        } catch {
            self.error = error.message
        }
    }
}
