import SwiftUI

@main
struct BenchTalkApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()

    init() {
        #if DEBUG
        // UI tests start from a clean install: signed out, welcome not seen.
        if ProcessInfo.processInfo.arguments.contains("-resetState") {
            KeychainTokenStore().clear()
            if let domain = Bundle.main.bundleIdentifier {
                UserDefaults.standard.removePersistentDomain(forName: domain)
            }
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(Palette.primary)
        }
    }
}

/// Picks the screen from the model's phase, and refreshes /config and /me
/// whenever the app comes back to the foreground.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            if !model.launched {
                LaunchView().transition(.opacity)
            } else {
                switch model.phase {
                case .launching:
                    LaunchView()
                case .unreachable:
                    UnreachableView()
                case .updateRequired(let info):
                    UpdateRequiredView(info: info)
                case .signedOut:
                    SignedOutFlow()
                case .signedIn(let me):
                    if me.isEmpty {
                        NothingYetView(me: me)
                    } else if model.side(for: me) == .family, model.isOn(.scheduleFamily) {
                        FamilyHome(me: me)
                    } else {
                        HomeView(me: me)
                    }
                }
            }
        }
        .animation(.easeOut(duration: 0.35), value: model.launched)
        .alert(model.notice ?? "", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })) {
            Button("OK", role: .cancel) {}
        }
        .task {
            #if DEBUG
            // UI tests open a link the way a tap in Mail would (-openLink <url>)
            let arguments = ProcessInfo.processInfo.arguments
            if let at = arguments.firstIndex(of: "-openLink"), at + 1 < arguments.count, let url = URL(string: arguments[at + 1]) {
                model.open(url)
            }
            #endif
            await model.start()
        }
        // A Universal Link: a family's invite (/join/<code>)
        .onOpenURL { model.open($0) }
        .sheet(item: Binding(
            get: { model.launched && showsInvites ? model.pendingInvite : nil },
            set: { if $0 == nil { model.pendingInvite = nil } }
        )) { invite in
            if model.isOn(.authJoinInvite) {
                InviteSheet(code: invite.code)
                    .environment(model)
            } else {
                WebPageSheet(url: invite.url).ignoresSafeArea()
            }
        }
        .onChange(of: scenePhase) { _, now in
            if now == .active, model.launched { Task { await model.refresh() } }
        }
        // A tapped notification FamilyHome can't show (the coach side, or a
        // page the app doesn't have) opens on the web
        .onChange(of: model.push.pending, initial: true) { _, route in
            guard let route, model.launched else { return }
            if case .web(let path) = route {
                open(path)
            } else if !showsFamily {
                open(path(of: route))
            }
        }
        .onChange(of: model.launched) { _, launched in
            if launched, let route = model.push.pending, !showsFamily || route.tab == nil {
                if case .web(let path) = route { open(path) } else { open(path(of: route)) }
            }
        }
    }

    /// Not over the update or can't-connect screens: the invite needs the server.
    private var showsInvites: Bool {
        switch model.phase {
        case .signedOut, .signedIn: true
        default: false
        }
    }

    private var showsFamily: Bool {
        guard case .signedIn(let me) = model.phase else { return false }
        return !me.isEmpty && model.side(for: me) == .family && model.isOn(.scheduleFamily)
    }

    private func path(of route: PushRoute) -> String {
        switch route {
        case .schedule: "/family"
        case .messages(let id, _): id.map { "/family/messages/\($0)" } ?? "/family/messages"
        case .feed(let id): id.map { "/family/feed/\($0)" } ?? "/family/feed"
        case .todo: "/family/todo"
        case .finances: "/family/finances"
        case .web(let path): path
        }
    }

    private func open(_ path: String) {
        model.push.pending = nil
        guard var parts = URLComponents(url: model.client.apiBase, resolvingAgainstBaseURL: false),
              let target = URLComponents(string: path) else { return }
        parts.path = target.path
        parts.query = target.query
        parts.fragment = target.fragment
        if let url = parts.url { UIApplication.shared.open(url) }
    }
}
