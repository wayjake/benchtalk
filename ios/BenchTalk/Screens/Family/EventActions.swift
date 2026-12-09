import SwiftUI

// The two things a family does on an event card: answer for each kid, and
// take or give back a job. Same rules as the web's FamilyRsvps and
// FamilyEventJobs; the server says what's allowed (canAnswer, canTake,
// canGiveBack).

/// Each kid's Going / Maybe / Can't go. Once every kid has an answer it folds
/// to one line with Change, so a long schedule isn't a wall of buttons.
struct RSVPSection: View {
    let event: ScheduleEvent
    let kids: [ScheduleKid]
    let ink: CardInk
    let model: ScheduleModel

    /// Opened with Change. With several kids it stays open until Done, so the
    /// first tap doesn't hide the other kids' buttons.
    @State private var changing = false

    private var allAnswered: Bool { event.players.allSatisfy { $0.answer != nil } }
    private var open: Bool { event.canAnswer && (changing || !allAnswered) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if open {
                ForEach(event.players, id: \.playerId) { player in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Text(question(for: player.playerId)).font(.btLabel).foregroundStyle(ink.ink)
                            if let answerer = player.answer?.byName { Text("· answered by \(answerer)").font(.btCaption).foregroundStyle(ink.muted) }
                        }
                        RSVPControl(selection: player.answer?.status, ink: ink, who: name(of: player.playerId)) { status in
                            Task { await model.answer(status, playerId: player.playerId, event: event) }
                            if event.players.count == 1 { changing = false }
                        }
                    }
                }
                if changing, event.players.count > 1, allAnswered {
                    Button("Done") { changing = false }
                        .font(.btLabel)
                        .foregroundStyle(ink.hero ? ink.ink : Palette.primary)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .trailing)
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(event.players, id: \.playerId) { player in
                            answered(player)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if event.canAnswer {
                        Button("Change") { changing = true }
                            .font(.btLabel)
                            .foregroundStyle(ink.hero ? ink.ink : Palette.primary)
                            .frame(minWidth: 44, minHeight: 44)
                            .accessibilityLabel("Change the answer for \(names)")
                    }
                }
            }
        }
        .padding(.horizontal, ink.hero ? 18 : 16)
        .padding(.vertical, 12)
        .overlay(alignment: .top) { Rectangle().fill(ink.hero ? Palette.onGame.opacity(0.2) : Palette.line).frame(height: 1) }
    }

    private func kid(_ playerId: String) -> ScheduleKid? { kids.first { $0.playerId == playerId } }

    private func name(of playerId: String) -> String {
        guard let kid = kid(playerId) else { return "Your player" }
        return kid.teamKind == .adult ? "You" : kid.firstName
    }

    private var names: String { ListFormatter.localizedString(byJoining: event.players.map { name(of: $0.playerId) }) }

    private func question(for playerId: String) -> String {
        kid(playerId)?.teamKind == .adult ? "Are you going?" : "Is \(name(of: playerId)) going?"
    }

    private func answered(_ player: EventPlayer) -> some View {
        let status = player.answer?.status
        let symbol = switch status {
        case .yes: "checkmark.circle.fill"
        case .no: "xmark.circle"
        case .maybe: "questionmark.circle"
        default: "circle.dashed"
        }
        let who = name(of: player.playerId)
        let phrase = switch status {
        case .yes: who == "You" ? "You're going" : "\(who) is going"
        case .no: who == "You" ? "You can't go" : "\(who) can't go"
        case .maybe: "\(who): maybe"
        default: "\(who): no answer yet"
        }
        // Going is the one confirmed state; maybe and can't go are settled
        // answers, not problems, so they stay neutral (color-guide.md, Status)
        return HStack(spacing: 6) {
            Image(systemName: symbol).accessibilityHidden(true)
            Text(phrase)
            if let answerer = player.answer?.byName { Text("· by \(answerer)").font(.btCaption).foregroundStyle(ink.muted) }
        }
        .font(.btLabel)
        .foregroundStyle(status == .yes && !ink.hero ? Palette.success : ink.ink)
        .accessibilityElement(children: .combine)
    }
}

