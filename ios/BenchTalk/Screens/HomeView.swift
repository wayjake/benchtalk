import SwiftUI

/// Signed in, until the coach side is built: where to start, from /me.
/// "Coaching" lists the teams in `staff` (each opens a placeholder until
/// Phase 2), "Your family" the kids in `family`, which open the family side.
struct HomeView: View {
    let me: Me
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(me.user.firstName.map { "Hi, \($0)" } ?? "Hi there")
                            .font(.btDisplay)
                            .foregroundStyle(Palette.ink)
                            .accessibilityAddTraits(.isHeader)
                        Text("Where do you want to start?")
                            .font(.btBody)
                            .foregroundStyle(Palette.muted)
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 8)

                    if model.updateAvailable { UpdateAvailableCard() }

                    if !me.staff.isEmpty {
                        Section(title: "Coaching") {
                            ForEach(me.staff) { team in
                                NavigationLink(value: Pick.staff(teamCode: team.code)) {
                                    PickRow(title: team.name, detail: team.detail, tile: InitialsTile(name: team.name))
                                }
                            }
                        }
                    }

                    if !me.family.isEmpty {
                        Section(title: "Your family") {
                            ForEach(me.family) { kid in
                                if model.canSwitchSides {
                                    Button { model.show(.family) } label: {
                                        PickRow(title: kid.title, detail: kid.detail, tile: InitialsTile(name: kid.name, round: true))
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    NavigationLink(value: Pick.family(playerId: kid.playerId, teamCode: kid.teamCode)) {
                                        PickRow(title: kid.title, detail: kid.detail, tile: InitialsTile(name: kid.name, round: true))
                                    }
                                }
                            }
                        }
                    }

                    ConnectionCard(me: me)

                    Button("Sign out") { Task { await model.signOut() } }
                        .buttonStyle(.btRaised)
                        .padding(.top, 8)
                        .accessibilityIdentifier("signOut")

                    if !me.staff.isEmpty && !me.family.isEmpty {
                        Text("You can switch between coaching and your family any time from here.")
                            .font(.btCaption)
                            .foregroundStyle(Palette.subtle)
                            .frame(maxWidth: .infinity)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(ScreenGround())
            .refreshable { await model.refresh() }
            .toolbar {
                // The lockup sits on the bar itself, not in a glass button.
                ToolbarItem(placement: .topBarLeading) { Lockup(tile: 32).fixedSize() }
                    .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .topBarTrailing) { AccountMenu(me: me) }
            }
            .navigationDestination(for: Pick.self) { pick in
                PickedView(pick: pick, me: me)
            }
        }
    }

    private struct Section<Content: View>: View {
        let title: String
        @ViewBuilder var content: Content

        var body: some View {
            Card {
                Text(title)
                    .font(.btLabel)
                    .foregroundStyle(Palette.muted)
                    .padding(.horizontal, 20)
                    .padding(.top, 14)
                    .padding(.bottom, 4)
                    .accessibilityAddTraits(.isHeader)
                content
            }
        }
    }
}

/// A row in a card: a tile, a title and a line under it, a chevron.
struct PickRow<Tile: View>: View {
    let title: String
    let detail: String
    let tile: Tile

    var body: some View {
        HStack(spacing: 12) {
            tile
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.btBodyStrong).foregroundStyle(Palette.ink)
                if !detail.isEmpty {
                    Text(detail).font(.btSmall).foregroundStyle(Palette.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Palette.subtle)
                .accessibilityHidden(true)
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .frame(minHeight: 44)
        .contentShape(.rect)
    }
}

extension StaffTeam {
    /// "U12 · 9v9 · Fall 2026 · Owner"
    var detail: String {
        [ageGroup, format, season, isOwner == true ? "Owner" : nil]
            .compactMap { $0?.isEmpty == false ? $0 : nil }
            .joined(separator: " · ")
    }
}

extension FamilyKid {
    /// "Mia Kim · #7"
    var title: String { jerseyNumber.map { "\(name) · #\($0)" } ?? name }

    /// "Riverside Rockets", and the last day for a guest.
    var detail: String {
        guard let guestUntil, let day = APIDate.day(guestUntil) else {
            return teamName
        }
        return "\(teamName) · Guest until \(day.formatted(.dateTime.month(.abbreviated).day()))"
    }
}

/// The menu, top right: switching sides, Settings, the legal links, signing out.
struct AccountMenu: View {
    var me: Me?
    @Environment(AppModel.self) private var model
    @State private var showingBlocked = false
    @State private var showingSettings = false

