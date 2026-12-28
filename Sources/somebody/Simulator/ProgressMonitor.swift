import Foundation

/// Follows the helper's progress file until the import finishes, fails or stalls.
struct ProgressMonitor {
  private static let pollInterval = Duration.milliseconds(150)
  private static let reminderInterval = Duration.seconds(60)
  private static let stepLimit = 180

  let handoff: Handoff
  let device: Device
  let permissionLimit: Int

  /// The total time spent on permission prompts so far.
  private(set) var permissionSeconds = 0.0

  private var message = ""
  private var isWaitingForPermission = false
  private var stepStart = ContinuousClock.now
  private var nextReminder = ContinuousClock.now

  init(handoff: Handoff, device: Device, permissionLimit: Int) {
    self.handoff = handoff
    self.device = device
    self.permissionLimit = permissionLimit
  }

  mutating func waitForCompletion() async throws -> Snapshot {
    stepStart = .now
    defer { finishStep() }

    while true {
      try checkFailure()
      if let snapshot = try readSnapshot() {
        if snapshot.message != message { startStep(snapshot) }
        if snapshot.done { return snapshot }
      }

      try checkTimeLimit()
      remindAboutPermission()
      try await Task.sleep(for: Self.pollInterval)
    }
  }
}

// MARK: - Files

extension ProgressMonitor {
  private func checkFailure() throws {
    if FileManager.default.fileExists(atPath: handoff.failure.path) {
      throw Problem(try JSON.read(String.self, at: handoff.failure))
    }
  }

  private func readSnapshot() throws -> Snapshot? {
    guard FileManager.default.fileExists(atPath: handoff.progress.path) else { return nil }
    return try JSON.read(Snapshot.self, at: handoff.progress)
  }
}

// MARK: - Steps

extension ProgressMonitor {
  /// Every new message from the helper starts a step with its own time limit.
  private mutating func startStep(_ snapshot: Snapshot) {
    finishStep()
    message = snapshot.message
    isWaitingForPermission = snapshot.stores.values.contains { $0.status == .permission }
    stepStart = .now
    nextReminder = stepStart + Self.reminderInterval
    CLI.progress("\(device.name) · \(message)")
  }

  private mutating func finishStep() {
    if isWaitingForPermission {
      permissionSeconds += stepStart.duration(to: .now).seconds
    }
  }

  private func checkTimeLimit() throws {
    // On a freshly migrated iOS 26.5 phone the Photos request can take
    // several minutes just to display. The deadline must include that wait.
    let limit = isWaitingForPermission ? permissionLimit : Self.stepLimit
    guard stepStart.duration(to: .now) >= .seconds(limit) else { return }

    let step = message.isEmpty ? "waiting for helper launch" : message
    throw Problem(
      "Timed out on \(device.label) after \(limit)s. Last step: \(step) "
        + "Check permissions or restart this iPhone and retry."
    )
  }

  private mutating func remindAboutPermission() {
    guard isWaitingForPermission, ContinuousClock.now >= nextReminder else { return }

    let elapsed = Int(stepStart.duration(to: .now).seconds)
    CLI.progress("\(device.name) · still waiting after \(elapsed)s. \(message)")
    nextReminder = .now + Self.reminderInterval
  }
}
