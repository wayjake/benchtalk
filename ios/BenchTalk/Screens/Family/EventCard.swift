import SwiftUI

// One game or practice on the family schedule (screen family-01-schedule in
// the UX flows, FamilySchedule in the native drafts). The next game is the
// same card on plum (`hero`); the rest are white.

/// The colours a card's text and controls use: plum hero or white card.
struct CardInk {
    let ink: Color
    let muted: Color
    let hero: Bool

    static let card = CardInk(ink: Palette.ink, muted: Palette.muted, hero: false)
    static let onHero = CardInk(ink: Palette.onGame, muted: Palette.onGame.opacity(0.88), hero: true)
}

struct EventCard: View {
    let event: ScheduleEvent
    let kids: [ScheduleKid]
    let today: String
    /// The team's name, when the family has kids on more than one team.
    let teamName: String?
    var hero = false
    let rsvpOn: Bool
    let jobsOn: Bool
    let model: ScheduleModel

    private var ink: CardInk { hero ? .onHero : .card }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                DateTile(iso: event.date, kind: event.type == .game ? .game : .practice, onHero: hero)
                summary
            }
            .padding(hero ? 18 : 16)
            .accessibilityElement(children: .combine)

            if jobsOn, !event.jobs.isEmpty {
                JobsSection(event: event, ink: ink, model: model)
            }
            if rsvpOn, !event.cancelled, !event.players.isEmpty {
                RSVPSection(event: event, kids: kids, ink: ink, model: model)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if hero {
                RoundedRectangle(cornerRadius: 24)
                    .fill(LinearGradient(colors: [Palette.game, Palette.game.mix(with: Palette.ink, by: 0.2)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .shadow(color: Palette.game.opacity(0.35), radius: 18, y: 12)
            } else {
                // The card's kind as an edge, so it reads as one event top to bottom (as on the web)
                HStack(spacing: 0) {
                    (event.type == .game ? Palette.game : Palette.practice).frame(width: 4)
                    Palette.surface
                }
                .clipShape(.rect(cornerRadius: 20))
                .raised(Palette.surface, in: .rect(cornerRadius: 20))
                .accessibilityHidden(true)
            }
        }
        .opacity(event.cancelled ? 0.75 : 1)
    }

    // MARK: Summary

    private var summary: some View {
        VStack(alignment: .leading, spacing: 4) {
            badges
            Text(event.type == .game ? event.title : ScheduleFormat.longDate(event.date))
                .font(.btTitle)
                .foregroundStyle(ink.ink)
                .strikethrough(event.cancelled)
            VStack(alignment: .leading, spacing: 3) {
                if let was = event.change(.date)?.was {
                    detail("calendar") { WasNow(was: ScheduleFormat.shortDate(was), now: ScheduleFormat.shortDate(event.date), ink: ink) }
                } else if event.type == .game {
                    detail("calendar") { Text(ScheduleFormat.longDate(event.date)) }
                }
                detail("clock") { timeLine }
                if event.arriveBy != nil || event.change(.arriveBy) != nil {
                    detail("timer") { arriveLine.font(.btLabel).foregroundStyle(ink.ink) }
                }
                if event.location != nil || event.change(.location) != nil {
                    detail("mappin.and.ellipse") { placeLine }
                }
                if let tournament = event.tournament {
                    detail("trophy") { Text("Part of \(tournament.name)") }
                }
                if let notes = event.notes, !notes.isEmpty {
                    detail("note.text") { Text(notes) }
                }
            }
            .font(.btSmall)
            .foregroundStyle(ink.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var badges: some View {
        FlowRow {
            Label(event.type == .game ? "Game" : "Practice", systemImage: event.type == .game ? "soccerball" : "figure.run")
                .font(.btCaption)
                .textCase(.uppercase)
                .foregroundStyle(hero ? ink.ink : (event.type == .game ? Palette.game : Palette.practice))
            if let teamName { Text(teamName).font(.btCaption).foregroundStyle(ink.muted) }
            if event.type == .game, let side = event.homeAway, side != .unknown {
                Chip(text: side == .home ? "Home" : "Away")
            }
            if event.cancelled {
                Chip(text: "Cancelled", tone: .danger)
            } else if let soon = ScheduleFormat.relative(event.date, today: today) {
                Chip(text: soon, tone: .primary)
            }
            if !event.changes.isEmpty { Chip(text: "Changed", tone: .warning) }
        }
    }

    private func detail<Content: View>(_ symbol: String, @ViewBuilder _ content: () -> Content) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: symbol).imageScale(.small).frame(width: 16).accessibilityHidden(true)
            content().frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private var timeLine: some View {
        let now = ScheduleFormat.eventTime(event.type, start: event.time, end: event.endTime) ?? "Time TBD"
        if let change = event.change(.time) {
            WasNow(was: ScheduleFormat.eventTime(event.type, start: change.was, end: change.wasEnd) ?? "Time TBD", now: now, ink: ink)
        } else {
            Text(now)
        }
    }

    @ViewBuilder private var arriveLine: some View {
        let now = ScheduleFormat.time(event.arriveBy)
        if let change = event.change(.arriveBy) {
            if let now {
                WasNow(prefix: "Arrive by", was: ScheduleFormat.time(change.was), now: now, ink: ink)
            } else if let was = ScheduleFormat.time(change.was) {
                Text("Arrive by \(was)").strikethrough().accessibilityLabel("No arrival time now, was \(was)")
            }
        } else if let now {
            Text("Arrive by \(now)")
        }
    }

    @ViewBuilder private var placeLine: some View {
        let now = event.location ?? "Place to be set"
        if let change = event.change(.location) {
            WasNow(was: change.was, now: now, ink: ink)
        } else if let url = mapsURL(now) {
            Link(destination: url) { Text(now).underline() }
                .foregroundStyle(ink.muted)
                .accessibilityHint("Opens Maps")
        } else {
            Text(now)
        }
    }
}

/// Apple Maps searching for a place's name.
func mapsURL(_ place: String) -> URL? {
    var parts = URLComponents(string: "https://maps.apple.com/")
    parts?.queryItems = [URLQueryItem(name: "q", value: place)]
    return parts?.url
}

/// The old value crossed out beside the new one, highlighted: a detail that
/// changed since families last planned around it.
struct WasNow: View {
    var prefix: String?
    let was: String?
    let now: String
    let ink: CardInk

    var body: some View {
        FlowRow(spacing: 6) {
            if let prefix { Text(prefix) }
            if let was { Text(was).strikethrough().foregroundStyle(ink.muted) }
            Text(now)
                .font(.btLabel)
                .foregroundStyle(ink.hero ? Palette.ink : Palette.warning)
                .padding(.horizontal, 4)
                .background(ink.hero ? Palette.surface : Palette.warningSoft, in: .rect(cornerRadius: 4))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([prefix, now, was.map { "changed from \($0)" }].compactMap(\.self).joined(separator: " "))
    }
}

// MARK: Date tile

/// The day and date in a tile coloured by what the event is (game plum,
/// practice teal); the label beside it also says it, so colour is never alone.
struct DateTile: View {
    enum Kind { case game, practice, other }
    let iso: String
    let kind: Kind
    var onHero = false

    var body: some View {
        VStack(spacing: 0) {
            Text(ScheduleFormat.weekdayShort(iso)).font(.btCaption)
            Text(ScheduleFormat.dayOfMonth(iso)).font(.btTileDay)
        }
        .foregroundStyle(foreground)
        .frame(width: 52, height: 60)
        .background {
            if kind == .game && !onHero {
                RoundedRectangle(cornerRadius: 12).fill(fill).shadow(color: Palette.game.opacity(0.4), radius: 6, y: 4)
            } else {
                RoundedRectangle(cornerRadius: 12).fill(fill)
            }
            if onHero { RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.onGame.opacity(0.22)) }
        }
        .accessibilityHidden(true)
    }

    private var foreground: Color {
        if onHero { return Palette.onGame }
        return switch kind {
        case .game: Palette.onGame
        case .practice: Palette.practiceInk
        case .other: Palette.warning
        }
    }

    private var fill: AnyShapeStyle {
        if onHero { return AnyShapeStyle(Palette.onGame.opacity(0.16)) }
        return switch kind {
        case .game: AnyShapeStyle(LinearGradient(colors: [Palette.game, Palette.game.mix(with: Palette.ink, by: 0.2)], startPoint: .topLeading, endPoint: .bottomTrailing))
        case .practice: AnyShapeStyle(Palette.practiceSoft)
        case .other: AnyShapeStyle(Palette.warningSoft)
        }
    }
}

// MARK: Tournament

/// The whole tournament as one card; its games follow as their own cards.
struct TournamentCard: View {
    let tournament: Tournament
    let teamName: String?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            DateTile(iso: tournament.startDate, kind: .other)
            VStack(alignment: .leading, spacing: 4) {
                FlowRow {
                    Label(days, systemImage: "trophy.fill")
                        .font(.btCaption)
                        .textCase(.uppercase)
                        .foregroundStyle(Palette.warning)
                    if let teamName { Text(teamName).font(.btCaption).foregroundStyle(Palette.muted) }
                }
                Text(tournament.name).font(.btTitle).foregroundStyle(Palette.ink)
                VStack(alignment: .leading, spacing: 3) {
                    Text([ScheduleFormat.dateSpan(tournament.startDate, tournament.endDate), games].compactMap(\.self).joined(separator: " · "))
                    if let location = tournament.location, let url = mapsURL(location) {
                        Link(destination: url) {
                            Label { Text(location).underline() } icon: { Image(systemName: "mappin.and.ellipse").imageScale(.small) }
                        }
                        .foregroundStyle(Palette.muted)
                    }
                    if let notes = tournament.notes, !notes.isEmpty {
                        Text(notes)
                    }
                }
                .font(.btSmall)
                .foregroundStyle(Palette.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .raised(Palette.surface, in: .rect(cornerRadius: 20))
        .accessibilityElement(children: .combine)
    }

    private var days: String {
        guard let first = APIDate.day(tournament.startDate), let last = APIDate.day(tournament.endDate),
              let count = Calendar.current.dateComponents([.day], from: first, to: last).day, count > 0 else { return "Tournament" }
        return "Tournament · \(count + 1) days"
    }

    private var games: String? {
        guard let games = tournament.games, games > 0 else { return nil }
        return games == 1 ? "1 game, below" : "\(games) games, below"
    }
}

// MARK: Layout

/// Lays its children in a row and wraps onto more rows when they don't fit
/// (badges, a changed value beside the old one).
struct FlowRow: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var top = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var left = bounds.minX
            for index in row.items {
                let size = measure(subviews[index], bounds.width)
                subviews[index].place(at: CGPoint(x: left, y: top + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                left += size.width + spacing
            }
            top += row.height + lineSpacing
        }
    }

    private struct Row { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    /// A child's size, wrapped to the row's width when it's wider (long text).
    private func measure(_ subview: LayoutSubview, _ width: CGFloat) -> CGSize {
        subview.sizeThatFits(ProposedViewSize(width: width.isFinite ? width : nil, height: nil))
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = measure(subviews[index], width)
            let last = rows[rows.count - 1]
            if !last.items.isEmpty, last.width + spacing + size.width > width {
                rows.append(Row())
            }
            var row = rows[rows.count - 1]
            row.width = row.items.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.items.append(index)
            rows[rows.count - 1] = row
        }
        return rows
    }
}
