import SwiftUI

@main
struct BenchTalkApp: App {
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
        .task { await model.start() }
        .onChange(of: scenePhase) { _, now in
            if now == .active, model.launched { Task { await model.refresh() } }
        }
    }
}
