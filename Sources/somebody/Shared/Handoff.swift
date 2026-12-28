import Foundation

/// What the Mac asks the helper to import.
struct Request: Codable, Sendable {
  private static let defaultPermissionSeconds = 480
  private static let permissionSecondsRange = 1...3600

  let binding: InstallationBinding
  let plan: Plan
  let permissionSeconds: Int

  init(binding: InstallationBinding, plan: Plan, permissionTimeout: String?) {
    self.binding = binding
    self.plan = plan

    let seconds = permissionTimeout.flatMap(Int.init) ?? Self.defaultPermissionSeconds
    let range = Self.permissionSecondsRange
    permissionSeconds = min(max(seconds, range.lowerBound), range.upperBound)
  }
}

/// The files that the Mac and the helper exchange in the helper's container.
struct Handoff {
  static let folderPrefix = "Somebody-run-"

  let documents: URL
  let run: UUID

  var receipt: URL { documents.appendingPathComponent("Somebody.json") }
  var lock: URL { documents.appendingPathComponent("Somebody.lock") }

  var folder: URL { documents.appendingPathComponent(Self.folderPrefix + run.uuidString) }
  var request: URL { folder.appendingPathComponent("request.json") }
  var progress: URL { folder.appendingPathComponent("progress.json") }
  var failure: URL { folder.appendingPathComponent("error.json") }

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
