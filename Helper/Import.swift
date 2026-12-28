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
    let udid = ProcessInfo.processInfo.environment["SIMULATOR_UDID"]
    guard udid.flatMap(UUID.init(uuidString:)) == request.binding.udid else {
      throw Problem("Unexpected Simulator UDID")
    }
    guard TimeZone(identifier: request.plan.timeZone) != nil else {
      throw Problem("timeZone", "Unknown on this iPhone: \(request.plan.timeZone)")
    }

    self.handoff = handoff
    self.update = update
    plan = request.plan
    permissionLimit = .seconds(request.permissionSeconds)
    receipt = try JSON.read(Receipt.self, at: handoff.receipt).checked(request.binding)
    snapshot = Snapshot(plan: plan, receipt: receipt)
    snapshot.timeZone = TimeZone.current.identifier
  }

  mutating func run() async throws {
    let plannedStores = Set(plan.stores.map(\.rawValue))
    guard Set(receipt.saved.keys).isSubset(of: plannedStores) else {
      throw Problem("Unexpected stores in installation receipt. Use --new.")
    }

    // Inspect previously attempted stores first, including interrupted writes.
    let attemptedStores = plan.stores.filter { receipt.saved[$0] != nil }
    let untouchedStores = plan.stores.filter { receipt.saved[$0] == nil }
    for store in attemptedStores {
      try await process(store)
    }
    for store in untouchedStores {
      // A denied request never reached a commit. Only an unresolved
      // transaction can prevent starting another requested store.
      if let pendingStore = receipt.pending.min() {
        snapshot.stores[store]?.status = .blocked
        snapshot.stores[store]?.errors = [
          "Not started because the previous \(pendingStore) write is unconfirmed."
        ]
      } else {
        try await process(store)
      }
    }

    snapshot.done = true
    try await publish(snapshot.outcome == .ready ? "Verified" : "See the report on your Mac")
  }

  private mutating func process(_ store: Store) async throws {
    guard try await obtainAccess(to: store) else { return }

    if receipt.saved[store] == nil {
      guard try await create(store) else { return }
    }
    try await verify(store)
  }

  private mutating func publish(_ message: String) async throws {
    snapshot.message = message
    try JSON.write(snapshot, to: handoff.progress)
    await update(snapshot)
  }
}

// MARK: - Access

extension Import {
  /// Return false if the person denied access. That ends only this store.
  private mutating func obtainAccess(to store: Store) async throws -> Bool {
    snapshot.stores[store]?.status = .checking
    try await publish("Checking \(store.rawValue) access")

    var deadline: ContinuousClock.Instant?
    if Access.needsPrompt(store) {
      deadline = .now + permissionLimit
      snapshot.stores[store]?.status = .permission
      try await publish(promptMessage(for: store))
    }

    var denial: String?
    do {
      try await Access.require(store)
    } catch {
      denial = error.localizedDescription
    }
    // A late refusal must not advance to a different, preauthorized store.
    try handoff.requireActive(before: deadline, store: store)

    guard let denial else { return true }
    snapshot.stores[store]?.status = .denied
    snapshot.stores[store]?.errors.append(denial)
    try await publish("\(store.rawValue): \(denial)")
    return false
  }

  private func promptMessage(for store: Store) -> String {
    let request =
      "Allow full \(store.rawValue) access in the Simulator to write and verify your records."
    guard store == .photos else { return request }
    return request + " A new iPhone may take several minutes to show this prompt."
  }
}

// MARK: - Writing

extension Import {
  /// Return false only for a known preparation failure. An uncertain
  /// commit still needs a fresh read by any IDs that were checkpointed.
  private mutating func create(_ store: Store) async throws -> Bool {
    receipt.saved[store] = SavedRecords()
    receipt.pending.insert(store.rawValue)
    // Contacts and EventKit can still fail during preparation. They
    // persist the pending entry in a throwing hook just before commit.
    if store == .photos { try JSON.write(receipt, to: handoff.receipt) }

    let plannedCount = plan.ids(for: store).count
    snapshot.stores[store]?.status = .writing
    snapshot.stores[store]?.attempted = true
    try await publish("Writing \(store.rawValue) · \(plannedCount) planned")

    do {
      receipt.saved[store] = try await write(store)
      try JSON.write(receipt, to: handoff.receipt)
      return true
    } catch {
      return try await recover(from: error, writing: store)
    }
  }

  /// A daemon may have committed even if the reply never arrived.
  /// Keep candidate IDs and continue checking the other stores.
  private mutating func recover(from error: any Error, writing store: Store) async throws -> Bool {
    receipt = try JSON.read(Receipt.self, at: handoff.receipt).checked(receipt.binding)
    let reason = error.localizedDescription
    if receipt.saved[store] != nil {
      snapshot.stores[store]?.errors.append("Write unconfirmed: \(reason)")
      return true
    }

    snapshot.stores[store]?.attempted = false
    snapshot.stores[store]?.status = .failed
    snapshot.stores[store]?.errors.append(reason)
    try await publish("\(store.rawValue): \(reason)")
    return false
  }

  private func write(_ store: Store) async throws -> SavedRecords {
    let saveCandidates: @Sendable (SavedRecords) throws -> Void = { [receipt, handoff] saved in
      var pendingReceipt = receipt
      pendingReceipt.saved[store] = saved
      try JSON.write(pendingReceipt, to: handoff.receipt)
    }

    switch store {
    case .photos:
      return try await PhotosStore.write(plan, in: handoff.folder, beforeCommit: saveCandidates)
    case .contacts:
      return try ContactsStore.write(plan.contacts, beforeCommit: saveCandidates)
    case .calendar, .reminders:
      return try EventKitStore.write(store, plan: plan, beforeCommit: saveCandidates)
    }
  }
}

// MARK: - Verification

extension Import {
  private mutating func verify(_ store: Store) async throws {
    snapshot.stores[store]?.status = .verifying
    try await publish("Reading back \(store.rawValue) by saved ID")

    do {
      guard let saved = receipt.saved[store] else {
        throw Problem("Missing receipt for \(store.rawValue)")
      }
      let expectedIDs = plan.ids(for: store)
      let isPending = receipt.pending.contains(store.rawValue)
      let differences = try await differences(in: store, saved: saved)
      snapshot.stores[store]?.check(
        expectedIDs: expectedIDs,
        saved: saved,
        differences: differences,
        pending: isPending
      )
      if isPending, snapshot.stores[store]?.status == .verified {
        try confirmWrite(of: store)
      }
    } catch {
      snapshot.stores[store]?.status = .uncertain
      snapshot.stores[store]?.errors.append(
        "Read-back unconfirmed: \(error.localizedDescription)"
      )
    }

    let report = snapshot.stores[store]
    let count = "\(report?.confirmed ?? 0)/\(report?.expected ?? 0)"
    try await publish("\(store.rawValue): \(count) verified")
  }

  private func differences(
    in store: Store,
    saved: SavedRecords
  ) async throws -> [String: [String]] {
    switch store {
    case .photos:
      try await PhotosStore.verify(plan.media, saved: saved)
    case .contacts:
      try ContactsStore.verify(plan.contacts, saved: saved)
    case .calendar, .reminders:
      try EventKitStore.verify(store, plan: plan, saved: saved)
    }
  }

  private mutating func confirmWrite(of store: Store) throws {
    var confirmedReceipt = receipt
    confirmedReceipt.pending.remove(store.rawValue)
    try JSON.write(confirmedReceipt, to: handoff.receipt)
    receipt = confirmedReceipt
  }
}
