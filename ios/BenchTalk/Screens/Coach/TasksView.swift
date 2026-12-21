import SwiftUI

/// The staff Tasks screen, as the web's (tasks.staff): a card per task with how
/// far along everyone is, and By family, the web's grid turned for a phone:
/// each family's players with a mark per task, tap one to confirm it or take
/// it back, and Message, which opens their thread with their open tasks drafted.
struct TasksView: View {
    let team: StaffTeam
    @Environment(AppModel.self) private var app
    @State private var board: TeamTasks?
    @State private var loadError: String?
    @State private var actionError: String?
    /// What the last Remind did
    @State private var banner: String?
    @State private var showing: Section = .tasks
    @State private var creating = false
    @State private var reminding = false
    /// "playerId:taskId" while a tap is on its way
    @State private var tapping: String?
    @State private var messaging: String?

    enum Section: Hashable { case tasks, families }

    var body: some View {
        Group {
            if let board {
                content(board)
            } else if let loadError {
                CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load tasks", message: loadError) {
                    Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(ScreenGround())
        .navigationTitle("Tasks")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if board?.tasks.isEmpty == false {
                ToolbarItem(placement: .primaryAction) {
                    Button { reminding = true } label: { Label("Remind", systemImage: "bell") }
                        .accessibilityIdentifier("remindTasks")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button { creating = true } label: { Label("New task", systemImage: "plus") }
                    .disabled(board == nil)
                    .accessibilityIdentifier("newTask")
            }
        }
        .task { await load() }
        .refreshable { await load() }
        .sheet(isPresented: $creating) {
            if let board {
                TaskFormSheet(team: team, editing: nil, players: board.players, adult: board.adult) { _ in
                    Task { await load() }
                }
            }
        }
        .sheet(isPresented: $reminding) {
            RemindTasksSheet(team: team) { message in
                banner = message
                Task { await load() }
            }
        }
    }

    private func content(_ board: TeamTasks) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Fees, forms and anything else \(board.words.families) need to do, and who has done it.")
                    .font(.btSmall)
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                if let actionError { ErrorBanner(message: actionError) }
                if let banner {
                    Text(banner)
                        .font(.btSmall)
                        .foregroundStyle(Palette.success)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Palette.successSoft, in: .rect(cornerRadius: 14))
                        .accessibilityIdentifier("tasksBanner")
                }
                if board.tasks.isEmpty {
                    emptyCard(board)
                } else {
                    Picker("Show", selection: $showing) {
                        Text("Tasks").tag(Section.tasks)
                        Text("By \(board.words.family)").tag(Section.families)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("tasksSection")
                    if showing == .tasks {
                        ForEach(board.tasks) { task in taskCard(task) }
                    } else {
                        legend(board)
                        ForEach(board.families) { family in familyCard(family, board: board) }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
    }

    private func emptyCard(_ board: TeamTasks) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("No tasks yet").font(.btBodyStrong).foregroundStyle(Palette.ink)
                Text("\(board.words.capitalFamilies) see each task in the app and check it off. You see who has and hasn't, and can confirm it yourself.")
                    .font(.btSmall)
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Button { creating = true } label: { Label("New task", systemImage: "plus") }
                    .buttonStyle(.btPrimary)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func taskCard(_ task: StaffTask) -> some View {
        NavigationLink {
            TaskDetailView(team: team, taskId: task.id) { Task { await load() } }
        } label: {
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(task.title).font(.btBodyStrong).foregroundStyle(Palette.ink)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Palette.subtle)
                    }
                    TaskMetaChips(due: task.due, perFamily: task.perFamily, coachConfirms: task.coachConfirms)
                    ProgressView(value: task.progress).tint(Palette.success)
                    HStack(spacing: 8) {
                        Text("\(task.done) of \(task.assigned) done").font(.btSmall).foregroundStyle(Palette.muted)
                        if task.waiting > 0 { Chip(text: "\(task.waiting) to confirm", tone: .warning) }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("task-\(task.title)")
    }

    private func legend(_ board: TeamTasks) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            FlowRow(spacing: 12) {
                legendItem(.open, confirmed: false, "Not done")
                legendItem(.waiting, confirmed: false, "To confirm")
                legendItem(.done, confirmed: false, "Done by the \(board.words.family)")
                legendItem(.done, confirmed: true, "Confirmed")
            }
            Text("Tap a mark to confirm it, or tap again to take it back.")
                .font(.btCaption)
                .foregroundStyle(Palette.subtle)
        }
        .padding(.horizontal, 4)
    }

    private func legendItem(_ state: MarkState, confirmed: Bool, _ label: String) -> some View {
        HStack(spacing: 4) {
            TaskMarkIcon(state: state, confirmed: confirmed)
            Text(label)
        }
        .font(.btCaption)
        .foregroundStyle(Palette.muted)
    }

    private func familyCard(_ family: TaskFamily, board: TeamTasks) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(family.label).font(.btSmall).foregroundStyle(Palette.muted)
                    HStack(spacing: 6) {
                        if family.open > 0 { Chip(text: "\(family.open) open") }
                        if family.waiting > 0 { Chip(text: "\(family.waiting) to confirm", tone: .warning) }
                        if family.open == 0 && family.waiting == 0 { Chip(text: "All done", tone: .success) }
                    }
                    if !family.message.isEmpty {
                        FlowRow(spacing: 8) {
                            ForEach(family.message) { parent in messageButton(parent) }
                        }
                    }
                }
                .padding(16)
                ForEach(family.players) { player in
                    Divider().overlay(Palette.line).padding(.leading, 16)
                    playerMarks(player, board: board)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("taskFamily-\(family.label)")
    }