    var body: some View {
        Menu {
            if let me, !me.staff.isEmpty, !me.family.isEmpty, model.canSwitchSides {
                Section {
                    if model.side(for: me) == .family {
                        Button { model.show(.staff) } label: { Label("Switch to coaching", systemImage: "arrow.left.arrow.right") }
                    } else {
                        Button { model.show(.family) } label: { Label("Switch to your family", systemImage: "figure.2.and.child.holdinghands") }
                    }
                }
            }
            if model.isOn(.accountSettings), me != nil {
                Section {
                    Button { showingSettings = true } label: { Label("Settings", systemImage: "gearshape") }
                }
            } else if model.isOn(.messagesReportBlock), me != nil {
                Section {
                    Button { showingBlocked = true } label: { Label("Blocked people", systemImage: "hand.raised.slash") }
                }
            }
            if let links = model.config?.links {
                Section {
                    if let url = links.privacy { Link(destination: url) { Label("Privacy policy", systemImage: "hand.raised") } }
                    if let url = links.terms { Link(destination: url) { Label("Terms", systemImage: "doc.text") } }
                    if let url = links.support { Link(destination: url) { Label("Help and support", systemImage: "questionmark.circle") } }
                }
            }
            Section {
                Button(role: .destructive) {
                    Task { await model.signOut() }
                } label: {
                    Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right")
                }
            }
        } label: {
            Image(systemName: "line.3.horizontal")
                .accessibilityLabel("Menu")
        }
        .sheet(isPresented: $showingBlocked) { BlockedPeopleView() }
        .sheet(isPresented: $showingSettings) { SettingsView() }
        // A tapped notification opens what it's about, so these get out of the way
        .onChange(of: model.push.pending) { _, route in
            if route != nil {
                showingSettings = false
                showingBlocked = false
            }
        }
    }
}

/// What the app knows about the server and this device: for checking a
/// build against a server, until the real screens arrive.
struct ConnectionCard: View {
    let me: Me
    @Environment(AppModel.self) private var model

    private var rows: [(String, String)] {
        var rows = [("Server", model.config?.api.map { "API v\($0.version)" } ?? "Unknown")]
        rows.append(("This app", model.client.label))
        if let features = model.config?.features {
            rows.append(("Features on", "\(features.onCount) of \(features.values.count)"))
        }
        if let expires = model.tokenExpires {
            rows.append(("Signed in on this \(APIClient.deviceName) until", expires.formatted(date: .abbreviated, time: .omitted)))
        }
        #if DEBUG
        rows.append(("Talking to", model.client.apiBase.absoluteString))
        #endif
        return rows
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Connection").font(.btBodyStrong).foregroundStyle(Palette.ink)
                Spacer()
                if model.updateAvailable {
                    Chip(text: "Update available", tone: .warning, systemImage: "arrow.down.circle")
                } else {
                    Chip(text: "Up to date", tone: .success, systemImage: "checkmark")
                }
            }
            .padding(.bottom, 6)
            ForEach(rows, id: \.0) { label, value in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(label).foregroundStyle(Palette.muted)
                    Spacer(minLength: 8)
                    Text(value).font(.btLabel).foregroundStyle(Palette.ink).monospacedDigit().multilineTextAlignment(.trailing)
                }
                .font(.btSmall)
                .padding(.vertical, 3)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .background(Palette.surface, in: .rect(cornerRadius: 20))
        .elevation(1)
    }
}

/// A newer build is out; this one still works.
struct UpdateAvailableCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.down.app").font(.title2).foregroundStyle(Palette.primary).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("A new version is out").font(.btBodyStrong).foregroundStyle(Palette.ink)
                Text("Update when you have a minute.").font(.btSmall).foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 0)
            if let store = model.config?.client.storeUrl {
                Link("Update", destination: store).font(.btLabel).frame(minHeight: 44)
            }
        }
        .padding(16)
        .background(Palette.primarySoft, in: .rect(cornerRadius: 20))
    }
}

/// Where a pick will lead. Until that side is built it says so and opens the
/// same place on the web, and the app remembers the pick for next time.
struct PickedView: View {
    let pick: Pick
    let me: Me
    @Environment(AppModel.self) private var model

    private var title: String {
        switch pick {
        case .staff(let code): me.staff.first { $0.code == code }?.name ?? "Your team"
        case .family(let player, let code): me.family.first { $0.playerId == player && $0.teamCode == code }?.title ?? "Your family"
        }
    }

    private var webURL: URL {
        switch pick {
        case .staff(let code): model.client.apiBase.appending(path: "dashboard/team/\(code)")
        case .family: model.client.apiBase.appending(path: "family")
        }
    }

    private var message: String {
        switch pick {
        case .staff: "Coaching in the app comes after the family side: schedule, messages, roster and finances. Until then, everything is on the web."
        case .family: "The schedule with RSVPs, messages, the feed, to-dos and finances are coming to the app next. Until then, they're on the web."
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(title)
                    .font(.btDisplay)
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Card {
                    VStack(alignment: .leading, spacing: 16) {
                        Chip(text: "On its way", tone: .primary)
                        Text(message).font(.btBody).foregroundStyle(Palette.ink)
                        Link(destination: webURL) {
                            Label("Open on the web", systemImage: "safari")
                        }
                        .buttonStyle(.btPrimary)
                    }
                    .padding(20)
                }
            }
            .padding(16)
        }
        .background(ScreenGround())
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { model.lastPick = pick }
    }
}

/// Signed in, but on no team's staff and with no kids yet.
struct NothingYetView: View {
    let me: Me
    @Environment(AppModel.self) private var model
    @State private var checking = false

    var body: some View {
        CenteredMessage(
            systemImage: "person.crop.circle.badge.questionmark",
            title: "Nothing here yet",
            message: "You're signed in as \(me.user.email), but no team has you on its roster or staff yet. Ask your coach to add this email, or start a team of your own."
        ) {
            Button {
                Task {
                    checking = true
                    await model.refresh()
                    checking = false
                }
            } label: {
                BusyLabel(title: "Check again", busy: checking)
            }
            .buttonStyle(.btPrimary)
            Link("Start a team", destination: model.client.apiBase.appending(path: "user/signup"))
                .buttonStyle(.btRaised)
            Button("Sign out") { Task { await model.signOut() } }
                .buttonStyle(.btQuiet)
        }
    }
}
