import Foundation

extension Installer {
  func importRecords(
    to installation: Installation,
    isNew: Bool,
    on simulator: Simulator,
    report: inout Report
  ) async throws {
    let isAutomatic =
      !installation.initialized && environment["SOMEBODY_PERMISSIONS"] != "prompt"

    // On a fresh phone, rendering is independent of iOS migration.
    // Repeats first consult the receipt so they never re-encode saved media.
    let staging = isNew && !input.plan.media.isEmpty ? try makeStagingFolder() : nil
    defer {
      if let staging {
        try? files.removeItem(at: staging)
      }
    }

    let plan = input.plan
    let reporter = progress
    async let stagedMediaBytes = Self.stageMedia(of: plan, in: staging, progress: reporter)

    let device = installation.device
    report.bootSeconds = try await boot(device, isNew: isNew, on: simulator)
    progress.show("Preparing Somebody on the iPhone…")

    // After boot we can check the receipt. Do not recommend deletion if it is missing.
    report.removal = nil
    let (handoff, receipt) = try await prepareHelper(
      for: installation,
      on: simulator,
      grantsAccess: isAutomatic
    )

    report.saveCheck(handoff, isCopy: mode.isCopy, finished: false)
    defer { report.saveCheck(handoff, isCopy: mode.isCopy, finished: true) }

    report.removal = removal(for: installation)
    progress.waitForMedia()
    report.stagedMediaBytes = try await stagedMediaBytes
    report.observe(Snapshot(plan: input.plan, receipt: receipt))

    try handoff.prepareFolder(movingFrom: staging)
    defer { try? files.removeItem(at: handoff.folder) }
    if staging == nil && !input.plan.media.isEmpty && receipt.saved[.photos] == nil {
      progress.show("Preparing media…")
      report.stagedMediaBytes = try await MediaRenderer.stage(
        input.plan,
        in: handoff.folder,
        progress: progress
      )
    }

    let assistant = PermissionAssistant(
      simulator: simulator,
      device: device,
      handoff: handoff,
      isAutomatic: isAutomatic,
      progress: progress
    )
    try await launchHelper(receipt: receipt, assistant: assistant, report: &report)
  }

  private func removal(for installation: Installation) -> Removal? {
    let entry = RegistryEntry(installation: installation, isCopy: mode.isCopy)
    guard let registered = try? registry.current(entry),
      (try? registered.installation.checkDeletionTarget(installation.device)) != nil
    else {
      return nil
    }

    return Removal(entry: registered, home: registry.folder)
  }

  private func boot(_ device: Device, isNew: Bool, on simulator: Simulator) async throws -> Double {
    Console.log("\(device.label) · iOS \(device.iOS)")
    if isNew && !mode.usesClone {
      Console.log("First startup can take a few minutes. No action needed.")
    }

    progress.show("Starting iOS…")
    let bootStart = ContinuousClock.now
    try await simulator.boot(device, reportActivity: false)
    return bootStart.duration(to: .now).seconds
  }

  private func makeStagingFolder() throws -> URL {
    let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try files.createDirectory(
      at: folder,
      withIntermediateDirectories: false,
      attributes: [.posixPermissions: 0o700]
    )
    return folder
  }

  private static func stageMedia(
    of plan: Plan,
    in folder: URL?,
    progress: InstallProgress
  ) async throws -> Int {
    guard let folder else { return 0 }
    return try await MediaRenderer.stage(plan, in: folder, progress: progress)
  }

  private func launchHelper(
    receipt: Receipt,
    assistant: PermissionAssistant,
    report: inout Report
  ) async throws {
    let (simulator, device, handoff) = (assistant.simulator, assistant.device, assistant.handoff)
    let request = Request(
      binding: receipt.binding,
      plan: input.plan,
      permissionTimeout: environment["SOMEBODY_PERMISSION_TIMEOUT"]
    )
    try JSON.write(request, to: handoff.request)
    // The helper writes only while this process holds the lock.
    let requestLock = try FileLock(at: handoff.request)
    defer { requestLock.unlock() }

    progress.show("Starting the import and verification…")
    var monitor = ProgressMonitor(
      handoff: handoff,
      device: device,
      progress: progress,
      permissionLimit: request.permissionSeconds
    )
    defer { report.permissionSeconds = monitor.permissionSeconds }
    do {
      let snapshot = try await runHelper(assistant: assistant, monitor: &monitor)
      report.observe(snapshot)
      if report.status == .ready {
        await simulator.stopHelper(on: device)
      }
    } catch {
      // A cancelled task cannot run simctl. A new one still stops the helper.
      await Task { await simulator.stopHelper(on: device) }.value
      observeInterruptedImport(handoff, report: &report)
      throw error
    }
  }

