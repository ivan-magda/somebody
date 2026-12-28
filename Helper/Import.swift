import Foundation

/// One process handles one command. It keeps a separate observation for each
/// store so an inaccessible calendar doesn't hide verified contacts or media.
struct Import {
    let handoff: Handoff
    let plan: Plan
    let update: @MainActor @Sendable (Snapshot) -> Void
    private let permissionLimit: Duration
    private var receipt: Receipt
    private var snapshot: Snapshot

    init(handoff: Handoff, update: @escaping @MainActor @Sendable (Snapshot) -> Void) throws {
        let request = try JSON.read(Request.self, at: handoff.request)
        let device = ProcessInfo.processInfo.environment["SIMULATOR_UDID"].flatMap(UUID.init(uuidString:))
        guard device == request.binding.udid else { throw Problem("Unexpected Simulator UDID") }
        guard TimeZone(identifier: request.plan.timeZone) != nil else {
            throw Problem("timeZone", "Unknown on this iPhone: \(request.plan.timeZone)")
        }
        let receipt = try JSON.read(Receipt.self, at: handoff.receipt).checked(request.binding)
        self.handoff = handoff
        self.plan = request.plan
        self.permissionLimit = .seconds(request.permissionSeconds)
        self.receipt = receipt
        self.update = update
        snapshot = Snapshot(plan: plan, receipt: receipt)
        snapshot.timeZone = TimeZone.current.identifier
    }

    mutating func run() async throws {
        let stores = Set(plan.stores.map(\.rawValue))
        guard Set(receipt.saved.keys).isSubset(of: stores) else {
            throw Problem("Unexpected stores in installation receipt. Use --new.")
        }
        // Inspect previously attempted stores first, including interrupted writes.
        let previous = plan.stores.filter { receipt.saved[$0.rawValue] != nil }
        let unstarted = plan.stores.filter { receipt.saved[$0.rawValue] == nil }
        for store in previous {
            try await process(store)
        }
        for store in unstarted {
            // A denied request never reached a commit. Only an unresolved
            // transaction can prevent starting another requested store.
            if let pending = receipt.pending.sorted().first {
                snapshot.stores[store.rawValue]?.status = .blocked
                snapshot.stores[store.rawValue]?.errors = [
                    "Not started because the previous \(pending) write is unconfirmed."
                ]
                continue
            }
            try await process(store)
        }
        snapshot.done = true
        try await publish(snapshot.outcome == .ready ? "Verified" : "See the report on your Mac")
    }

    private mutating func publish(_ message: String) async throws {
        snapshot.message = message
        try JSON.write(snapshot, to: handoff.progress)
        await update(snapshot)
    }

    private mutating func process(_ store: Store) async throws {
        let key = store.rawValue
        guard var result = snapshot.stores[key] else { throw Problem("Missing store status") }
        result.status = .checking
        snapshot.stores[key] = result
        try await publish("Checking \(key) access")
        var deadline: ContinuousClock.Instant?
        if Access.needsPrompt(store) {
            deadline = .now + permissionLimit
            result.status = .permission
            snapshot.stores[key] = result
            if store == .photos {
                try await publish("Waiting for Photos. Setup may take a few minutes on a new iPhone.")
            } else {
                try await publish("Allow full \(key) access in the Simulator to write and verify your records.")
            }
        }
        let denial: String?
        do {
            try await Access.require(store)
            denial = nil
        } catch {
            denial = error.localizedDescription
        }
        // A late refusal must not advance to a different, preauthorized store.
        try handoff.requireActive(before: deadline, store: store)
        if let denial {
            result.status = .denied
            result.errors.append(denial)
            snapshot.stores[key] = result
            try await publish("\(key): \(denial)")
            return
        }

        if receipt.saved[key] == nil {
            guard try await create(store, result: &result) else { return }
        }
        try await verify(store, result: &result)
    }

    /// Return false only for a known preparation failure. An uncertain
    /// commit still needs a fresh read by any IDs that were checkpointed.
    private mutating func create(_ store: Store, result: inout StoreReport) async throws -> Bool {
        let key = store.rawValue
        receipt.saved[key] = Saved()
        receipt.pending.insert(key)
        // Contacts and EventKit can still fail during preparation. They
        // persist the pending entry in a throwing hook just before commit.
        if store == .photos { try JSON.write(receipt, to: handoff.receipt) }
        result.status = .writing
        result.attempted = true
        snapshot.stores[key] = result
        try await publish("Writing \(key) · \(result.expected) planned")
        do {
            let saved = try await write(store)
            receipt.saved[key] = saved
            try JSON.write(receipt, to: handoff.receipt)
        } catch {
            // A daemon may have committed even if the reply never arrived.
            // Keep candidate IDs and continue checking the other stores.
            receipt = try JSON.read(Receipt.self, at: handoff.receipt).checked(receipt.binding)
            if receipt.saved[key] == nil {
                result.attempted = false
                result.status = .failed
                result.errors.append(error.localizedDescription)
                snapshot.stores[key] = result
                try await publish("\(key): \(error.localizedDescription)")
                return false
            }
            result.errors.append("Write unconfirmed: \(error.localizedDescription)")
        }
        return true
    }

    private mutating func verify(_ store: Store, result: inout StoreReport) async throws {
        let key = store.rawValue
        result.status = .verifying
        snapshot.stores[key] = result
        try await publish("Reading back \(key) by saved ID")
        do {
            guard let saved = receipt.saved[key] else { throw Problem("Missing receipt for \(key)") }
            let differences: [String: [String]]
            switch store {
            case .photos: differences = try await PhotosStore.verify(plan.media, saved: saved)
            case .contacts: differences = try ContactsStore.verify(plan.contacts, saved: saved)
            case .calendar, .reminders:
                differences = try EventKitStore.verify(store, plan: plan, saved: saved)
            }
            result.check(expectedIDs: plan.ids(for: store), saved: saved,
                         differences: differences, pending: receipt.pending.contains(key))
            if result.status == .verified, receipt.pending.contains(key) {
                var confirmed = receipt
                confirmed.pending.remove(key)
                try JSON.write(confirmed, to: handoff.receipt)
                receipt = confirmed
            }
        } catch {
            result.status = .uncertain
            result.errors.append("Read-back unconfirmed: \(error.localizedDescription)")
        }
        snapshot.stores[key] = result
        try await publish("\(key): \(result.confirmed)/\(result.expected) verified")
    }

    private func write(_ store: Store) async throws -> Saved {
        let checkpoint: @Sendable (Saved) throws -> Void = { [receipt, handoff] saved in
            var pending = receipt
            pending.saved[store.rawValue] = saved
            try JSON.write(pending, to: handoff.receipt)
        }
        switch store {
        case .photos:
            return try await PhotosStore.write(plan, in: handoff.folder, beforeCommit: checkpoint)
        case .contacts:
            return try ContactsStore.write(plan.contacts, beforeCommit: checkpoint)
        case .calendar, .reminders:
            return try EventKitStore.write(store, plan: plan, beforeCommit: checkpoint)
        }
    }
}
