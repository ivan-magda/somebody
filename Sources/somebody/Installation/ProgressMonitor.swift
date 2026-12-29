import Foundation

/// Follows the helper's progress file until the import finishes, fails or stalls.
struct ProgressMonitor {
  private static let pollInterval = Duration.milliseconds(150)
  private static let permissionPollInterval = Duration.milliseconds(400)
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

  /// Report every new permission prompt, and whether it is the one for Photos.
  mutating func waitForCompletion(
    onPrompt: (_ isForPhotos: Bool) -> Void
  ) async throws -> Snapshot {
    stepStart = .now
    defer { finishStep() }

    while true {
      try checkFailure()
      if let snapshot = try readSnapshot() {
        if snapshot.message != message {
          startStep(snapshot)
          if isWaitingForPermission {
            onPrompt(snapshot.isWaitingForPhotosPermission)
          }
        }
        if snapshot.done { return snapshot }
      }

      try checkTimeLimit()
      remindAboutPermission()
      try await Task.sleep(
        for: isWaitingForPermission ? Self.permissionPollInterval : Self.pollInterval
      )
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
    isWaitingForPermission = snapshot.isWaitingForPermission
    stepStart = .now
    nextReminder = stepStart + Console.updateInterval

    let isWriting = snapshot.stores.values.contains { $0.status == .writing }
    if isWriting && !isWaitingForPermission {
      Console.updateStatus(message)
    }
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
      """
      Timed out on \(device.label) after \(limit)s. Last step: \(step) \
      Check permissions or restart this iPhone and retry.
      """
    )
  }

  private mutating func remindAboutPermission() {
    guard isWaitingForPermission, ContinuousClock.now >= nextReminder else { return }

    let elapsed = Int(stepStart.duration(to: .now).seconds)
    Console.updateStatus("Waiting for iOS access · \(elapsed)s · \(device.name)")
    nextReminder = .now + Console.updateInterval
  }
}
