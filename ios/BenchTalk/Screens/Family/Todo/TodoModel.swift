import Foundation
import Observation

/// The family To do tab. Kept by FamilyHome, so the tab's badge (what's still
/// open) shows before the tab is opened.
@Observable
final class TodoModel {
    private(set) var list: FamilyTodoList?
    private(set) var loadError: String?
    private(set) var loading = false
    /// The last Done or Undo that didn't work, shown until dismissed.
    var actionError: String?
    /// Rows waiting on the server, with what was tapped (true = Done), shown
    /// until it answers.
    private(set) var pending: [String: Bool] = [:]

    private let app: AppModel

    init(app: AppModel) { self.app = app }

    /// On first show, pull to refresh and coming back to the foreground. A
    /// failure keeps what's on screen.
    func load() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            list = try await app.call { () async throws(APIFailure) in try await app.api.familyTasks() }
            loadError = nil
        } catch {
            if list == nil { loadError = error.message }
        }
    }

    /// What a row shows: the tapped state while it's being saved, otherwise the server's.
    func state(_ item: TodoItem) -> TodoState {
        guard let done = pending[item.id] else { return item.state }
        return done ? (item.coachConfirms ? .waiting : .done) : .open
    }

    func isPending(_ item: TodoItem) -> Bool { pending[item.id] != nil }

    /// Families take back their own check, never a coach's confirmation.
    func canUndo(_ item: TodoItem) -> Bool { state(item) != .open && !item.confirmed }

    /// Still to do or waiting on a coach, in due date order. Split on the
    /// server's state, so a row just checked stays put until the list reloads.
    var current: [TodoItem] { list?.tasks.filter { $0.state != .done } ?? [] }
    var finished: [TodoItem] { list?.tasks.filter { $0.state == .done } ?? [] }

    /// The tab's badge.
    var open: Int { list?.tasks.filter { state($0) == .open }.count ?? 0 }

    func set(_ item: TodoItem, done: Bool) async {
        guard pending[item.id] == nil else { return }
        pending[item.id] = done
        defer { pending[item.id] = nil }
        do {
            list = try await app.call { () async throws(APIFailure) in
                try await app.api.setTaskDone(taskId: item.taskId, playerIds: item.playerIds, done: done)
            }
        } catch {
            actionError = error.message
            // The task may be gone or changed
            await load()
        }
    }
}
