import Foundation
import Observation
import PhotosUI
import SwiftUI

/// A new post, as the web's composer (app/components/feed/Composer.tsx): each
/// photo or video uploads the moment it's picked and waits as a draft, and
/// Post turns the drafts into one post, waiting first for any still on their
/// way. Taking a file out, or giving the post up, discards its drafts.
@Observable
final class ComposeModel {
    nonisolated struct Item: Identifiable, Sendable {
        enum State: Equatable, Sendable {
            case preparing
            case uploading(Double)
            case uploaded
            case failed(String)
        }

        let id = UUID()
        var kind: PreparedMedia.Kind
        var state: State = .preparing
        var prepared: PreparedMedia?
        /// Uploaded keys, in the order of `prepared.parts`
        var keys: [String] = []
        /// The 400px copy, to show while composing
        var preview: URL? { prepared?.thumb?.file ?? (prepared?.kind == .image ? prepared?.original.file : nil) }

        var publishFile: PublishFile? {
            guard state == .uploaded, let prepared, let original = keys.first else { return nil }
            let copies = prepared.display != nil && prepared.thumb != nil && keys.count == 3
            return PublishFile(key: original, displayKey: copies ? keys[1] : nil, thumbKey: copies ? keys[2] : nil,
                               width: copies ? prepared.width : nil, height: copies ? prepared.height : nil)
        }
    }

    nonisolated struct Team: Identifiable, Equatable, Sendable {
        let id: String
        let name: String
    }

    static let maxFiles = 10
    static let maxCaption = 500

    private(set) var items: [Item] = []
    var caption = "" {
        // As the server counts (UTF-16 units), so an emoji-heavy caption is cut here rather than refused there
        didSet { if caption.utf16.count > Self.maxCaption { caption = PostView.capped(caption, to: Self.maxCaption) } }
    }
    let teams: [Team]
    var teamId: String
    private(set) var posting = false
    var error: String?

    private let app: AppModel
    private var work: [UUID: Task<Void, Never>] = [:]

    init(app: AppModel, teams: [Team]) {
        self.app = app
        self.teams = teams
        self.teamId = teams.first?.id ?? ""
    }

