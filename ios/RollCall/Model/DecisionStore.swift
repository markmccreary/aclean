import Foundation
import Observation

/// Keeps the user's keep/delete choices on the phone, in one small JSON file
/// in Application Support. Nothing here ever leaves the device.
@MainActor
@Observable
final class DecisionStore {
    private(set) var decisions: [String: Decision] = [:]
    /// How many items the user has deleted through the app, ever.
    private(set) var totalDeleted = 0
    /// Bytes those items took up, measured just before deleting.
    private(set) var bytesFreed: Int64 = 0

    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private let fileURL: URL

    private struct Snapshot: Codable {
        var decisions: [String: Decision]
        var totalDeleted: Int
        var bytesFreed: Int64?   // optional: files saved before it existed lack it
    }

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("decisions.json")
        load()
    }

    func decision(for id: String) -> Decision? {
        decisions[id]
    }

    func set(_ decision: Decision?, for id: String) {
        decisions[id] = decision
        scheduleSave()
    }

    func progress(for ids: [String]) -> MonthProgress {
        var p = MonthProgress(total: ids.count)
        for id in ids {
            switch decisions[id] {
            case .keep: p.decided += 1
            case .delete: p.decided += 1; p.pendingDelete += 1
            case nil: break
            }
        }
        return p
    }

    /// Forget choices for items that were just deleted, and count them.
    func recordDeleted(_ ids: [String], bytes: Int64) {
        for id in ids { decisions[id] = nil }
        totalDeleted += ids.count
        bytesFreed += bytes
        scheduleSave()
    }

    /// Items decided (kept or marked) among these.
    func decidedCount(in ids: [String]) -> Int {
        ids.reduce(0) { $0 + (decisions[$1] == nil ? 0 : 1) }
    }

    /// Clear every choice for one month so it can be gone through again.
    func reset(_ ids: [String]) {
        for id in ids { decisions[id] = nil }
        scheduleSave()
    }

    func resetAll() {
        decisions = [:]
        totalDeleted = 0
        bytesFreed = 0
        saveNow()
    }

    func saveNow() {
        saveTask?.cancel()
        saveTask = nil
        let snapshot = Snapshot(decisions: decisions, totalDeleted: totalDeleted, bytesFreed: bytesFreed)
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        decisions = snapshot.decisions
        totalDeleted = snapshot.totalDeleted
        bytesFreed = snapshot.bytesFreed ?? 0
    }
}
