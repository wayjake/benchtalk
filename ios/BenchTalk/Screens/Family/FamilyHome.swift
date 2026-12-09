import SwiftUI

/// The family side (Decision 6): Schedule · Messages · Feed · To do ·
/// Finances, with Settings under the menu. Every tab is built; while one's
/// feature is switched off (/config) it says it's coming and opens the same
/// page on the web.
struct FamilyHome: View {
    let me: Me
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    /// Kept here so the tabs' badges (unread, still to do) show before the tab is opened.
    @State private var messages: MessagesModel?
    @State private var todo: TodoModel?

    var body: some View {
        TabView {
            Tab("Schedule", systemImage: "calendar") {
                ScheduleView(me: me)
            }
            Tab("Messages", systemImage: "bubble.left") {
                if app.isOn(.messagesInbox), let messages {
                    MessagesView(me: me, model: messages)
                } else {
                    ComingTab(me: me, title: "Messages", systemImage: "bubble.left", path: "family/messages",
                              message: "The team chat and your messages with the coaches are coming to the app next. Until then, they're on the web.")
                }
            }
            .badge(messages?.unread ?? 0)
            Tab("Feed", systemImage: "photo.on.rectangle") {
                if app.isOn(.feedView) {
                    FeedView(me: me)
                } else {
                    ComingTab(me: me, title: "Feed", systemImage: "photo.on.rectangle", path: "family/feed",
                              message: "The team's photos and videos are coming to the app soon. Until then, they're on the web.")
                }
            }
            Tab("To do", systemImage: "checklist") {
                if app.isOn(.tasksFamily), let todo {
                    TodoView(me: me, model: todo)
                } else {
                    ComingTab(me: me, title: "To do", systemImage: "checklist", path: "family/todo",
                              message: "What the coaches need from you is coming to the app soon. Until then, it's on the web.")
                }
            }
            .badge(todo?.open ?? 0)
            Tab("Finances", systemImage: "creditcard") {
                if app.isOn(.financesFamily) {
                    FinancesView(me: me)
                } else {
                    ComingTab(me: me, title: "Finances", systemImage: "creditcard", path: "family/finances",
                              message: "What you owe and paying with Venmo or Zelle are coming to the app soon. Until then, they're on the web.")
                }
            }
        }
        .task {
            if app.isOn(.tasksFamily), todo == nil { todo = TodoModel(app: app) }
            if app.isOn(.messagesInbox), messages == nil { messages = MessagesModel(app: app) }
            await messages?.load()
            await todo?.load()
        }
        // The badges stay current whichever tab is open (there's no push yet)
        .onChange(of: scenePhase) { _, now in
            guard now == .active else { return }
            Task {
                await messages?.load()
                await todo?.load()
            }
        }
    }
}

/// A tab that isn't in the app yet: what it will hold, and the web page now.
struct ComingTab: View {
    let me: Me
    let title: String
    let systemImage: String
    let path: String
    let message: String
    @Environment(AppModel.self) private var app

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(title)
                        .font(.btDisplay)
                        .foregroundStyle(Palette.ink)
                        .padding(.horizontal, 4)
                        .padding(.top, 8)
                        .accessibilityAddTraits(.isHeader)
                    Card {
                        VStack(alignment: .leading, spacing: 16) {
                            Chip(text: "On its way", tone: .primary, systemImage: systemImage)
                            Text(message).font(.btBody).foregroundStyle(Palette.ink)
                            Link(destination: app.client.apiBase.appending(path: path)) {
                                Label("Open on the web", systemImage: "safari")
                            }
                            .buttonStyle(.btPrimary)
                        }
                        .padding(20)
                    }
                }
                .padding(.horizontal, 16)
            }
            .background(ScreenGround())
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Lockup(tile: 32).fixedSize() }
                    .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .topBarTrailing) { AccountMenu(me: me) }
            }
        }
    }
}
