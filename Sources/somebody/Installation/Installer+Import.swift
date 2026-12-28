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
    async let stagedMediaBytes = Self.stageMedia(of: plan, in: staging)
    let (handoff, receipt) = try await prepareHelper(
      for: installation,
      on: simulator,
      grantsAccess: isAutomatic
    )
    report.stagedMediaBytes = try await stagedMediaBytes
    report.observe(Snapshot(plan: input.plan, receipt: receipt))

    try handoff.prepareFolder(movingFrom: staging)
    defer { try? files.removeItem(at: handoff.folder) }
    if staging == nil && receipt.saved[.photos] == nil {
      report.stagedMediaBytes = try await Self.stageMedia(of: input.plan, in: handoff.folder)
    }

    let assistant = PermissionAssistant(
      simulator: simulator,
      device: installation.device,
      handoff: handoff,
      isAutomatic: isAutomatic
    )
    try await launchHelper(receipt: receipt, assistant: assistant, report: &report)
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

  private static func stageMedia(of plan: Plan, in folder: URL?) async throws -> Int {
    guard let folder else { return 0 }
    return try await MediaRenderer.stage(plan, in: folder)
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

    Console.updateStatus("Installing and verifying data on \(device.name)…")
    var monitor = ProgressMonitor(
      handoff: handoff,
      device: device,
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
        return try await monitor.waitForCompletion { isForPhotos in
          group.addTask {
            await assistant.respondToPrompt(isForPhotos: isForPhotos, timeLimit: timeLimit)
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
    announceBoot(of: device)
    try await simulator.boot(device)

    if installation.initialized {
      // An earlier CLI may have died with its helper still writing.
      // Verify ownership before stopping or updating the app.
      try await checkOwnership(of: installation, on: simulator)
      await simulator.stopHelper(on: device)
    }
    try await simulator.installHelper(on: device)

    // Reinstallation can move the data container. Always resolve it again.
    let handoff = Handoff(documents: try await simulator.documents(on: device), run: UUID())
    if !installation.initialized {
      try writeEmptyReceipt(for: installation, to: handoff.receipt)
    }
    let receipt = try JSON.read(Receipt.self, at: handoff.receipt).checked(installation.binding)
    if !installation.initialized {
      try markInitialized(installation)
    }

    if grantsAccess {
      await simulator.grantInitialAccess(input.plan.stores, on: device)
    }
    return (handoff, receipt)
  }

  private func announceBoot(of device: Device) {
    if Console.isInteractive {
      Console.log("iPhone: \(device.name) · iOS \(device.iOS)")
      Console.updateStatus("Starting iOS…")
    } else {
      Console.log("\(device.label) · waiting for iOS \(device.iOS)")
    }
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
    try registry.save(initializedInstallation, new: mode == .copy)
  }

  private func checkOwnership(
    of installation: Installation,
    on simulator: Simulator
  ) async throws {
    do {
      let documents = try await simulator.documents(on: installation.device)
      let receipt = Handoff(documents: documents, run: UUID()).receipt
      _ = try JSON.read(Receipt.self, at: receipt).checked(installation.binding)
    } catch {
      throw Problem(
        "Cannot verify this iPhone’s receipt. No records were added. Use --new. "
          + error.localizedDescription
      )
    }
  }
}
