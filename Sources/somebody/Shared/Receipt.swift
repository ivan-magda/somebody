import Foundation

/// Local to an installation. A portable profile never contains Apple identifiers.
struct Saved: Codable, Sendable {
    var containerID: String?
    var ids: [String: String] = [:]
}

struct Binding: Codable, Sendable, Equatable {
    let udid: UUID
    let token: UUID
    let digest: String
}

struct Request: Codable, Sendable {
    let binding: Binding
    let plan: Plan
    let permissionSeconds: Int

    init(binding: Binding, plan: Plan, permissionTimeout: String?) {
        self.binding = binding
        self.plan = plan
        let seconds = permissionTimeout.flatMap(Int.init) ?? 480
        self.permissionSeconds = max(1, min(3600, seconds))
    }
}

/// A key is absent only if the store has never been attempted. A pending entry
/// survives termination between a framework commit and local confirmation.
struct Receipt: Codable, Sendable {
    let binding: Binding
    var saved: [String: Saved] = [:]
    var pending: Set<String> = []

    func checked(_ expected: Binding) throws -> Receipt {
        guard binding == expected, pending.isSubset(of: saved.keys) else {
            throw Problem("The installation receipt does not match this iPhone and profile. Use --new.")
        }
        return self
    }
}

enum Phase: String, Codable, Sendable {
    case skipped, queued, checking, permission, writing, verifying, verified, denied, changed, uncertain, blocked, failed
}

struct StoreReport: Codable, Sendable {
    let expected: Int
    var confirmed = 0
    var status: Phase
    var attempted = false
    var errors: [String] = []

    mutating func check(
        expectedIDs: [String], saved: Saved, differences: [String: [String]], pending: Bool
    ) {
        let planned = Set(expectedIDs)
        let extra = Set(saved.ids.keys).subtracting(planned)
        let duplicates = Dictionary(grouping: saved.ids.keys) { saved.ids[$0] }.filter { $0.value.count > 1 }
        let repeated = Set(duplicates.values.flatMap { $0 })
        for id in extra.sorted() { errors.append("\(id): unexpected record in receipt") }
        for id in expectedIDs {
            if saved.ids[id]?.isEmpty != false {
                errors.append("\(id): no recorded system identifier")
            } else if repeated.contains(id) {
                errors.append("\(id): duplicate system identifier")
            } else if let messages = differences[id], !messages.isEmpty {
                errors.append("\(id): " + messages.joined(separator: ", "))
            } else {
                confirmed += 1
            }
        }
        if errors.isEmpty && confirmed == expected {
            status = .verified
        } else if pending {
            status = .uncertain
            errors.append("A previous write could not be confirmed. It was not repeated.")
        } else {
            status = .changed
        }
    }
}

enum Outcome: String, Codable, Sendable {
    case ready, partial, failed

    var exitCode: Int32 {
        switch self {
        case .ready: 0
        case .partial: 2
        case .failed: 1
        }
    }
}

struct Snapshot: Codable, Sendable {
    var stores: [String: StoreReport] = [:]
    var timeZone: String?
    var message = "Starting Somebody"
    var done = false
    var errors: [String] = []

    init(plan: Plan, receipt: Receipt? = nil) {
        for store in Store.allCases {
            let count = plan.ids(for: store).count
            stores[store.rawValue] = StoreReport(
                expected: count, status: count == 0 ? .skipped : .queued,
                attempted: receipt?.saved[store.rawValue] != nil
            )
        }
    }

    var outcome: Outcome {
        let selected = stores.values.filter { $0.expected > 0 }
        if done && errors.isEmpty && !selected.isEmpty && selected.allSatisfy({
            $0.status == .verified && $0.errors.isEmpty && $0.confirmed == $0.expected
        }) { return .ready }
        return stores.values.contains { $0.attempted || $0.confirmed > 0 } ? .partial : .failed
    }
}

struct Handoff {
    let documents: URL
    let run: UUID

    var receipt: URL { documents.appendingPathComponent("Somebody.json") }
    var lock: URL { documents.appendingPathComponent("Somebody.lock") }
    static let prefix = "Somebody-run-"
    var folder: URL { documents.appendingPathComponent(Self.prefix + run.uuidString) }
    var request: URL { folder.appendingPathComponent("request.json") }
    var progress: URL { folder.appendingPathComponent("progress.json") }

    /// An authorization callback can arrive after the host has stopped waiting.
    /// Do not rely solely on simctl terminating the app in time.
    func requireActive(before deadline: ContinuousClock.Instant?, store: Store) throws {
        if let deadline, ContinuousClock.now >= deadline {
            throw Problem("Timed out waiting for \(store.rawValue) access. Retry the installation.")
        }
        guard FileManager.default.fileExists(atPath: request.path) else {
            throw Problem("The Mac has closed this installation request.")
        }
    }
}
