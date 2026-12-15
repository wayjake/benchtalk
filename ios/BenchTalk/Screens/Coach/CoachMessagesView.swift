import SwiftUI

/// The coach Messages tab, as the web's Messages list on one team: the team
/// chat and channels, then this staff member's private threads with families
/// and their groups. Threads are the family side's ThreadView, which shows the
/// staff parts (Email, Mark unread) from what the server says. Making and
/// changing channels, and sorting stray emails, are on the web for now.
struct CoachMessagesView: View {
    let me: Me
    let team: StaffTeam
    let switchTeam: (() -> Void)?
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: MessagesModel?
    @State private var path: [MessagesRoute] = []
    @State private var composing = false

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
            .navigationDestination(for: MessagesRoute.self) { route in
                switch route {
                case .conversation(let id):
                    ThreadView(conversationId: id, scope: .conversation, path: $path)
                        .onAppear { model?.markSeen(id) }
                case .replies(let id, let rootId):
                    ThreadView(conversationId: id, scope: .replies(rootId: rootId), path: $path)
                }
            }
        }
        .task {
            if model == nil { model = MessagesModel(app: app, source: .team(team.id)) }
            await model?.load()
        }
        .onChange(of: scenePhase) { _, now in
            if now == .active { Task { await model?.load() } }
        }
        .onChange(of: path) { _, now in
            if now.isEmpty { Task { await model?.load() } }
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

    private func list(_ model: MessagesModel) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                header(model)
                if model.emailsToSort > 0, let url = model.webPaths?.messages.flatMap(app.webURL) {
                    Link(destination: url) {
                        NoticeRow(systemImage: "tray.full", text: Self.toSort(model.emailsToSort), action: "Sort on the web")
                    }
                    .accessibilityIdentifier("emailsToSort")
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
                if model.sections.count < 2 {
                    Text("Private messages with families show up here. Start one with the pencil above.")
                        .font(.btSmall)
                        .foregroundStyle(Palette.muted)
                        .padding(.horizontal, 4)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .refreshable { await model.load() }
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
            if let url = model.webPaths?.newChannel.flatMap(app.webURL) {
                Link(destination: url) {
                    Image(systemName: "number")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("New channel, on the web")
            }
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
        .padding(.horizontal, 4)
    }
}

/// A line of news over the list, opening somewhere else.
private struct NoticeRow: View {
    let systemImage: String
    let text: String
    let action: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage).foregroundStyle(Palette.warning)
            VStack(alignment: .leading, spacing: 2) {
                Text(text).font(.btBodyStrong).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                Text(action).font(.btSmall).foregroundStyle(Palette.primary)
            }
            Spacer(minLength: 0)
            Image(systemName: "arrow.up.right").foregroundStyle(Palette.subtle)
        }
        .padding(16)
        .background(Palette.warningSoft, in: .rect(cornerRadius: 16))
    }
}
