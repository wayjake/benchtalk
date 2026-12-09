import SwiftUI

/// The family To do tab: forms, fees and anything else the coaches asked for,
/// open first, each with Done (or Undo for the family's own check), as the
/// web's To do tab (app/components/FamilyTodo.tsx).
struct TodoView: View {
    let me: Me
    let model: TodoModel
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @State private var showDone = false

    var body: some View {
        NavigationStack {
            content
                .background(ScreenGround())
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Lockup(tile: 32).fixedSize() }
                        .sharedBackgroundVisibility(.hidden)
                    ToolbarItem(placement: .topBarTrailing) { AccountMenu(me: me) }
                }
        }
        .task { await model.load() }
        .onChange(of: scenePhase) { _, now in
            if now == .active { Task { await model.load() } }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let list = model.list {
            page(list)
        } else if let error = model.loadError {
            CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load your to do list", message: error) {
                Button {
                    Task { await model.load() }
                } label: {
                    BusyLabel(title: "Try again", busy: model.loading)
                }
                .buttonStyle(.btPrimary)
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func page(_ list: FamilyTodoList) -> some View {
        let who = list.justMe ? "you" : "your family"
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("To do")
                        .font(.btDisplay)
                        .foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text("Forms, fees and anything else the coaches need from \(who).")
                        .font(.btSmall)
                        .foregroundStyle(Palette.muted)
                }
                .padding(.horizontal, 4)
                .padding(.top, 8)

                if app.updateAvailable { UpdateAvailableCard() }

                if list.tasks.isEmpty {
                    CenteredCard(systemImage: "checklist", title: "Nothing to do",
                                 message: "When a coach asks \(who) for something, it shows up here.")
                } else {
                    card(list)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .refreshable { await model.load() }
        .alert("That didn't work", isPresented: Binding(get: { model.actionError != nil }, set: { if !$0 { model.actionError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.actionError ?? "")
        }
    }

    private func card(_ list: FamilyTodoList) -> some View {
        let rows = model.current + (showDone ? model.finished : [])
        return Card {
            HStack(spacing: 12) {
                Image(systemName: "checklist")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Palette.primary)
                    .frame(width: 36, height: 36)
                    .background(Palette.primarySoft, in: .rect(cornerRadius: 12))
                    .accessibilityHidden(true)
                Text(model.open > 0 ? "To do" : "All caught up")
                    .font(.btBodyStrong)
                    .foregroundStyle(Palette.ink)
                Spacer(minLength: 8)
                if model.open > 0 { Chip(text: "\(model.open) open", tone: .warning) }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 8)

            if model.current.isEmpty {
                Text("Everything the coaches asked for is done. Thanks!")
                    .font(.btSmall)
                    .foregroundStyle(Palette.muted)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
            }

            ForEach(rows) { item in
                Divider().overlay(Palette.line)
                TodoRow(item: item, today: list.today, showTeam: list.multipleTeams, model: model)
            }

            if !model.finished.isEmpty {
                Divider().overlay(Palette.line)
                Button {
                    withAnimation(.snappy) { showDone.toggle() }
                } label: {
                    // The whole row is the button, not just its words
                    Text(showDone ? "Hide done" : "Show \(model.finished.count) done")
                        .font(.btLabel)
                        .foregroundStyle(Palette.muted)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(.horizontal, 16)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("showDone")
            }
        }
    }
}

/// One task: its mark, what it is and for whom, when it's due, the details
/// and link while it's still to do, and Done or Undo.
struct TodoRow: View {
    let item: TodoItem
    let today: String
    let showTeam: Bool
    let model: TodoModel

    var body: some View {
        let state = model.state(item)
        let who = item.kidNames.isEmpty ? "" : " (\(item.kidNames.joined(separator: " & ")))"
        HStack(alignment: .top, spacing: 12) {
            mark(state)
            VStack(alignment: .leading, spacing: 6) {
                Text(item.title)
                    .font(.btBodyStrong)
                    .foregroundStyle(state == .done ? Palette.muted : Palette.ink)
                    .strikethrough(state == .done, color: Palette.lineStrong)
                meta(state)
                if state != .done {
                    if let details = item.details {
                        Text(details).font(.btSmall).foregroundStyle(Palette.muted)
                    }
                    if let link = item.link {
                        Link(destination: link) {
                            Label(item.linkLabel ?? "Open link", systemImage: "arrow.up.right.square")
                                .font(.btLabel)
                                .lineLimit(1)
                        }
                        .frame(minHeight: 44)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if state == .open {
                Button {
                    Task { await model.set(item, done: true) }
                } label: {
                    Label("Done", systemImage: "checkmark")
                        .font(.btLabel)
                        .foregroundStyle(Palette.onPrimary)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(Palette.primary, in: .capsule)
                }
                .buttonStyle(.plain)
                .disabled(model.isPending(item))
                .accessibilityLabel("Done: \(item.title)\(who)")
            } else if model.canUndo(item) {
                Button {
                    Task { await model.set(item, done: false) }
                } label: {
                    Text("Undo")
                        .font(.btLabel)
                        .foregroundStyle(Palette.muted)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(model.isPending(item))
                .accessibilityLabel("Undo: \(item.title)\(who)")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .animation(.snappy, value: state)
    }

    private func mark(_ state: TodoState) -> some View {
        let (symbol, color, words): (String, Color, String) = switch state {
        case .done: ("checkmark.circle.fill", Palette.success, "Done")
        case .waiting: ("clock.fill", Palette.warning, "Waiting for the coach")
        case .open: ("circle", Palette.lineStrong, "To do")
        }
        return Image(systemName: symbol)
            .font(.title3)
            .foregroundStyle(color)
            .frame(width: 24)
            .padding(.top, 1)
            .accessibilityLabel(words)
    }

    @ViewBuilder
    private func meta(_ state: TodoState) -> some View {
        let names = item.kidNames.joined(separator: " & ")
        let team = showTeam ? item.teamName : ""
        let due = state == .open ? item.dueDate.map { ScheduleFormat.due($0, today: today) } : nil
        if !names.isEmpty || !team.isEmpty || due != nil || state == .waiting {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    let line = [names, team].filter { !$0.isEmpty }.joined(separator: " · ")
                    if !line.isEmpty { Text(line).font(.btCaption).foregroundStyle(Palette.muted) }
                    if let due { Chip(text: due.text, tone: due.overdue ? .danger : .neutral) }
                }
                if state == .waiting {
                    Text("Waiting for the coach to confirm").font(.btCaption).foregroundStyle(Palette.warning)
                }
            }
        }
    }
}