    private func messageButton(_ parent: TaskFamily.MessageButton) -> some View {
        Button {
            Task { await message(parent) }
        } label: {
            HStack(spacing: 6) {
                if messaging == parent.email { ProgressView() } else { Image(systemName: "bubble.left") }
                Text(parent.button)
            }
        }
        .buttonStyle(PillButtonStyle())
        .disabled(messaging != nil)
        .accessibilityHint("Opens your thread with \(parent.name), with their \(parent.open) open \(parent.open == 1 ? "task" : "tasks") written out")
        .accessibilityIdentifier("messageFamily-\(parent.name)")
    }

    private func playerMarks(_ player: TaskPlayer, board: TeamTasks) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(player.name).font(.btBodyStrong).foregroundStyle(Palette.ink)
                if let number = player.jerseyNumber {
                    Text("#\(number)").font(.btCaption).foregroundStyle(Palette.subtle)
                }
            }
            if player.marks.isEmpty {
                Text("No tasks").font(.btSmall).foregroundStyle(Palette.subtle)
            } else {
                ForEach(player.marks, id: \.taskId) { mark in
                    markButton(mark, player: player, task: board.tasks.first { $0.id == mark.taskId })
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func markButton(_ mark: TaskMark, player: TaskPlayer, task: StaffTask?) -> some View {
        let key = "\(player.id):\(mark.taskId)"
        let title = task?.title ?? "Task"
        return Button {
            Task { await tap(mark, player: player) }
        } label: {
            HStack(spacing: 10) {
                if tapping == key {
                    ProgressView().frame(width: 22, height: 22)
                } else {
                    TaskMarkIcon(state: mark.state, confirmed: mark.confirmed, size: 22)
                }
                Text(title).font(.btSmall).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 36)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(tapping != nil)
        .accessibilityLabel("\(player.name), \(title): \(mark.label)")
        .accessibilityHint(mark.confirmed ? "Takes back the confirmation" : "Confirms it")
        .accessibilityIdentifier("mark-\(player.name)-\(title)")
    }

    private func load() async {
        do {
            board = try await app.call { () async throws(APIFailure) in try await app.api.tasks(team.id) }
            loadError = nil
        } catch {
            if board == nil { loadError = error.message } else { actionError = error.message }
        }
    }

    /// Confirms it, or takes the confirmation back. A once per family task
    /// changes the siblings too, so the whole board is loaded again.
    private func tap(_ mark: TaskMark, player: TaskPlayer) async {
        tapping = "\(player.id):\(mark.taskId)"
        defer { tapping = nil }
        actionError = nil
        do {
            let body = TaskPlayersBody(change: mark.confirmed ? .unconfirm : .confirm, playerIds: [player.id])
            _ = try await app.call { () async throws(APIFailure) in try await app.api.changeTaskPlayers(team.id, mark.taskId, body) }
            await load()
        } catch {
            actionError = error.message
            await load()
        }
    }

    /// Their thread on the Messages tab, with their open tasks in the box
    private func message(_ parent: TaskFamily.MessageButton) async {
        messaging = parent.email
        defer { messaging = nil }
        actionError = nil
        do {
            let opened = try await app.call { () async throws(APIFailure) in try await app.api.taskMessage(team.id, email: parent.email) }
            if let draft = opened.draft { app.threadDrafts[opened.conversationId] = draft }
            app.coachThreadToOpen = opened.conversationId
        } catch {
            actionError = error.message
        }
    }
}

/// One player's mark on one task, as the web draws it: filled once a coach
/// confirmed it, outlined when only the family checked it.
struct TaskMarkIcon: View {
    let state: MarkState
    let confirmed: Bool
    var size: CGFloat = 16

    var body: some View {
        Group {
            switch state {
            case .done where confirmed:
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.success)
            case .done:
                Image(systemName: "checkmark.circle").foregroundStyle(Palette.success)
            case .waiting:
                Image(systemName: "clock.fill").foregroundStyle(Palette.warning)
            case .open, .unknown:
                Image(systemName: "circle").foregroundStyle(Palette.lineStrong)
            }
        }
        .font(.system(size: size, weight: .semibold))
        .accessibilityHidden(true)
    }
}

/// Due, Per family and Coach confirms, as chips
struct TaskMetaChips: View {
    let due: DueLabel?
    let perFamily: Bool
    let coachConfirms: Bool

    var body: some View {
        if due != nil || perFamily || coachConfirms {
            FlowRow(spacing: 6) {
                if let due { Chip(text: due.text, tone: due.overdue ? .danger : .neutral) }
                if perFamily { Chip(text: "Per family") }
                if coachConfirms { Chip(text: "Coach confirms", tone: .primary) }
            }
        }
    }
}
