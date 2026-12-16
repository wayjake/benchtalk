import SwiftUI

/// Who's in a group chat or channel, from the thread's top bar, as the web's
/// GroupPanel and ChannelPanel show a family. A group's organizer renames it
/// and adds or removes people; anyone can leave. A channel shows what it's for
/// and who's in it; someone picked into it can leave. Staff also edit it, pick
/// who's in it and archive it, as the web's ChannelPanel (`canManage`).
struct PeopleSheet: View {
    let conversationId: String
    /// Called after a change, so the thread's title catches up
    let changed: () -> Void
    /// Called once you've left: the thread closes
    let left: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var people: ConversationPeople?
    @State private var loadError: String?
    @State private var error: String?
    @State private var busy = false
    @State private var renaming = false
    @State private var newName = ""
    @State private var adding = false
    @State private var removing: GroupMember?
    @State private var leaving = false
    @State private var editing = false
    @State private var archiving = false

    var body: some View {
        NavigationStack {
            Group {
                if let people {
                    content(people)
                } else if let loadError {
                    CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load who's here", message: loadError) {
                        Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(ScreenGround())
            .navigationTitle(people?.kind == .channel ? "About this channel" : "Group")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .task { await load() }
        .sheet(isPresented: $adding) {
            if let people {
                PickPeopleSheet(title: "Add people", options: people.addable, initial: [], confirm: "Add") { keys in
                    await change(PeopleChange(action: .add, keys: keys))
                }
            }
        }
        .sheet(isPresented: $editing) {
            if let people {
                EditChannelView(people: people) { edit in await change(edit) }
            }
        }
        .alert("Archive this channel?", isPresented: $archiving) {
            Button("Archive", role: .destructive) { Task { await change(PeopleChange(action: .archive)) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Nobody can post, and it leaves everyone's list. Staff who could read it find it under Archived and can bring it back.")
        }
        .alert("Rename the group", isPresented: $renaming) {
            TextField("No name: shows who's in it", text: $newName)
            Button("Save") { Task { await change(PeopleChange(action: .rename, name: newName)) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Everyone in it sees the new name.")
        }
        .alert("Remove \(removing?.name ?? "them")?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { member in
            Button("Remove", role: .destructive) { Task { await change(PeopleChange(action: .remove, memberId: member.id)) } }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("They won't see this conversation anymore.")
        }
        .alert(people?.kind == .channel ? "Leave this channel?" : "Leave this group?", isPresented: $leaving) {
            Button("Leave", role: .destructive) { Task { await change(PeopleChange(action: .leave)) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You won't see its messages anymore unless someone adds you back.")
        }
    }

    private func content(_ people: ConversationPeople) -> some View {
        List {
            if people.kind == .channel {
                Section { ChannelAboutHeader(people: people) }.listRowBackground(Palette.surface)
            } else {
                Section("Group name") {
                    HStack {
                        Text(people.name ?? "No name yet")
                            .font(people.name == nil ? .btBody : .btBodyStrong)
                            .foregroundStyle(people.name == nil ? Palette.muted : Palette.ink)
                            .accessibilityIdentifier("groupNameShown")
                        Spacer()
                        if people.canManage {
                            Button(people.name == nil ? "Name it" : "Rename") {
                                newName = people.name ?? ""
                                renaming = true
                            }
                            .buttonStyle(.btQuiet)
                            .fixedSize()
                            .accessibilityIdentifier("renameGroup")
                        }
                    }
                }
                .listRowBackground(Palette.surface)
            }

            if !people.members.isEmpty {
                Section {
                    ForEach(people.members) { member in
                        memberRow(member, manage: people.canManage && !member.you && !people.archived)
                    }
                } header: {
                    Text("\(people.members.count) \(people.members.count == 1 ? "person" : "people")")
                } footer: {
                    if people.kind == .group, !people.canManage, let organizer = people.organizer {
                        Text("\(organizer.name) organizes this group: they can rename it and add or remove people.")
                    }
                }
                .listRowBackground(Palette.surface)
            }

            if let error {
                Section { ErrorBanner(message: error) }.listRowBackground(Color.clear)
            }

            actions(people)
        }
        .scrollContentBackground(.hidden)
    }

    private func actions(_ people: ConversationPeople) -> some View {
        Section {
            if people.canManage, !people.addable.isEmpty {
                Button {
                    adding = true
                } label: {
                    Label("Add people", systemImage: "person.badge.plus")
                }
                .accessibilityIdentifier("addPeople")
            }
            if people.kind == .channel, people.canManage {
                ChannelManageButtons(archived: people.archived, edit: { editing = true }, archive: { archiving = true }, unarchive: {
                    Task { await change(PeopleChange(action: .unarchive)) }
                })
            }
            if people.canLeave {
                Button(role: .destructive) {
                    leaving = true
                } label: {
                    Label(people.kind == .channel ? "Leave channel" : "Leave group", systemImage: "rectangle.portrait.and.arrow.right")
                }
                .accessibilityIdentifier("leaveConversation")
            }
        }
        .listRowBackground(Palette.surface)
        .disabled(busy)
    }

    private func memberRow(_ member: GroupMember, manage: Bool) -> some View {
        HStack(spacing: 12) {
            InitialsTile(name: member.name, round: true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(member.you ? "\(member.name) (you)" : member.name).font(.btBodyStrong).foregroundStyle(Palette.ink).lineLimit(1)
                    if let role = member.role?.label { Chip(text: role, tone: .primary) }
                }
                let detail = [member.detail, member.organizer ? "Organizer" : "", member.pending ? "Not on the app yet" : ""]
                    .filter { !$0.isEmpty }.joined(separator: " · ")
                if !detail.isEmpty { Text(detail).font(.btSmall).foregroundStyle(Palette.muted).lineLimit(1) }
            }
            Spacer(minLength: 8)
            if manage {
                Button {
                    removing = member
                } label: {
                    Image(systemName: "xmark.circle").font(.title3).foregroundStyle(Palette.muted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove \(member.name)")
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func load() async {
        do {
            people = try await app.call { () async throws(APIFailure) in try await app.api.conversationPeople(conversationId) }
            loadError = nil
        } catch {
            loadError = error.message
        }
    }

    /// The error, if it didn't work (shown here too)
    @discardableResult
    private func change(_ change: PeopleChange) async -> String? {
        busy = true
        defer { busy = false }
        do {
            let answer = try await app.call { () async throws(APIFailure) in try await app.api.changePeople(conversationId, change) }
            error = nil
            if answer.left {
                dismiss()
                left()
            } else {
                people = answer
                changed()
            }
            return nil
        } catch {
            // The edit sheet shows its own error; don't leave it here too
            if !editing { self.error = error.message }
            return error.message
        }
    }
}

/// What a channel is for and who sees it, at the top of its About sheet.
private struct ChannelAboutHeader: View {
    let people: ConversationPeople

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("# \(people.name ?? "channel")").font(.btTitle).foregroundStyle(Palette.ink)
            if let topic = people.topic, !topic.isEmpty { Text(topic).font(.btBody).foregroundStyle(Palette.ink) }
            if let summary = people.summary { Text(summary).font(.btSmall).foregroundStyle(Palette.muted) }
            if people.staffOnlyPosts {
                Label(
                    people.canManage ? "Only staff post. Everyone else can react and reply in a thread." : "Only staff post here. You can react and reply in a thread.",
                    systemImage: "megaphone"
                )
                .font(.btSmall).foregroundStyle(Palette.muted)
            }
            if people.archived {
                Label("Archived: read only.", systemImage: "archivebox").font(.btSmall).foregroundStyle(Palette.muted)
            }
        }
        .padding(.vertical, 4)
    }
}

/// Staff's buttons for a channel: Edit and Archive, or Unarchive once it's archived.
private struct ChannelManageButtons: View {
    let archived: Bool
    let edit: () -> Void
    let archive: () -> Void
    let unarchive: () -> Void

    var body: some View {
        if archived {
            Button(action: unarchive) {
                Label("Unarchive", systemImage: "arrow.uturn.backward")
            }
            .accessibilityIdentifier("unarchiveChannel")
        } else {
            Button(action: edit) {
                Label("Edit channel", systemImage: "pencil")
            }
            .accessibilityIdentifier("editChannel")
            Button(role: .destructive, action: archive) {
                Label("Archive", systemImage: "archivebox")
            }
            .accessibilityIdentifier("archiveChannel")
        }
    }
}

/// Pick people from the team: the organizer adding to a group, staff adding to
/// a channel or picking who's in a new one.
struct PickPeopleSheet: View {
    let title: String
    let options: [PickerOption]
    let confirm: String
    let add: ([String]) async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Set<String>
    @State private var search = ""
    @State private var adding = false

    init(title: String, options: [PickerOption], initial: Set<String>, confirm: String, add: @escaping ([String]) async -> Void) {
        self.title = title
        self.options = options
        self.confirm = confirm
        self.add = add
        _picked = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            List(NewMessage.matching(options, search)) { option in
                let isPicked = picked.contains(option.key)
                Button {
                    if isPicked { picked.remove(option.key) } else { picked.insert(option.key) }
                } label: {
                    HStack(spacing: 12) {
                        InitialsTile(name: option.name, round: true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(option.name).font(.btBodyStrong).foregroundStyle(Palette.ink)
                            if let text = option.role?.label ?? (option.detail.isEmpty ? nil : option.detail) {
                                Text(text).font(.btSmall).foregroundStyle(Palette.muted)
                            }
                        }
                        Spacer()
                        Image(systemName: isPicked ? "checkmark.circle.fill" : "circle")
                            .font(.title3).foregroundStyle(isPicked ? Palette.primary : Palette.field)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .listRowBackground(Palette.surface)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
            }
            .scrollContentBackground(.hidden)
            .background(ScreenGround())
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search names")
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(picked.isEmpty || confirm != "Add" ? confirm : "Add \(picked.count)") {
                        Task {
                            adding = true
                            await add(Array(picked))
                            adding = false
                            dismiss()
                        }
                    }
                    .disabled((picked.isEmpty && confirm == "Add") || adding)
                    .accessibilityIdentifier("confirmAdd")
                }
            }
        }
    }
}
