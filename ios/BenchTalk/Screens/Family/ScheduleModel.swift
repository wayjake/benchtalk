import Foundation
import Observation

/// The family Schedule tab's data and its three actions. Calls go through
/// `AppModel.call`, so a 401 or 426 from any of them signs out or shows the
/// update screen like everywhere else; other failures stay on this screen.
@Observable
final class ScheduleModel {
    private(set) var schedule: FamilySchedule?
    /// Why the first load failed, when there's nothing to show.
    private(set) var loadError: String?
    private(set) var loading = false
    /// The last action that didn't work, shown until dismissed.
    var actionError: String?
    /// Jobs with a take or give-back on its way.
    private(set) var busyJobs: Set<String> = []

    private let app: AppModel
    /// The latest tap per kid and event. An answer that comes back after a
    /// later tap is ignored, so the last tap always wins.
    private var rsvpTaps: [String: Int] = [:]
    private var tapCount = 0

    init(app: AppModel) { self.app = app }

    /// On first show, pull to refresh, and coming back to the foreground.
    /// A failure keeps what's on screen.
    func load() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let fresh = try await app.call { () async throws(APIFailure) in try await app.api.familySchedule() }
            schedule = fresh
            loadError = nil
        } catch {
            if schedule == nil { loadError = error.message }
        }
    }

    // MARK: RSVP

    /// Shows the answer straight away, then saves it. On failure the earlier
    /// answer comes back, unless a newer tap is already on its way.
    func answer(_ status: RSVPStatus, playerId: String, event: ScheduleEvent) async {
        let tapKey = "\(playerId):\(event.key)"
        tapCount += 1
        let tap = tapCount
        rsvpTaps[tapKey] = tap
        let before = player(playerId, in: event.key)?.answer
        setAnswer(RSVPAnswer(status: status, byMe: true, byName: nil), playerId: playerId, eventKey: event.key)

        do {
            _ = try await app.call { () async throws(APIFailure) in
                try await app.api.setRSVP(playerId: playerId, eventType: event.type, eventId: event.id, status: status)
            }
            app.askForPushIfNew()
        } catch {
            guard rsvpTaps[tapKey] == tap else { return }
            setAnswer(before, playerId: playerId, eventKey: event.key)
            actionError = error.message
        }
    }

    private func player(_ playerId: String, in eventKey: String) -> EventPlayer? {
        schedule?.events.first { $0.key == eventKey }?.players.first { $0.playerId == playerId }
    }

    private func setAnswer(_ answer: RSVPAnswer?, playerId: String, eventKey: String) {
        guard var schedule, let eventIndex = schedule.events.firstIndex(where: { $0.key == eventKey }),
              let playerIndex = schedule.events[eventIndex].players.firstIndex(where: { $0.playerId == playerId }) else { return }
        schedule.events[eventIndex].players[playerIndex].answer = answer
        self.schedule = schedule
    }

    // MARK: Jobs

    /// "I'll do it". A 409 means someone else got there first: say so and reload.
    func take(_ job: EventJob) async {
        await jobAction(job) { () async throws(APIFailure) in try await app.api.takeJobSpot(jobId: job.id) }
    }

    /// "Can't do it".
    func giveBack(_ job: EventJob) async {
        guard let mine = job.mine else { return }
        await jobAction(job) { () async throws(APIFailure) in try await app.api.giveBackJobSpot(jobId: job.id, signupId: mine.signupId) }
    }

    private func jobAction(_ job: EventJob, _ work: () async throws(APIFailure) -> JobUpdated) async {
        guard !busyJobs.contains(job.id) else { return }
        busyJobs.insert(job.id)
        defer { busyJobs.remove(job.id) }
        do {
            let updated = try await app.call(work)
            replace(job.id, with: updated.job)
        } catch {
            actionError = error.message
            if error.code == .conflict { await load() }
        }
    }

    private func replace(_ jobId: String, with job: EventJob?) {
        guard var schedule, let eventIndex = schedule.events.firstIndex(where: { $0.jobs.contains { $0.id == jobId } }) else { return }
        if let job {
            schedule.events[eventIndex].jobs = schedule.events[eventIndex].jobs.map { $0.id == jobId ? job : $0 }
        } else {
            schedule.events[eventIndex].jobs.removeAll { $0.id == jobId }
        }
        self.schedule = schedule
    }

}
