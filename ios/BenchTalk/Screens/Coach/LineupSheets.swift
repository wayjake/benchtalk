import SwiftUI

// The lineup planner's sheets (LineupView): who plays a position, where a
// player goes, absent or injured for some quarters, and the link for families.
// Each hands its change to the planner, which sends it and answers with the
// reason when the server refuses it.

/// Tapped a position: pick who plays there. A player already on the field
/// swaps with whoever is here.
struct PositionSheet: View {
    let page: LineupPage
    let quarter: LineupPage.Quarter
    let position: Int
    let apply: (LineupEdit) async -> String?
    @Environment(\.dismiss) private var dismiss
    @State private var working = false
    @State private var error: String?

    private var label: String { page.label(position, in: quarter) }
    private var holder: LineupPage.Player? {
        quarter.field.first { $0.position == position }.flatMap { page.player($0.playerId) }
    }

    var body: some View {
        NavigationStack {
            List {
                if let error {
                    Section { ErrorBanner(message: error).listRowInsets(EdgeInsets()) }
                }
                if let holder {
                    Section("Playing \(label) now") {
                        LineupPlayerRow(player: holder, detail: nil).listRowInsets(EdgeInsets())
                        Button("Bench \(shortName(holder.name))") { run(.bench(holder.id, quarter: quarter.quarter)) }
                        Button("Take \(shortName(holder.name)) off the field") { run(.unplace(holder.id, quarter: quarter.quarter)) }
                    }
                }
                group("Still to place", page.unplaced(in: quarter), trailing: { _ in nil })
                group("Bench", quarter.bench.compactMap { page.player($0) }, trailing: { _ in "Bench" })
                group("On the field", quarter.field.filter { $0.position != position }.compactMap { page.player($0.playerId) }, trailing: { player in
                    let from = quarter.field.first { $0.playerId == player.id }?.position
                    return holder == nil ? page.label(from, in: quarter) : "Swap from \(page.label(from, in: quarter))"
                })
                group("Out", quarter.out.compactMap { page.player($0.playerId) }, trailing: { player in
                    quarter.out.first { $0.playerId == player.id }?.reason.label
                })
            }
            .listStyle(.insetGrouped)
            .disabled(working)
            .navigationTitle("\(label) · Q\(quarter.quarter)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                if working { ToolbarItem(placement: .confirmationAction) { ProgressView() } }
            }
        }
        .presentationDetents([.large])
    }

    @ViewBuilder
    private func group(_ title: String, _ players: [LineupPage.Player], trailing: @escaping (LineupPage.Player) -> String?) -> some View {
        if !players.isEmpty {
            Section(title) {
                ForEach(players) { player in
                    Button {
                        run(.assign(player.id, to: position, quarter: quarter.quarter))
                    } label: {
                        LineupPlayerRow(player: player, detail: nil, trailing: trailing(player))
                    }
                    .listRowInsets(EdgeInsets())
                    .accessibilityIdentifier("pick-\(player.name)")
                }
            }
        }
    }

    private func run(_ edit: LineupEdit) {
        Task {
            working = true
            error = await apply(edit)
            working = false
            if error == nil { dismiss() }
        }
    }
}

/// A player's "Put on a position": the quarter's positions and who's on each.
struct PlacePlayerSheet: View {
    let page: LineupPage
    let quarter: LineupPage.Quarter
    let player: LineupPage.Player
    let apply: (LineupEdit) async -> String?
    @Environment(\.dismiss) private var dismiss
    @State private var working = false
    @State private var error: String?

