import SwiftUI

/// The coach Messages tab, as the web's Messages list on one team: the team
/// chat and channels, then this staff member's private threads with families
/// and their groups. Threads are the family side's ThreadView, which shows the
/// staff parts (Email, Mark unread) from what the server says. Staff make
/// channels here (NewChannelView) and change them from a channel's About sheet;
/// archived ones are listed last. Stray emails are sorted in EmailsToSortView.
/// Announcements is the second segment, as on the web (CoachAnnouncementsView).
struct CoachMessagesView: View {
    let me: Me
    let team: StaffTeam
    let switchTeam: (() -> Void)?
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: MessagesModel?
    @State private var path: [MessagesRoute] = []
    @State private var composing = false
    @State private var segment: Segment = .messages
    @State private var announcements: AnnouncementsModel?
    @State private var announcing = false
    @State private var makingChannel = false

    enum Segment: String, CaseIterable, Identifiable {
        case messages = "Messages"
        case announcements = "Announcements"
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if let model { content(model) } else { Color.clear }
            }
            .background(ScreenGround())
            .toolbar { CoachToolbar(me: me, team: team, switchTeam: switchTeam) }
            .sheet(isPresented: $composing) {
                NewMessageView(teams: [NewMessageView.Team(id: team.id, name: team.name)], staff: true) { id in
                    path = [.conversation(id)]
                }
            }
            // Another tab asked for a thread (a family's Message button): open it here
            .onChange(of: app.coachThreadToOpen, initial: true) { _, id in
                guard let id else { return }
                path = [.conversation(id)]
                app.coachThreadToOpen = nil
            }
            .navigationDestination(for: MessagesRoute.self) { route in
                switch route {
                case .conversation(let id):
                    ThreadView(conversationId: id, scope: .conversation, path: $path)
                        .onAppear { model?.markSeen(id) }
                case .replies(let id, let rootId):
                    ThreadView(conversationId: id, scope: .replies(rootId: rootId), path: $path)
                case .announcement(let id):
                    AnnouncementTrackerView(teamId: team.id, id: id, path: $path)
                case .emailsToSort:
                    EmailsToSortView(teamId: team.id, path: $path)
                        .onDisappear { Task { await model?.load() } }
                case .reports:
                    ReportsView(teamId: team.id)
                        .onDisappear { Task { await model?.load() } }
                }
            }
            .sheet(isPresented: $makingChannel) {
                NewChannelView(teamId: team.id) { id in
                    path = [.conversation(id)]
                }
            }
            .sheet(isPresented: $announcing, onDismiss: { Task { await announcements?.load() } }, content: {
                ComposeAnnouncementView(teamId: team.id) { id in
                    path = [.announcement(id)]
                }
            })
        }
        .task {
            if model == nil { model = MessagesModel(app: app, source: .team(team.id)) }
            if announcements == nil { announcements = AnnouncementsModel(app: app, teamId: team.id) }
            await model?.load()
        }
        .onChange(of: scenePhase) { _, now in
            if now == .active { Task { await reload() } }
        }
        .onChange(of: path) { _, now in
            if now.isEmpty { Task { await reload() } }
        }
        .onChange(of: segment) { _, now in
            // Either can be stale: an announcement to everyone lands in the team chat
            Task { if now == .announcements { await announcements?.load() } else { await model?.load() } }
        }
    }

    @ViewBuilder
    private func content(_ model: MessagesModel) -> some View {
        if model.list != nil {
            list(model)
        } else if let error = model.loadError {
            CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load messages", message: error) {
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

    private func reload() async {
        if segment == .announcements { await announcements?.load() } else { await model?.load() }
    }

    private var hasAnnouncements: Bool { app.isOn(.announcementsTracker) }

    private func list(_ model: MessagesModel) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                header(model)
                if hasAnnouncements {
                    Picker("Show", selection: $segment) {
                        ForEach(Segment.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("messagesSegment")
                }
                if segment == .announcements, hasAnnouncements, let announcements {
                    AnnouncementsSection(model: announcements, compose: app.isOn(.announcementsCompose) ? { announcing = true } : nil) { id in
                        path.append(.announcement(id))
                    }
                } else {
                    conversations(model)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .refreshable { await reload() }
    }

    /// Reports to look at and emails to sort, above the conversations
    @ViewBuilder
    private func notices(_ model: MessagesModel) -> some View {
        if model.openReports > 0, app.isOn(.messagesReports) {
            Button {
                path.append(.reports)
            } label: {
                NoticeRow(systemImage: "flag", text: Self.toReview(model.openReports), action: "Look at them", external: false)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("openReports")
        }
        if model.emailsToSort > 0, app.isOn(.messagesEmailSorting) {
            Button {
                path.append(.emailsToSort)
            } label: {
                NoticeRow(systemImage: "tray.full", text: Self.toSort(model.emailsToSort), action: "Sort them", external: false)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("emailsToSort")
        } else if model.emailsToSort > 0, let url = model.webPaths?.messages.flatMap(app.webURL) {
            Link(destination: url) {
                NoticeRow(systemImage: "tray.full", text: Self.toSort(model.emailsToSort), action: "Sort on the web")
            }
            .accessibilityIdentifier("emailsToSort")
        }
    }

    @ViewBuilder
    private func conversations(_ model: MessagesModel) -> some View {
        notices(model)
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
                        if let id = row.id { path.append(.conversation(id)) }
                    } label: {
                        ConversationRowView(row: row, showTeam: false, opening: false)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("conversation")
                }
                Spacer(minLength: 6)
            }
        }
        if !model.archivedChannels.isEmpty {
            ArchivedChannelsCard(channels: model.archivedChannels) { id in path.append(.conversation(id)) }
        }
        if model.sections.count < 2 {
            Text("Private messages with families show up here. Start one with the pencil above.")
                .font(.btSmall)
                .foregroundStyle(Palette.muted)
                .padding(.horizontal, 4)
        }
    }

    static func toReview(_ count: Int) -> String {
        count == 1 ? "1 report to look at: someone on the team reported something" : "\(count) reports to look at: people on the team reported something"
    }

    static func toSort(_ count: Int) -> String {
        count == 1 ? "1 email to sort: it came in for no clear family" : "\(count) emails to sort: they came in for no clear family"
    }

    private func header(_ model: MessagesModel) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Messages")
                .font(.btDisplay)
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if segment == .messages, app.isOn(.messagesChannels) {
                Button {
                    makingChannel = true
                } label: {
                    Image(systemName: "number")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("New channel")
                .accessibilityIdentifier("newChannel")
            } else if segment == .messages, let url = model.webPaths?.newChannel.flatMap(app.webURL) {
                Link(destination: url) {
                    Image(systemName: "number")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("New channel, on the web")
            }
            if segment == .announcements {
                if app.isOn(.announcementsCompose) {
                    Button {
                        announcing = true
                    } label: {
                        Image(systemName: "megaphone")
                            .font(.system(size: 17, weight: .semibold))
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("New announcement")
                    .accessibilityIdentifier("newAnnouncement")
                }
            } else {
                Button {
                    composing = true
                } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("New message")
                .accessibilityIdentifier("newMessage")
            }
        }
        .padding(.horizontal, 4)
    }
}

/// Archived channels: read only, out of the lists above. Open one to read it or
/// unarchive it from its About sheet.
private struct ArchivedChannelsCard: View {
    let channels: [StaffConversationList.ArchivedChannel]
    let open: (String) -> Void

    var body: some View {
        Card {
            Text("Archived")
                .font(.btLabel)
                .foregroundStyle(Palette.muted)
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 4)
                .accessibilityAddTraits(.isHeader)
            ForEach(channels) { channel in
                Button {
                    open(channel.id)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "archivebox").foregroundStyle(Palette.subtle).frame(width: 44)
                        Text("# \(channel.name)").font(.btBody).foregroundStyle(Palette.muted)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Palette.subtle)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("archivedChannel")
            }
            Spacer(minLength: 6)
        }
    }
}

/// A line of news over the list, opening somewhere else.
private struct NoticeRow: View {
    let systemImage: String
    let text: String
    let action: String
    /// Opens the web (an arrow out) rather than a screen here (a chevron)
    var external = true

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage).foregroundStyle(Palette.warning)
            VStack(alignment: .leading, spacing: 2) {
                Text(text).font(.btBodyStrong).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                Text(action).font(.btSmall).foregroundStyle(Palette.primary)
            }
            Spacer(minLength: 0)
            Image(systemName: external ? "arrow.up.right" : "chevron.right").foregroundStyle(Palette.subtle)
        }
        .padding(16)
        .background(Palette.warningSoft, in: .rect(cornerRadius: 16))
    }
}
