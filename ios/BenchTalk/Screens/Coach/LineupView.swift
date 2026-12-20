import SwiftUI

/// Opens a game's lineup planner
nonisolated struct LineupRoute: Hashable, Sendable {
    let gameId: String
    /// Shown while the planner loads
    let title: String
}

/// The lineup planner (lineups.planner, screen coach-04-lineup), quarter by
/// quarter as on the web: tap a position to put a player there (a player
/// already on the field swaps), and each player's menu benches them, takes
/// them off, or marks them absent or injured for some quarters. Formations per
/// quarter, Copy a quarter, what changes going into each quarter, Share with
/// families (lineups.share-link) and Clear lineup. Every change answers with
/// the planner as it is now (docs/api/v1/README.md). The AI assistant and Game
/// day are on the web.
struct LineupView: View {
    let team: StaffTeam
    let route: LineupRoute
    /// Something changed: the screen behind this reloads
    let changed: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL
    @State private var page: LineupPage?
    @State private var loadError: String?
    @State private var actionError: String?
    @State private var busy = false
    @State private var quarter = 1
    @State private var picking: PositionPick?
    @State private var placing: PlayerPick?
    @State private var markingOut: PlayerPick?
    @State private var confirmingClear = false
    @State private var sharing: ShareTarget?

    var body: some View {
        content
            .background(ScreenGround())
            .navigationTitle(page?.game.title ?? route.title)
            .navigationBarTitleDisplayMode(.inline)
            .task { await load() }
            .toolbar {
                if let page {
                    ToolbarItem(placement: .primaryAction) { menu(page) }
                }
            }
            .sheet(item: $picking) { pick in
                if let page, let current = page.quarter(pick.quarter) {
                    PositionSheet(page: page, quarter: current, position: pick.position) { edit in await apply(edit) }
                }
            }
            .sheet(item: $placing) { pick in
                if let page, let current = page.quarter(pick.quarter), let player = page.player(pick.playerId) {
                    PlacePlayerSheet(page: page, quarter: current, player: player) { edit in await apply(edit) }
                }
            }
            .sheet(item: $markingOut) { pick in
                if let page, let player = page.player(pick.playerId) {
                    OutSheet(page: page, player: player, startQuarter: pick.quarter) { edit in await apply(edit) }
                }
            }
            .sheet(item: $sharing) { target in
                ShareLineupSheet(url: target.url, title: page?.game.title ?? route.title)
            }
            .alert("Clear the whole lineup?", isPresented: $confirmingClear) {
                Button("Clear lineup", role: .destructive) { Task { await apply(.clear) } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Every quarter's field and bench empty. Absences and formations stay.")
            }
    }

    @ViewBuilder
    private var content: some View {
        if let page, let current = page.quarter(quarter) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header(page)
                    QuarterPicker(quarter: $quarter, planned: page.plannedQuarters)
                    formationRow(page, current)
                    PitchView(page: page, quarter: current) { position in
                        picking = PositionPick(quarter: current.quarter, position: position)
                    }
                    .disabled(busy)
                    if let actionError { ErrorBanner(message: actionError) }
                    if let changes = current.changes, !changes.isEmpty {
                        ChangesCard(page: page, quarter: current, changes: changes)
                    }
                    PlayersCard(page: page, quarter: current, busy: busy, act: { edit in Task { await apply(edit) } },
                                place: { placing = PlayerPick(quarter: current.quarter, playerId: $0) },
                                markOut: { markingOut = PlayerPick(quarter: current.quarter, playerId: $0) })
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .refreshable { await load() }
        } else if let loadError {
            CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load the lineup", message: loadError) {
                Button { Task { await load() } } label: { Text("Try again") }
                    .buttonStyle(.btPrimary)
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func header(_ page: LineupPage) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text([ScheduleFormat.longDate(page.game.date), ScheduleFormat.time(page.game.time), page.game.field].compactMap(\.self).joined(separator: " · "))
                .font(.btSmall).foregroundStyle(Palette.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
            if page.game.cancelled {
                Chip(text: "Cancelled", tone: .danger)
            } else {
                Chip(text: page.progress, tone: page.progress == "Ready" ? .success : .neutral)
                    .accessibilityIdentifier("lineupProgress")
            }
        }
    }

    private func formationRow(_ page: LineupPage, _ current: LineupPage.Quarter) -> some View {
        Menu {
            ForEach(page.formations) { formation in
                Button {
                    Task { await apply(.formation(formation.index, quarter: current.quarter)) }
                } label: {
                    if formation.index == current.formation {
                        Label(formation.name, systemImage: "checkmark")
                    } else {
                        Text(formation.name)
                    }
                }
            }
        } label: {
            HStack {
                Text("Formation").font(.btLabel).foregroundStyle(Palette.muted)
                Spacer()
                Text(page.formation(of: current)?.name ?? "").font(.btLabel).foregroundStyle(Palette.ink)
                Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(Palette.subtle)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .raised(Palette.surface, in: .rect(cornerRadius: 14))
        }
        .disabled(busy)
        .accessibilityIdentifier("formationMenu")
    }

    private func menu(_ page: LineupPage) -> some View {
        Menu {
            if quarter > 1 {
                Button { Task { await apply(.copy(from: quarter - 1, to: quarter)) } } label: {
                    Label("Copy Q\(quarter - 1) into Q\(quarter)", systemImage: "doc.on.doc")
                }
            }
            if quarter < 4 {
                Button { Task { await apply(.copy(from: quarter, to: quarter + 1)) } } label: {
                    Label("Copy Q\(quarter) into Q\(quarter + 1)", systemImage: "doc.on.doc")
                }
            }
            if app.isOn(.lineupsShareLink) {
                Section {
                    if let url = page.shareUrl {
                        Button { sharing = ShareTarget(url: url) } label: {
                            Label("Share with families", systemImage: "square.and.arrow.up")
                        }
                        Button { Task { await share() } } label: {
                            Label("Make a new link", systemImage: "arrow.clockwise")
                        }
                    } else {
                        Button { Task { await share() } } label: {
                            Label("Share with families", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
            Section {
                if let url = app.webURL(page.webPath) {
                    Button { openURL(url) } label: {
                        Label("AI assistant and Game day on the web", systemImage: "safari")
                    }
                }
                Button(role: .destructive) { confirmingClear = true } label: {
                    Label("Clear lineup", systemImage: "trash")
                }
            }
        } label: {
            if busy {
                ProgressView()
            } else {
                Image(systemName: "ellipsis.circle").accessibilityLabel("More lineup actions")
            }
        }
        .accessibilityIdentifier("lineupMenu")
    }

    // MARK: Calls

    private func load() async {
        do {
            page = try await app.call { () async throws(APIFailure) in try await app.api.lineup(team.id, gameId: route.gameId) }
            loadError = nil
        } catch {
            if page == nil { loadError = error.message }
        }
    }

    /// One change; nil when it was made, else the reason, shown by the sheet that asked
    @discardableResult
    private func apply(_ edit: LineupEdit) async -> String? {
        busy = true
        actionError = nil
        defer { busy = false }
        do {
            let updated = try await app.call { () async throws(APIFailure) in
                try await app.api.editLineup(team.id, gameId: route.gameId, edit)
            }
            withAnimation(.snappy) { page = updated }
            changed()
            return nil
        } catch {
            actionError = error.message
            return error.message
        }
    }

    private func share() async {
        if await apply(.share) == nil, let url = page?.shareUrl {
            sharing = ShareTarget(url: url)
        }
    }
}

// MARK: What the sheets are for

struct PositionPick: Identifiable, Hashable {
    let quarter: Int
    let position: Int
    var id: String { "\(quarter)-\(position)" }
}

struct PlayerPick: Identifiable, Hashable {
    let quarter: Int
    let playerId: String
    var id: String { "\(quarter)-\(playerId)" }
}

struct ShareTarget: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

// MARK: Quarters

private struct QuarterPicker: View {
    @Binding var quarter: Int
    let planned: Set<Int>

    var body: some View {
        Picker("Quarter", selection: $quarter) {
            ForEach(1...4, id: \.self) { number in
                Text(planned.contains(number) ? "Q\(number) ✓" : "Q\(number)").tag(number)
                    .accessibilityLabel(planned.contains(number) ? "Quarter \(number), planned" : "Quarter \(number)")
            }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("quarterPicker")
    }
}

// MARK: The field

/// The field with the quarter's formation; the team's goal is at the bottom.
struct PitchView: View {
    let page: LineupPage
    let quarter: LineupPage.Quarter
    let tap: (Int) -> Void

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack {
                PitchMarkings()
                    .stroke(Palette.onPrimary.opacity(0.55), lineWidth: 1.5)
                ForEach(page.formation(of: quarter)?.positions ?? []) { position in
                    PositionMarker(page: page, quarter: quarter, position: position) { tap(position.number) }
                        .position(x: size.width * position.across / 100, y: size.height * position.down / 100)
                }
            }
        }
        .aspectRatio(0.74, contentMode: .fit)
        .background(
            LinearGradient(colors: [Palette.pitch, Palette.pitchDark], startPoint: .top, endPoint: .bottom),
            in: .rect(cornerRadius: 20)
        )
        .elevation()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Field, quarter \(quarter.quarter)")
    }
}

nonisolated private struct PitchMarkings: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let inset = rect.insetBy(dx: 10, dy: 10)
        path.addRoundedRect(in: inset, cornerSize: CGSize(width: 10, height: 10))
        path.move(to: CGPoint(x: inset.minX, y: inset.midY))
        path.addLine(to: CGPoint(x: inset.maxX, y: inset.midY))
        let radius = inset.width * 0.14
        path.addEllipse(in: CGRect(x: inset.midX - radius, y: inset.midY - radius, width: radius * 2, height: radius * 2))
        let boxW = inset.width * 0.56, boxH = inset.height * 0.14
        path.addRect(CGRect(x: inset.midX - boxW / 2, y: inset.minY, width: boxW, height: boxH))
        path.addRect(CGRect(x: inset.midX - boxW / 2, y: inset.maxY - boxH, width: boxW, height: boxH))
        let goalW = inset.width * 0.26, goalH = inset.height * 0.05
        path.addRect(CGRect(x: inset.midX - goalW / 2, y: inset.minY, width: goalW, height: goalH))
        path.addRect(CGRect(x: inset.midX - goalW / 2, y: inset.maxY - goalH, width: goalW, height: goalH))
        return path
    }
}

private struct PositionMarker: View {
    let page: LineupPage
    let quarter: LineupPage.Quarter
    let position: LineupPage.Position
    let tap: () -> Void

    private var player: LineupPage.Player? {
        quarter.field.first { $0.position == position.number }.flatMap { page.player($0.playerId) }
    }

    /// Coming on, or moving here, going into this quarter
    private var change: (icon: String, words: String)? {
        guard let player, let changes = quarter.changes else { return nil }
        if changes.comingOn.contains(where: { $0.playerId == player.id }) { return ("arrow.up", "coming on") }
        if changes.moving.contains(where: { $0.playerId == player.id }) { return ("arrow.left.arrow.right", "moving here") }
        return nil
    }

    var body: some View {
        Button(action: tap) {
            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    Text(position.abbreviation)
                        .font(.btCaption)
                        .foregroundStyle(player == nil ? Palette.onPrimary : Palette.ink)
                        .frame(width: 44, height: 44)
                        .background {
                            if player != nil {
                                Circle().fill(Palette.surface)
                            } else {
                                Circle().strokeBorder(Palette.onPrimary, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                            }
                        }
                    if let change {
                        Image(systemName: change.icon)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Palette.onPrimary)
                            .frame(width: 18, height: 18)
                            .background(Circle().fill(Palette.primary))
                            .offset(x: 4, y: -4)
                    }
                }
                Text(player.map { shortName($0.name) } ?? "Empty")
                    .font(.btCaption)
                    .foregroundStyle(Palette.onPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Palette.ink.opacity(player == nil ? 0.25 : 0.55), in: .capsule)
                    .frame(maxWidth: 76)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel([position.abbreviation, player?.name ?? "empty", change?.words].compactMap(\.self).joined(separator: ", "))
        .accessibilityHint(player == nil ? "Pick a player" : "Change who plays here")
        .accessibilityIdentifier("position-\(position.number)")
    }
}

/// "Ava Martinez" -> "Ava M.", as the web's field shows it
nonisolated func shortName(_ name: String) -> String {
    let parts = name.split(whereSeparator: \.isWhitespace)
    guard parts.count > 1, let first = parts.first, let initial = parts.last?.first else { return name }
    return "\(first) \(initial)."
}

// MARK: Changes

private struct ChangesCard: View {
    let page: LineupPage
    let quarter: LineupPage.Quarter
    let changes: LineupPage.Quarter.Changes

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("Changes from Q\(quarter.quarter - 1)").font(.btLabel).foregroundStyle(Palette.muted)
                    .accessibilityAddTraits(.isHeader)
                if !changes.comingOn.isEmpty {
                    line("Coming on", "arrow.up.circle", changes.comingOn.map { "\(name($0.playerId)) (\(page.label($0.position, in: quarter)))" })
                }
                if !changes.goingOff.isEmpty {
                    line("Going off", "arrow.down.circle", changes.goingOff.map { name($0.playerId) })
                }
                if !changes.moving.isEmpty, let previous = page.quarter(quarter.quarter - 1) {
                    line("Moving", "arrow.left.arrow.right.circle", changes.moving.map {
                        "\(name($0.playerId)) \(page.label($0.from, in: previous)) → \(page.label($0.to, in: quarter))"
                    })
                }
            }
            .padding(20)
        }
        .accessibilityIdentifier("lineupChanges")
    }

    private func name(_ id: String) -> String { page.player(id).map { shortName($0.name) } ?? "Someone" }

    private func line(_ title: String, _ icon: String, _ items: [String]) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.btSmall.weight(.semibold)).foregroundStyle(Palette.ink)
                Text(items.joined(separator: ", ")).font(.btSmall).foregroundStyle(Palette.muted)
            }
        } icon: {
            Image(systemName: icon).foregroundStyle(Palette.primary)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: Players

private struct PlayersCard: View {
    let page: LineupPage
    let quarter: LineupPage.Quarter
    let busy: Bool
    let act: (LineupEdit) -> Void
    let place: (String) -> Void
    let markOut: (String) -> Void

    var body: some View {
        let onField = quarter.field.compactMap { spot in page.player(spot.playerId).map { (spot.position, $0) } }
        let bench = quarter.bench.compactMap { page.player($0) }
        let unplaced = page.unplaced(in: quarter)
        let out = quarter.out.compactMap { entry in page.player(entry.playerId).map { (entry.reason, $0) } }
        VStack(alignment: .leading, spacing: 16) {
            if !unplaced.isEmpty {
                section("Still to place", count: unplaced.count, id: "unplaced") {
                    ForEach(unplaced) { player in row(player, detail: nil) }
                }
            }
            section("On the field", count: onField.count, id: "field") {
                if onField.isEmpty {
                    Text("Tap a position on the field to put a player there.")
                        .font(.btSmall).foregroundStyle(Palette.muted)
                        .padding(.horizontal, 20).padding(.vertical, 12)
                }
                ForEach(onField, id: \.1.id) { position, player in row(player, detail: page.label(position, in: quarter)) }
            }
            if !bench.isEmpty {
                section("Bench", count: bench.count, id: "bench") {
                    ForEach(bench) { player in row(player, detail: "Bench") }
                }
            }
            if !out.isEmpty {
                section("Out", count: out.count, id: "out") {
                    ForEach(out, id: \.1.id) { reason, player in row(player, detail: reason.label) }
                }
            }
        }
    }

    private func section(_ title: String, count: Int, id: String, @ViewBuilder rows: () -> some View) -> some View {
        Card {
            HStack {
                Text(title).font(.btLabel).foregroundStyle(Palette.muted).accessibilityAddTraits(.isHeader)
                Chip(text: "\(count)")
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("players-\(id)")
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 4)
            rows()
            Spacer().frame(height: 8)
        }
    }

    private func row(_ player: LineupPage.Player, detail: String?) -> some View {
        let spot = page.place(of: player.id, in: quarter)
        return Menu {
            switch spot {
            case .out:
                Button { act(.back(player.id, quarter: quarter.quarter)) } label: {
                    Label("Back for Q\(quarter.quarter)", systemImage: "arrow.uturn.backward")
                }
                Button { markOut(player.id) } label: { Label("Absent or injured…", systemImage: "cross.case") }
            case .field:
                Button { place(player.id) } label: { Label("Move to another position…", systemImage: "arrow.left.arrow.right") }
                Button { act(.bench(player.id, quarter: quarter.quarter)) } label: { Label("Bench", systemImage: "chair") }
                Button { act(.unplace(player.id, quarter: quarter.quarter)) } label: { Label("Take off the field", systemImage: "minus.circle") }
                Button { markOut(player.id) } label: { Label("Absent or injured…", systemImage: "cross.case") }
            case .bench:
                Button { place(player.id) } label: { Label("Put on a position…", systemImage: "sportscourt") }
                Button { act(.unplace(player.id, quarter: quarter.quarter)) } label: { Label("Take off the bench", systemImage: "minus.circle") }
                Button { markOut(player.id) } label: { Label("Absent or injured…", systemImage: "cross.case") }
            case .unplaced:
                Button { place(player.id) } label: { Label("Put on a position…", systemImage: "sportscourt") }
                Button { act(.bench(player.id, quarter: quarter.quarter)) } label: { Label("Bench", systemImage: "chair") }
                Button { markOut(player.id) } label: { Label("Absent or injured…", systemImage: "cross.case") }
            }
        } label: {
            LineupPlayerRow(player: player, detail: detail)
        }
        .disabled(busy)
        .accessibilityIdentifier("player-\(player.name)")
    }
}

/// A player with where they are and how many quarters they play.
struct LineupPlayerRow: View {
    let player: LineupPage.Player
    let detail: String?
    var trailing: String? = nil

    var body: some View {
        HStack(spacing: 12) {
            PlayerAvatar(name: player.name, photo: player.photoUrl, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(player.name).font(.btBodyStrong).foregroundStyle(Palette.ink)
                    if let number = player.jerseyNumber {
                        Text("#\(number)").font(.btSmall).foregroundStyle(Palette.subtle)
                    }
                }
                Text(subtitle).font(.btSmall).foregroundStyle(Palette.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let detail {
                Text(detail).font(.btLabel).foregroundStyle(Palette.ink)
            }
            if let trailing {
                Text(trailing).font(.btSmall).foregroundStyle(Palette.muted)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .frame(minHeight: 52)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        var parts = ["Plays \(player.quartersOn) of 4"]
        if !player.positions.isEmpty { parts.append("Likes \(player.positions.joined(separator: ", "))") }
        return parts.joined(separator: " · ")
    }
}