    var body: some View {
        let positions = page.formation(of: quarter)?.positions ?? []
        let current = quarter.field.first { $0.playerId == player.id }?.position
        NavigationStack {
            List {
                if let error {
                    Section { ErrorBanner(message: error).listRowInsets(EdgeInsets()) }
                }
                if !player.positions.isEmpty {
                    Section { Text("Likes \(player.positions.joined(separator: ", "))").foregroundStyle(Palette.muted) }
                }
                Section("Positions in \(page.formation(of: quarter)?.name ?? "this formation")") {
                    ForEach(positions) { position in
                        let holder = quarter.field.first { $0.position == position.number }.flatMap { page.player($0.playerId) }
                        Button {
                            Task {
                                working = true
                                error = await apply(.assign(player.id, to: position.number, quarter: quarter.quarter))
                                working = false
                                if error == nil { dismiss() }
                            }
                        } label: {
                            HStack {
                                Text(position.abbreviation).font(.btBodyStrong).foregroundStyle(Palette.ink)
                                    .frame(width: 52, alignment: .leading)
                                Text(holderText(holder, current: current))
                                    .font(.btSmall).foregroundStyle(Palette.muted)
                                Spacer()
                                if position.number == current { Image(systemName: "checkmark").foregroundStyle(Palette.primary) }
                            }
                            .frame(minHeight: 44)
                            .contentShape(.rect)
                        }
                        .disabled(position.number == current)
                        .accessibilityIdentifier("place-\(position.number)")
                    }
                }
            }
            .disabled(working)
            .navigationTitle("\(shortName(player.name)) · Q\(quarter.quarter)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                if working { ToolbarItem(placement: .confirmationAction) { ProgressView() } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func holderText(_ holder: LineupPage.Player?, current: Int?) -> String {
        guard let holder else { return "Empty" }
        if holder.id == player.id { return "Here now" }
        return current == nil ? "\(holder.name) (comes off)" : "\(holder.name) (swaps)"
    }
}

/// Absent or injured, and for which quarters.
struct OutSheet: View {
    let page: LineupPage
    let player: LineupPage.Player
    let startQuarter: Int
    let apply: (LineupEdit) async -> String?
    @Environment(\.dismiss) private var dismiss
    @State private var reason: OutReason = .absent
    @State private var quarters: Set<Int>
    @State private var working = false
    @State private var error: String?

    init(page: LineupPage, player: LineupPage.Player, startQuarter: Int, apply: @escaping (LineupEdit) async -> String?) {
        self.page = page
        self.player = player
        self.startQuarter = startQuarter
        self.apply = apply
        // From this quarter to the end of the game, the usual case
        _quarters = State(initialValue: Set(startQuarter...4))
        let current = page.quarter(startQuarter).flatMap { quarter in quarter.out.first { $0.playerId == player.id } }
        _reason = State(initialValue: current?.reason == .injured ? .injured : .absent)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Why", selection: $reason) {
                        Text("Absent").tag(OutReason.absent)
                        Text("Injured").tag(OutReason.injured)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("outReason")
                }
                Section {
                    ForEach(1...4, id: \.self) { number in
                        Toggle("Quarter \(number)", isOn: Binding {
                            quarters.contains(number)
                        } set: { on in
                            if on { quarters.insert(number) } else { quarters.remove(number) }
                        })
                        .accessibilityIdentifier("outQuarter-\(number)")
                    }
                } header: {
                    Text("Out for")
                } footer: {
                    Text("They come off the field and the bench in those quarters.")
                }
                if let error {
                    Section { ErrorBanner(message: error).listRowInsets(EdgeInsets()) }
                }
            }
            .navigationTitle(shortName(player.name))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task {
                            working = true
                            error = await apply(.out(player.id, quarters: Array(quarters), reason: reason))
                            working = false
                            if error == nil { dismiss() }
                        }
                    } label: {
                        if working { ProgressView() } else { Text("Save") }
                    }
                    .disabled(working || quarters.isEmpty)
                    .accessibilityIdentifier("saveOut")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// The public link: anyone with it sees the lineup for 24 hours, without signing in.
struct ShareLineupSheet: View {
    let url: URL
    let title: String
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Anyone with this link sees the lineup, without signing in. It works for 24 hours.")
                    .font(.btBody).foregroundStyle(Palette.muted)
                Text(url.absoluteString)
                    .font(.btSmall).foregroundStyle(Palette.ink)
                    .textSelection(.enabled)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Palette.surface2, in: .rect(cornerRadius: 12))
                    .accessibilityIdentifier("shareUrl")
                ShareLink(item: url, subject: Text("Lineup \(title)"), message: Text("Lineup \(title)")) {
                    Label("Share", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                }
                .buttonStyle(.btPrimary)
                Button {
                    UIPasteboard.general.url = url
                    copied = true
                } label: {
                    Label(copied ? "Copied" : "Copy link", systemImage: copied ? "checkmark" : "doc.on.doc").frame(maxWidth: .infinity)
                }
                .buttonStyle(.btRaised)
                Spacer()
            }
            .padding(20)
            .navigationTitle("Share with families")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium])
    }
}