    var room: Int { Self.maxFiles - items.count }
    var anyUploading: Bool { items.contains { if case .failed = $0.state { false } else { $0.state != .uploaded } } }
    var anyFailed: Bool { items.contains { if case .failed = $0.state { true } else { false } } }
    var canPost: Bool { !items.isEmpty && !anyFailed && !posting }
    /// Something worth asking about before giving it up
    var hasWork: Bool { !items.isEmpty || !caption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// The whole upload's progress, 0 to 1, for the Post button while it waits
    var progress: Double {
        guard !items.isEmpty else { return 0 }
        return items.reduce(0) { total, item in
            switch item.state {
            case .preparing, .failed: total
            case .uploading(let share): total + share
            case .uploaded: total + 1
            }
        } / Double(items.count)
    }

    // MARK: Picking

    func add(_ picked: [PhotosPickerItem]) {
        for item in picked.prefix(room) {
            let isVideo = item.supportedContentTypes.contains { $0.conforms(to: .movie) }
            start(kind: isVideo ? .video : .image) {
                if isVideo {
                    guard let movie = try await item.loadTransferable(type: PickedMovie.self) else { throw MediaPrep.Failure.unreadable }
                    return try await MediaPrep.video(movie.file)
                }
                guard let data = try await item.loadTransferable(type: Data.self) else { throw MediaPrep.Failure.unreadable }
                let name = "photo-\(UUID().uuidString.prefix(8)).jpg"
                return try await Task.detached { try MediaPrep.image(data, name: name) }.value
            }
        }
    }

    func remove(_ id: UUID) {
        work.removeValue(forKey: id)?.cancel()
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let item = items.remove(at: index)
        discard(item)
    }

    func retry(_ id: UUID) {
        guard let item = items.first(where: { $0.id == id }), let prepared = item.prepared else { return }
        // Drafts from the failed try go; the retry asks for new addresses
        if !item.keys.isEmpty { Task { [keys = item.keys] in try? await app.api.discardUploads(keys) } }
        update(id) { $0.state = .uploading(0); $0.keys = [] }
        work[id] = Task { await upload(id, prepared) }
    }

    /// Gives the post up: every draft goes.
    func discardAll() {
        for (_, task) in work { task.cancel() }
        work = [:]
        for item in items { discard(item) }
        items = []
    }

    /// The last file being prepared: the next waits for it, so only one full-size
    /// photo is decoded at a time (ten 48 MP photos at once could get the app
    /// stopped). Uploads still overlap.
    private var preparing: Task<PreparedMedia?, Never>?

    private func start(kind: PreparedMedia.Kind, prepare: @escaping () async throws -> PreparedMedia) {
        let item = Item(kind: kind)
        items.append(item)
        let previous = preparing
        let prep = Task<PreparedMedia?, Never> {
            _ = await previous?.value
            guard !Task.isCancelled else { return nil }
            return try? await prepare()
        }
        preparing = prep
        work[item.id] = Task {
            let prepared = await withTaskCancellationHandler { await prep.value } onCancel: { prep.cancel() }
            guard let prepared else {
                if !Task.isCancelled {
                    update(item.id) { $0.state = .failed(kind == .video ? "That video couldn't be read." : "That photo couldn't be read.") }
                }
                return
            }
            guard !Task.isCancelled else { Self.clean(prepared); return }
            update(item.id) { $0.prepared = prepared; $0.state = .uploading(0) }
            await upload(item.id, prepared)
        }
    }

    // MARK: Uploading

    private func upload(_ id: UUID, _ prepared: PreparedMedia) async {
        let parts = prepared.parts
        let teamId = teamId
        do {
            let targets = try await app.call { () async throws(APIFailure) in
                try await app.api.uploadTargets(teamId: teamId, files: parts.map { UploadFile(name: $0.name, size: $0.size, type: $0.type) })
            }
            guard targets.count == parts.count else { throw APIFailure.unreadable }
            // Known now, so taking the file out mid-upload discards whatever already arrived
            update(id) { $0.keys = targets.map(\.key) }
            let total = Double(parts.reduce(0) { $0 + $1.size })
            var done = 0.0
            for (part, target) in zip(parts, targets) {
                try Task.checkCancellation()
                let boundary = "BenchTalk-\(UUID().uuidString)"
                let body = try await Task.detached { try MultipartFile.write(part, field: target.field, boundary: boundary) }.value
                defer { try? FileManager.default.removeItem(at: body) }
                let before = done
                try await app.api.upload(body, to: target, boundary: boundary) { [weak self] fraction in
                    Task { @MainActor in
                        self?.update(id) { item in
                            // One arriving after the upload finished must not put it back
                            guard case .uploading = item.state else { return }
                            item.state = .uploading(min((before + fraction * Double(part.size)) / max(total, 1), 0.99))
                        }
                    }
                }
                done += Double(part.size)
            }
            guard !Task.isCancelled else { return }
            update(id) { $0.state = .uploaded }
        } catch is CancellationError {
            return
        } catch let failure as APIFailure {
            guard !Task.isCancelled else { return }
            update(id) { $0.state = .failed(failure.message) }
        } catch {
            guard !Task.isCancelled else { return }
            update(id) { $0.state = .failed("That file didn't upload. Try again.") }
        }
    }

    private func update(_ id: UUID, _ change: (inout Item) -> Void) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        change(&items[index])
    }

    private func discard(_ item: Item) {
        if let prepared = item.prepared { Self.clean(prepared) }
        // Keys the server never saw as drafts are ignored there
        let keys = item.keys
        guard !keys.isEmpty else { return }
        Task { try? await app.api.discardUploads(keys) }
    }

    private nonisolated static func clean(_ prepared: PreparedMedia) {
        for part in prepared.parts { try? FileManager.default.removeItem(at: part.file.deletingLastPathComponent()) }
    }

    // MARK: Posting

    /// Waits for uploads still on their way, then posts. The new post, or nil
    /// with `error` set.
    func post() async -> FeedPost? {
        guard canPost else { return nil }
        posting = true
        defer { posting = false }
        error = nil
        for task in work.values { await task.value }
        work = [:]
        let failed = items.filter { if case .failed = $0.state { true } else { false } }.count
        if failed > 0 {
            error = failed == 1 ? "One file didn't upload. Retry it or remove it." : "\(failed) files didn't upload. Retry or remove them."
            return nil
        }
        let files = items.compactMap(\.publishFile)
        guard files.count == items.count, !files.isEmpty else { error = "Couldn't post. Try again."; return nil }
        let trimmed = caption.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = PublishBody(teamId: teamId, caption: trimmed.isEmpty ? nil : trimmed, files: files)
        do {
            let detail = try await app.call { () async throws(APIFailure) in try await app.api.publish(body) }
            for item in items { if let prepared = item.prepared { Self.clean(prepared) } }
            items = []
            return detail.post
        } catch {
            self.error = error.message
            return nil
        }
    }
}
