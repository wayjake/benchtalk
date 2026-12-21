import SwiftUI

/// One task's page, as the web's: what it is and how far along, filter chips
/// (To confirm, Not done, Done, All), a row per player with Confirm or Take
/// back and the coach's note, Select for doing several at once, Add players,
/// Edit and Delete. Every change answers with the page, siblings and all.
struct TaskDetailView: View {
    let team: StaffTeam
    let taskId: String
    /// Anything changed: the board reloads
    let changed: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var detail: TaskDetail?
    @State private var loadError: String?
    @State private var actionError: String?
    @State private var filter: String?
    @State private var selecting = false
    @State private var selected: Set<String> = []
    /// A player id, or "bulk", while a change is on its way
    @State private var working: String?
    @State private var noting: TaskRow?
    @State private var noteText = ""
    @State private var adding = false
    @State private var editing = false
    @State private var confirmDelete = false

    var body: some View {
        Group {
            if let detail {
                content(detail)
            } else if let loadError {
                CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load the task", message: loadError) {
                    Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(ScreenGround())
        .navigationTitle(detail?.task.title ?? "Task")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(selecting ? "Done" : "Select") {
                    selecting.toggle()
                    selected = []
                }
                .disabled(detail?.rows.isEmpty != false)
                .accessibilityIdentifier("selectPlayers")
            }
            ToolbarItem(placement: .primaryAction) {
                Button { editing = true } label: { Label("Edit", systemImage: "pencil") }
                    .disabled(detail == nil)
                    .accessibilityIdentifier("editTask")
            }
        }
        .safeAreaInset(edge: .bottom) {
            if selecting && !selected.isEmpty { bulkBar }
        }
        .task { await load() }
        .refreshable { await load() }
        .sheet(isPresented: $editing) {
            if let detail {
                TaskFormSheet(team: team, editing: detail, players: [], adult: detail.adult) { saved in
                    if let saved { self.detail = saved }
                    changed()
                }
            }
        }
        .sheet(isPresented: $adding) {
            if let detail {
                AddTaskPlayersSheet(players: detail.unassigned) { ids in
                    Task { await change(.assign, ids, key: "bulk") }
                }
            }
        }
        .alert("Note", isPresented: Binding(get: { noting != nil }, set: { if !$0 { noting = nil } })) {
            TextField("Paid cash at practice", text: $noteText)
                .accessibilityIdentifier("noteField")
            Button("Save") {
                if let row = noting { Task { await change(.note, [row.playerId], key: row.playerId, note: noteText) } }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Only staff see notes.")
        }
        .confirmationDialog("Delete this task?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete task", role: .destructive) { Task { await delete() } }
                .accessibilityIdentifier("confirmDeleteTask")
            Button("Keep it", role: .cancel) {}
        } message: {
            Text("Everyone's checkmarks go with it. This can't be undone.")
        }
    }

