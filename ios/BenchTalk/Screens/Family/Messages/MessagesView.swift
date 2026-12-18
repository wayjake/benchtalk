import SwiftUI

/// Where a Messages row leads: a conversation, or the replies under one message.
nonisolated enum MessagesRoute: Hashable {
    case conversation(String)
    case replies(conversationId: String, rootId: String)
    /// Staff: an announcement's tracker (CoachMessagesView)
    case announcement(String)
    /// Staff: emails that came in for no clear family (EmailsToSortView)
    case emailsToSort
    /// Staff: what people on the team reported (ReportsView)
    case reports
}

/// The family Messages tab: the team chat and channels, then private threads
/// and groups, then the staff they haven't written to yet. Reloads on pull,
/// on coming back to the foreground, and on coming back from a thread.
struct MessagesView: View {
    let me: Me
    let model: MessagesModel
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @State private var path: [MessagesRoute] = []
    @State private var composing = false

    private var teams: [NewMessageView.Team] {
        var seen = Set<String>()
        return me.family.compactMap { kid in seen.insert(kid.teamId).inserted ? NewMessageView.Team(id: kid.teamId, name: kid.teamName) : nil }
    }

    var body: some View {
        NavigationStack(path: $path) {
            content
                .background(ScreenGround())
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Lockup(tile: 32).fixedSize() }
                        .sharedBackgroundVisibility(.hidden)
                    if app.isOn(.messagesGroups), !teams.isEmpty {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button {
                                composing = true
                            } label: {
                                Image(systemName: "square.and.pencil")
                            }
                            .accessibilityLabel("New message")
                            .accessibilityIdentifier("newMessage")
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) { AccountMenu(me: me) }
                }
                .sheet(isPresented: $composing) {
                    NewMessageView(teams: teams) { id in
                        path = [.conversation(id)]
                    }
                }
                .navigationDestination(for: MessagesRoute.self) { route in
                    switch route {
                    case .conversation(let id):
                        ThreadView(conversationId: id, scope: .conversation, path: $path)
                            .onAppear { model.markSeen(id) }
                    case .replies(let id, let rootId):
                        ThreadView(conversationId: id, scope: .replies(rootId: rootId), path: $path)
                    case .announcement, .emailsToSort, .reports:
                        EmptyView()
                    }
                }
        }
        .task { await model.load() }
        .onChange(of: scenePhase) { _, now in
            if now == .active { Task { await model.load() } }
        }
        .onChange(of: path) { _, now in
            if now.isEmpty { Task { await model.load() } }
        }
        // A tapped notification about a message: its conversation, and the
        // reply thread when it was a reply
        .onChange(of: app.push.pending, initial: true) { _, route in
            guard case .messages(let id?, let replyTo) = route else { return }
            app.push.pending = nil
            var routes: [MessagesRoute] = [.conversation(id)]
            if let replyTo { routes.append(.replies(conversationId: id, rootId: replyTo)) }
            path = routes
        }
    }

    @ViewBuilder
    private var content: some View {
        if model.list != nil {
            list
        } else if let error = model.loadError {
            CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load your messages", message: error) {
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

    private var list: some View {
        let teams = Set(me.family.map(\.teamId))
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                Text("Messages")
                    .font(.btDisplay)
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, 4)
                    .padding(.top, 8)
                    .accessibilityAddTraits(.isHeader)

                if app.updateAvailable { UpdateAvailableCard() }

                if model.sections.isEmpty {
                    CenteredCard(systemImage: "bubble.left.and.bubble.right", title: "No conversations yet",
                                 message: "The team chat shows up here once your kids are on a team.")
                }

                ForEach(model.sections, id: \.title) { section in
                    Card {
                        Text(section.title)
                            .font(.btLabel)
                            .foregroundStyle(Palette.muted)
                            .padding(.horizontal, 20)
                            .padding(.top, 14)
                            .padding(.bottom, 4)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(Array(section.rows.enumerated()), id: \.element.rowId) { index, row in
                            if index > 0 { Divider().overlay(Palette.line).padding(.leading, 76) }
                            Button {
                                Task {
                                    if let id = await model.conversationId(for: row) { path.append(.conversation(id)) }
                                }
                            } label: {
                                ConversationRowView(row: row, showTeam: teams.count > 1, opening: model.opening == row.rowId)
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer(minLength: 6)
                    }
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
}

/// One conversation in the list: a tile, its name and badge, the latest
/// message, when it came, and how many are unread.
struct ConversationRowView: View {
    let row: ConversationRow
    let showTeam: Bool
    var opening = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            tile
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(row.shownTitle)
                        .font(row.unread > 0 ? .btBodyStrong : .btBody)
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                    if let role = row.staffRole?.label { Chip(text: role, tone: .primary) }
                    if row.emailOnly == true { Chip(text: "By email", tone: .neutral, systemImage: "envelope") }
                    Spacer(minLength: 4)
                    if let at = row.lastMessageAt {
                        Text(MessageFormat.listTime(at)).font(.btCaption).foregroundStyle(Palette.subtle)
                    }
                }
                Text(detail)
                    .font(.btSmall)
                    .foregroundStyle(row.unread > 0 ? Palette.ink : Palette.muted)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if opening {
                ProgressView()
            } else if row.unread > 0 {
                Text("\(row.unread)")
                    .font(.btCaption)
                    .foregroundStyle(Palette.onPrimary)
                    .padding(.horizontal, 7)
                    .frame(minWidth: 22, minHeight: 22)
                    .background(Palette.primary, in: .capsule)
                    .accessibilityLabel("\(row.unread) unread")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(minHeight: 44)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint(row.id == nil ? "Starts a private conversation" : "Opens the conversation")
    }

    /// The latest message, or for a staff member not written to yet, who they are.
    private var detail: String {
        if let preview = row.lastMessagePreview, !preview.isEmpty {
            let flat = preview.split(whereSeparator: \.isNewline).joined(separator: " ")
            return showTeam ? "\(row.teamName) · \(flat)" : flat
        }
        if row.id == nil { return "Send a private message" }
        return row.subtitle
    }

    @ViewBuilder
    private var tile: some View {
        switch row.kind {
        case .team:
            symbolTile("person.3.fill", fill: Palette.primarySoft, ink: Palette.primaryInk)
        case .channel:
            symbolTile(row.audience == "private" ? "lock.fill" : "number", fill: Palette.surface2, ink: Palette.muted)
        case .group:
            symbolTile("person.2.fill", fill: Palette.coralSoft, ink: Palette.coralInk)
        default:
            InitialsTile(name: row.title, round: true)
        }
    }

    private func symbolTile(_ name: String, fill: Color, ink: Color) -> some View {
        Image(systemName: name)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(ink)
            .frame(width: 44, height: 44)
            .background(fill, in: .rect(cornerRadius: 12))
            .accessibilityHidden(true)
    }
}

/// Times on messages and in the list.
nonisolated enum MessageFormat {
    /// In the list: a time today, a weekday this week, else a date.
    static func listTime(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return date.formatted(date: .omitted, time: .shortened) }
        if let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day, days < 7 {
            return days == 1 ? "Yesterday" : date.formatted(.dateTime.weekday(.abbreviated))
        }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }

    /// Under a message: a time today, else the day and the time.
    static func messageTime(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        if calendar.isDate(date, inSameDayAs: now) { return time }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return "Yesterday \(time)"
        }
        return "\(date.formatted(.dateTime.month(.abbreviated).day())), \(time)"
    }

    /// When someone read a message, as the web says it: "today at 3:42 PM",
    /// "yesterday at …", a weekday this week, else "Dec 3 at …".
    static func readTime(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        let day = switch days {
        case ...0: "today"
        case 1: "yesterday"
        case 2..<7: date.formatted(.dateTime.weekday(.abbreviated))
        default: date.formatted(.dateTime.month(.abbreviated).day())
        }
        return "\(day) at \(time)"
    }
}