/// Three answers side by side, 44pt tall; stacked at the largest text sizes.
struct RSVPControl: View {
    let selection: RSVPStatus?
    let ink: CardInk
    let who: String
    let pick: (RSVPStatus) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Namespace private var pill

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
        GlassEffectContainer {
            layout {
                ForEach(RSVPStatus.choices, id: \.self) { status in
                    let picked = selection == status
                    Button { pick(status) } label: {
                        Text(status.label)
                            .font(.btLabel)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(picked ? Palette.surface : ink.ink)
                            .background {
                                // One glass pill, tinted by the answer, that slides to the picked choice
                                if picked {
                                    Color.clear
                                        .glassEffect(.regular.tint(tint(status)).interactive(), in: .rect(cornerRadius: 10))
                                        .matchedGeometryEffect(id: "picked", in: pill)
                                }
                            }
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(who): \(status.label)")
                    .accessibilityAddTraits(picked ? .isSelected : [])
                }
            }
            .padding(4)
            .glassEffect(.regular.tint(ink.hero ? Palette.ink.opacity(0.18) : Palette.surface2.opacity(0.5)), in: .rect(cornerRadius: 14))
        }
        .sensoryFeedback(.selection, trigger: selection)
        .animation(.snappy(duration: 0.25), value: selection)
    }

    private func tint(_ status: RSVPStatus) -> Color {
        switch status {
        case .yes: Palette.success
        case .maybe: Palette.warning
        default: Palette.danger
        }
    }
}

/// Snacks, setting up the goals: who has each job and what's open.
struct JobsSection: View {
    let event: ScheduleEvent
    let ink: CardInk
    let model: ScheduleModel

    @State private var givingBack: EventJob?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Jobs", systemImage: "hand.raised.fill")
                .font(.btCaption)
                .textCase(.uppercase)
                .foregroundStyle(ink.muted)
            ForEach(event.jobs) { job in
                row(job)
            }
        }
        .padding(.horizontal, ink.hero ? 18 : 16)
        .padding(.vertical, 12)
        .overlay(alignment: .top) { Rectangle().fill(ink.hero ? Palette.onGame.opacity(0.2) : Palette.line).frame(height: 1) }
    }

    private func row(_ job: EventJob) -> some View {
        let busy = model.busyJobs.contains(job.id)
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text([job.title, ScheduleFormat.timing(job.timing, event.type)].compactMap(\.self).joined(separator: " · "))
                    .font(.btLabel)
                    .foregroundStyle(ink.ink)
                Text(who(job))
                    .font(.btSmall)
                    .foregroundStyle(job.mine != nil && !ink.hero ? Palette.success : ink.muted)
                if let details = job.details, !details.isEmpty {
                    Text(details).font(.btSmall).foregroundStyle(ink.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)

            if job.canTake {
                Button { Task { await model.take(job) } } label: {
                    ZStack {
                        Text("I'll do it").opacity(busy ? 0 : 1)
                        if busy { ProgressView() }
                    }
                    .font(.btLabel)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .foregroundStyle(ink.hero ? Palette.game : Palette.primary)
                    .background(Palette.surface, in: .capsule)
                    .elevation(1)
                }
                .buttonStyle(.plain)
                .disabled(busy)
                .accessibilityLabel("I'll do \(job.title.lowercased())")
            } else if job.canGiveBack {
                Button("Can't do it") { givingBack = job }
                    .font(.btLabel)
                    .foregroundStyle(ink.hero ? ink.ink : Palette.primary)
                    .frame(minHeight: 44)
                    .disabled(busy)
                    .accessibilityLabel("Can't do \(job.title.lowercased())")
                    // Anchored to the button, so on iOS 26 the dialog points at it
                    .confirmationDialog(
                        "Give back \(job.title.lowercased())?",
                        isPresented: Binding(get: { givingBack?.id == job.id }, set: { if !$0 { givingBack = nil } }),
                        titleVisibility: .visible
                    ) {
                        Button("Can't do it", role: .destructive) { Task { await model.giveBack(job) } }
                        Button("Keep it", role: .cancel) {}
                    } message: {
                        Text("The coaches will hear that it needs someone.")
                    }
            }
        }
    }

    /// "You", "You, Mia's family", "Ava's family · 1 spot open", "Coaches will assign"
    private func who(_ job: EventJob) -> String {
        var names = job.holders.filter { !$0.mine }.map(\.label)
        if job.mine != nil { names.insert("You", at: 0) }
        var parts = [names.joined(separator: ", ")].filter { !$0.isEmpty }
        if job.openSpots > 0 {
            parts.append(job.mode == .volunteer ? (job.openSpots == 1 ? "1 spot open" : "\(job.openSpots) spots open") : "Coaches will assign")
        }
        return parts.joined(separator: " · ")
    }
}