    private func content(_ detail: TaskDetail) -> some View {
        let current = filter ?? detail.startFilter
        let shown = detail.rows(for: current)
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let actionError { ErrorBanner(message: actionError) }
                summaryCard(detail)
                filterChips(detail, current: current)
                Card {
                    VStack(spacing: 0) {
                        if shown.isEmpty {
                            Text(emptyText(current))
                                .font(.btSmall)
                                .foregroundStyle(Palette.muted)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 32)
                        }
                        ForEach(Array(shown.enumerated()), id: \.element.id) { index, row in
                            if index > 0 { Divider().overlay(Palette.line).padding(.leading, 16) }
                            playerRow(row, coachConfirms: detail.task.coachConfirms)
                        }
                    }
                }
                if !detail.unassigned.isEmpty {
                    Button { adding = true } label: {
                        Label("Add players (\(detail.unassigned.count) not on this task)", systemImage: "person.badge.plus")
                    }
                    .buttonStyle(.btRaised)
                    .accessibilityIdentifier("addTaskPlayers")
                }
                Button(role: .destructive) { confirmDelete = true } label: {
                    Label("Delete task", systemImage: "trash")
                }
                .buttonStyle(.btDanger)
                .disabled(working != nil)
                .accessibilityIdentifier("deleteTask")
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
    }

    private func summaryCard(_ detail: TaskDetail) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                TaskMetaChips(due: detail.task.due, perFamily: detail.task.perFamily, coachConfirms: detail.task.coachConfirms)
                if let details = detail.task.details {
                    Text(details).font(.btSmall).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
                }
                if let link = detail.task.link {
                    Link(destination: link) {
                        Label(link.host() ?? link.absoluteString, systemImage: "arrow.up.right.square")
                            .font(.btLabel)
                            .lineLimit(1)
                    }
                    .frame(minHeight: 44)
                }
                HStack(alignment: .firstTextBaseline) {
                    Text("\(detail.summary.done) of \(detail.summary.assigned) done").font(.btBodyStrong).foregroundStyle(Palette.ink)
                    Spacer()
                    Text(detail.summary.progress, format: .percent.precision(.fractionLength(0)))
                        .font(.btSmall)
                        .foregroundStyle(Palette.muted)
                }
                ProgressView(value: detail.summary.progress).tint(Palette.success)
                Text([detail.scope, detail.perFamilyNote].compactMap { $0 }.joined(separator: " "))
                    .font(.btCaption)
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func filterChips(_ detail: TaskDetail, current: String) -> some View {
        // Wraps rather than scrolls, so every chip stays in view
        FlowRow(spacing: 8) {
            ForEach(detail.filters) { chip in
                Button {
                    filter = chip.value
                } label: {
                    HStack(spacing: 6) {
                        Text(chip.label)
                        Text("\(chip.count)").foregroundStyle(current == chip.value ? Palette.onPrimary.opacity(0.75) : Palette.muted)
                    }
                    .font(.btLabel)
                    .foregroundStyle(current == chip.value ? Palette.onPrimary : (chip.value == "confirm" && chip.count >= 1 ? Palette.warning : Palette.ink))
                    .padding(.horizontal, 14)
                    .frame(minHeight: 36)
                    .background(current == chip.value ? Palette.ink : Palette.surface, in: .capsule)
                    .overlay { Capsule().strokeBorder(current == chip.value ? Color.clear : Palette.lineStrong) }
                    .padding(.vertical, 4)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(current == chip.value ? .isSelected : [])
                .accessibilityIdentifier("filter-\(chip.value)")
            }
        }
    }

    private func emptyText(_ filter: String) -> String {
        switch filter {
        case "confirm": "Nothing waiting for a coach."
        case "open": "Everyone has done it."
        default: "No players here."
        }
    }

    private func playerRow(_ row: TaskRow, coachConfirms: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            if selecting {
                Button {
                    if selected.contains(row.playerId) { selected.remove(row.playerId) } else { selected.insert(row.playerId) }
                } label: {
                    Image(systemName: selected.contains(row.playerId) ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 22))
                        .foregroundStyle(selected.contains(row.playerId) ? Palette.primary : Palette.field)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Select \(row.name)")
                .accessibilityAddTraits(selected.contains(row.playerId) ? .isSelected : [])
                .padding(.top, -10)
            }
            rowText(row)
            Spacer(minLength: 8)
            if !selecting { confirmButton(row) }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(selected.contains(row.playerId) ? Palette.primarySoft : Color.clear)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("taskRow-\(row.name)")
    }

    private func rowText(_ row: TaskRow) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                TaskMarkIcon(state: row.state, confirmed: row.confirmed, size: 18)
                Text(row.name).font(.btBodyStrong).foregroundStyle(Palette.ink)
            }
            if let family = row.family {
                Text(family).font(.btCaption).foregroundStyle(Palette.muted)
            }
            Text(stamps(row)).font(.btCaption).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            Button {
                noteText = row.note ?? ""
                noting = row
            } label: {
                Label(row.note ?? "Add a note", systemImage: "square.and.pencil")
                    .font(.btCaption)
                    .foregroundStyle(row.note == nil ? Palette.subtle : Palette.ink)
                    .multilineTextAlignment(.leading)
                    .frame(minHeight: 32, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(selecting || working != nil)
            .accessibilityIdentifier("note-\(row.name)")
        }
    }

    private func confirmButton(_ row: TaskRow) -> some View {
        Button {
            Task { await change(row.confirmed ? .unconfirm : .confirm, [row.playerId], key: row.playerId) }
        } label: {
            Group {
                if working == row.playerId {
                    ProgressView()
                } else if row.confirmed {
                    Label("Take back", systemImage: "xmark")
                } else {
                    Label("Confirm", systemImage: "checkmark")
                }
            }
            .labelStyle(.titleAndIcon)
        }
        .buttonStyle(PillButtonStyle(primary: !row.confirmed && row.state == .waiting))
        .disabled(working != nil)
        .accessibilityIdentifier("\(row.confirmed ? "takeBack" : "confirm")-\(row.name)")
    }

    /// "Done by Maria Lopez · 2 days ago · Confirmed by Sam · yesterday", or the status in words
    private func stamps(_ row: TaskRow) -> String {
        let parts = [row.familyDone, row.coachDone].compactMap { stamp -> String? in
            guard let stamp else { return nil }
            guard let at = stamp.at else { return stamp.text }
            return "\(stamp.text) · \(at.formatted(.relative(presentation: .named)))"
        }
        return parts.isEmpty ? row.status : parts.joined(separator: " · ")
    }

    private var bulkBar: some View {
        VStack(spacing: 8) {
            Text("\(selected.count) selected").font(.btLabel).foregroundStyle(Palette.ink)
            HStack(spacing: 8) {
                Button { Task { await change(.unassign, Array(selected), key: "bulk") } } label: {
                    Label("Take off", systemImage: "person.badge.minus")
                }
                .buttonStyle(PillButtonStyle())
                .accessibilityIdentifier("bulkUnassign")
                Button { Task { await change(.unconfirm, Array(selected), key: "bulk") } } label: {
                    Label("Take back", systemImage: "xmark")
                }
                .buttonStyle(PillButtonStyle())
                .accessibilityIdentifier("bulkTakeBack")
                Button { Task { await change(.confirm, Array(selected), key: "bulk") } } label: {
                    Label("Confirm \(selected.count)", systemImage: "checkmark")
                }
                .buttonStyle(PillButtonStyle(primary: true))
                .accessibilityIdentifier("bulkConfirm")
            }
            .disabled(working != nil)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private func load() async {
        do {
            detail = try await app.call { () async throws(APIFailure) in try await app.api.task(team.id, taskId) }
            loadError = nil
        } catch {
            if case .server(let failure) = error, failure.status == 404 {
                // Deleted somewhere else: back to the list
                changed()
                dismiss()
                return
            }
            if detail == nil { loadError = error.message } else { actionError = error.message }
        }
    }

    private func change(_ change: PlayersChange, _ playerIds: [String], key: String, note: String? = nil) async {
        guard !playerIds.isEmpty else { return }
        working = key
        defer { working = nil }
        actionError = nil
        do {
            let body = TaskPlayersBody(change: change, playerIds: playerIds, note: note)
            detail = try await app.call { () async throws(APIFailure) in try await app.api.changeTaskPlayers(team.id, taskId, body) }
            if key == "bulk" {
                selected = []
                selecting = false
            }
            changed()
        } catch {
            actionError = error.message
        }
    }

    private func delete() async {
        working = "delete"
        defer { working = nil }
        actionError = nil
        do {
            try await app.call { () async throws(APIFailure) in try await app.api.deleteTask(team.id, taskId) }
            changed()
            dismiss()
        } catch {
            actionError = error.message
        }
    }
}

/// Players not on the task yet, to add
struct AddTaskPlayersSheet: View {
    let players: [FamilyPlayer]
    let add: ([String]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Set<String> = []

    var body: some View {
        NavigationStack {
            List(players) { player in
                Button {
                    if picked.contains(player.id) { picked.remove(player.id) } else { picked.insert(player.id) }
                } label: {
                    HStack {
                        Text(player.name).font(.btBody).foregroundStyle(Palette.ink)
                        Spacer()
                        if picked.contains(player.id) { Image(systemName: "checkmark").foregroundStyle(Palette.primary) }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(picked.contains(player.id) ? .isSelected : [])
            }
            .navigationTitle("Add players")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(picked.isEmpty ? "Add" : "Add \(picked.count)") {
                        add(Array(picked))
                        dismiss()
                    }
                    .disabled(picked.isEmpty)
                    .accessibilityIdentifier("confirmAddPlayers")
                }
            }
        }
    }
}
