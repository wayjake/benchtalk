import SwiftUI

/// The fields of a channel, as the web's ChannelFields: name, what it's for,
/// who's in it, and whether only staff post.
struct ChannelFieldsSection: View {
    @Binding var name: String
    @Binding var topic: String
    @Binding var audience: String
    @Binding var staffOnlyPosts: Bool
    let audiences: [ChannelAudience]
    var nameLimit = 60
    var topicLimit = 140

    var body: some View {
        Section("Name") {
            TextField("Tournament travel, Snacks, Carpool", text: $name)
                .textInputAutocapitalization(.sentences)
                .accessibilityIdentifier("channelName")
                .onChange(of: name) { _, now in if now.count > nameLimit { name = String(now.prefix(nameLimit)) } }
        }
        .listRowBackground(Palette.surface)
        Section {
            TextField("Hotel, rides and schedule for the tournament", text: $topic, axis: .vertical)
                .lineLimit(1...3)
                .accessibilityIdentifier("channelTopic")
                .onChange(of: topic) { _, now in if now.count > topicLimit { topic = String(now.prefix(topicLimit)) } }
        } header: {
            Text("What it's for (optional)")
        }
        .listRowBackground(Palette.surface)
        Section("Who's in it") {
            ForEach(audiences) { option in
                Button {
                    audience = option.value
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: audience == option.value ? "largecircle.fill.circle" : "circle")
                            .font(.title3)
                            .foregroundStyle(audience == option.value ? Palette.primary : Palette.field)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(option.label).font(.btBodyStrong).foregroundStyle(Palette.ink)
                            Text(option.detail).font(.btSmall).foregroundStyle(Palette.muted)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(audience == option.value ? [.isButton, .isSelected] : .isButton)
                .accessibilityIdentifier("audience-\(option.value)")
            }
        }
        .listRowBackground(Palette.surface)
        Section {
            Toggle(isOn: $staffOnlyPosts) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Only staff post").font(.btBodyStrong).foregroundStyle(Palette.ink)
                    Text("Everyone else can react and reply in a thread, like announcements.").font(.btSmall).foregroundStyle(Palette.muted)
                }
            }
            .tint(Palette.primary)
            .accessibilityIdentifier("staffOnlyPosts")
        }
        .listRowBackground(Palette.surface)
    }
}

/// Staff make a channel, as the web's New channel. A channel of picked
/// people ('families' or 'private') picks them here; a private one always has
/// you in it.
struct NewChannelView: View {
    let teamId: String
    let open: (String) -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var form: ChannelForm?
    @State private var people: [PickerOption] = []
    @State private var loadError: String?
    @State private var name = ""
    @State private var topic = ""
    @State private var audience = "everyone"
    @State private var staffOnlyPosts = false
    @State private var picked: Set<String> = []
    @State private var picking = false
    @State private var creating = false
    @State private var error: String?

    private var chosen: ChannelAudience? { form?.audiences.first { $0.value == audience } }

    /// Who can be picked for this kind of channel: only families for 'families'
    private var options: [PickerOption] {
        chosen?.familiesOnly == true ? people.filter { $0.kind == .family } : people
    }

    private var pickedNow: [PickerOption] { options.filter { picked.contains($0.key) } }

    var body: some View {
        NavigationStack {
            Group {
                if let form {
                    fields(form)
                } else if let loadError {
                    CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load the form", message: loadError) {
                        Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(ScreenGround())
            .navigationTitle("New channel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { Task { await create() } }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || creating || form == nil)
                        .accessibilityIdentifier("createChannel")
                }
            }
            .sheet(isPresented: $picking) {
                PickPeopleSheet(title: "Pick people", options: options, initial: picked, confirm: "Done") { keys in
                    picked = Set(keys)
                }
            }
        }
        .task { await load() }
    }

    private func fields(_ form: ChannelForm) -> some View {
        Form {
            ChannelFieldsSection(
                name: $name, topic: $topic, audience: $audience, staffOnlyPosts: $staffOnlyPosts,
                audiences: form.audiences, nameLimit: form.limits.name, topicLimit: form.limits.topic
            )
            if let chosen, chosen.picks {
                Section {
                    ForEach(pickedNow) { option in
                        Text(option.name).font(.btBody).foregroundStyle(Palette.ink)
                    }
                    Button {
                        picking = true
                    } label: {
                        Label(pickedNow.isEmpty ? "Pick people" : "Change who's picked", systemImage: "person.badge.plus")
                    }
                    .accessibilityIdentifier("pickPeople")
                } header: {
                    Text(chosen.familiesOnly ? "Families in it" : "People in it")
                } footer: {
                    Text(chosen.familiesOnly ? "All staff are in it too." : "You're in it too. Other staff can't see it unless you pick them.")
                }
                .listRowBackground(Palette.surface)
            }
            if let error {
                Section { ErrorBanner(message: error) }.listRowBackground(Color.clear)
            }
        }
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
    }

    private func load() async {
        do {
            let loaded = try await app.call { () async throws(APIFailure) in try await app.api.channelForm(teamId) }
            let team = try await app.call { () async throws(APIFailure) in try await app.api.teamPeople(teamId) }
            people = team.people
            form = loaded
            loadError = nil
        } catch {
            loadError = error.message
        }
    }

    private func create() async {
        creating = true
        defer { creating = false }
        let keys = chosen?.picks == true ? pickedNow.map(\.key) : []
        let body = NewChannelBody(name: name, topic: topic, audience: audience, staffOnlyPosts: staffOnlyPosts, keys: keys)
        do {
            let made = try await app.call { () async throws(APIFailure) in try await app.api.createChannel(teamId, body) }
            dismiss()
            open(made.id)
        } catch {
            self.error = error.message
        }
    }
}

/// Staff change a channel's name, what it's for, who's in it and who posts,
/// from its About sheet, as the web's ChannelPanel edit form.
struct EditChannelView: View {
    let people: ConversationPeople
    let save: (PeopleChange) async -> String?
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var topic: String
    @State private var audience: String
    @State private var staffOnlyPosts: Bool
    @State private var saving = false
    @State private var error: String?

    init(people: ConversationPeople, save: @escaping (PeopleChange) async -> String?) {
        self.people = people
        self.save = save
        _name = State(initialValue: people.name ?? "")
        _topic = State(initialValue: people.topic ?? "")
        _audience = State(initialValue: people.audience ?? "everyone")
        _staffOnlyPosts = State(initialValue: people.staffOnlyPosts)
    }

    var body: some View {
        NavigationStack {
            Form {
                ChannelFieldsSection(name: $name, topic: $topic, audience: $audience, staffOnlyPosts: $staffOnlyPosts, audiences: people.audiences)
                if audience != people.audience, people.audiences.first(where: { $0.value == audience })?.picks == true {
                    Section {
                        Text("Add or remove people from the About sheet once it's saved.").font(.btSmall).foregroundStyle(Palette.muted)
                    }
                    .listRowBackground(Palette.surface)
                }
                if let error {
                    Section { ErrorBanner(message: error) }.listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .background(ScreenGround())
            .navigationTitle("Edit channel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            saving = true
                            let change = PeopleChange(action: .save, name: name, topic: topic, audience: audience, staffOnlyPosts: staffOnlyPosts)
                            error = await save(change)
                            saving = false
                            if error == nil { dismiss() }
                        }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || saving)
                    .accessibilityIdentifier("saveChannel")
                }
            }
        }
    }
}