  /// Answer permission prompts in the background while the helper works.
  private func runHelper(
    assistant: PermissionAssistant,
    monitor: inout ProgressMonitor
  ) async throws -> Snapshot {
    let handoff = assistant.handoff
    let timeLimit = monitor.permissionLimit

    return try await withTaskCancellationHandler {
      try Task.checkCancellation()
      try await assistant.simulator.startHelper(run: handoff.run, on: assistant.device)
      return try await withThrowingTaskGroup(of: Void.self) { group in
        defer { group.cancelAll() }
        return try await monitor.waitForCompletion { prompt in
          group.addTask {
            await assistant.respondToPrompt(prompt, timeLimit: timeLimit)
          }
        }
      }
    } onCancel: {
      // Invalidate the request before waiting for XCTest to exit.
      try? FileManager.default.removeItem(at: handoff.request)
    }
  }

  private func observeInterruptedImport(_ handoff: Handoff, report: inout Report) {
    if let snapshot = try? JSON.read(Snapshot.self, at: handoff.progress) {
      report.observe(snapshot)
    }

    let receipt = try? JSON.read(Receipt.self, at: handoff.receipt)
    let nothingWasWritten = receipt?.saved.isEmpty == true
    report.status = nothingWasWritten ? .failed : .partial
  }
}

// MARK: - Helper setup

extension Installer {
  private func prepareHelper(
    for installation: Installation,
    on simulator: Simulator,
    grantsAccess: Bool
  ) async throws -> (Handoff, Receipt) {
    let device = installation.device

    let handoff = try await prepareHandoff(for: installation, on: simulator)

    if !installation.initialized {
      try writeEmptyReceipt(for: installation, to: handoff.receipt)
    }

    // A surviving helper could have updated the receipt before it stopped.
    let receipt = try JSON.read(Receipt.self, at: handoff.receipt).checked(installation.binding)
    if !installation.initialized {
      try markInitialized(installation)
    }

    if grantsAccess {
      await simulator.grantInitialAccess(input.plan.stores, on: device)
    }
    return (handoff, receipt)
  }

  private func prepareHandoff(
    for installation: Installation,
    on simulator: Simulator
  ) async throws -> Handoff {
    let device = installation.device
    if installation.initialized {
      // Verify ownership before stopping or updating a surviving helper.
      let handoff = try await verifiedHandoff(for: installation, on: simulator)
      await simulator.stopHelper(on: device)

      // Termination is best effort. Reinstall if the old helper still holds its lock.
      if !FileLock.isHeld(at: handoff.lock),
        await simulator.hasCurrentHelper(on: device, documents: handoff.documents)
      {
        return handoff
      }
    }

    // Reinstallation can move the data container. Always resolve it again.
    try await simulator.installHelper(on: device)
    let documents = try await simulator.documents(on: device)
    return Handoff(documents: documents, run: UUID())
  }

  /// Keep a receipt that an interrupted first run has already written.
  private func writeEmptyReceipt(for installation: Installation, to url: URL) throws {
    guard !files.fileExists(atPath: url.path) else { return }

    let receipt = Receipt(binding: installation.binding)
    try JSON.encode(receipt).write(to: url, options: .withoutOverwriting)
  }

  /// Once launched, losing app data must never look like a blank installation.
  private func markInitialized(_ installation: Installation) throws {
    var initializedInstallation = installation
    initializedInstallation.initialized = true
    try registry.save(initializedInstallation, new: mode.isCopy)
  }

  private func verifiedHandoff(
    for installation: Installation,
    on simulator: Simulator
  ) async throws -> Handoff {
    do {
      let documents = try await simulator.documents(on: installation.device)
      let handoff = Handoff(documents: documents, run: UUID())
      _ = try JSON.read(Receipt.self, at: handoff.receipt).checked(installation.binding)
      return handoff
    } catch {
      throw Problem(
        """
        Cannot verify this iPhone’s receipt. No records were added. Use --new. \
        \(error.localizedDescription)
        """
      )
    }
  }
}
