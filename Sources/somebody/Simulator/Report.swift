import Foundation

/// The result of one install command, for people and for agents.
struct Report: Encodable {
  var status: Outcome = .failed
  let profilePath: String
  let digest: String
  let version = CLI.version
  let summary: Summary

  var device: Device?
  var deviceTimeZone: String?
  var stores: [String: StoreReport]
  var errors: [String] = []
  var warnings: [String] = []

  var elapsedSeconds: Double = 0
  var permissionSeconds: Double = 0
  var stagedMediaBytes = 0
  var nextStep = ""

  init(_ input: Input) {
    profilePath = input.url.path
    digest = input.digest
    summary = input.summary
    stores = Snapshot(plan: input.plan).stores
  }

  mutating func observe(_ snapshot: Snapshot) {
    status = snapshot.outcome
    stores = snapshot.stores
    deviceTimeZone = snapshot.timeZone

    errors = snapshot.errors
    for store in Store.allCases {
      let storeErrors = stores[store]?.errors ?? []
      errors += storeErrors.map { "\(store.rawValue): \($0)" }
    }
  }

  mutating func finish(since start: ContinuousClock.Instant, recovery: InstallMode) {
    elapsedSeconds = start.duration(to: .now).seconds
    if let deviceTimeZone, deviceTimeZone != summary.timeZone {
      warnings.append(
        "Profile time zone: \(summary.timeZone). iPhone: \(deviceTimeZone). "
          + "Apps may show times in the iPhone’s zone."
      )
    }
    nextStep = nextStep(recovery: recovery)
  }
}

// MARK: - Next step

extension Report {
  private func nextStep(recovery: InstallMode) -> String {
    let escapedPath = profilePath.replacingOccurrences(of: "'", with: "'\\''")
    let retry = "somebody install '\(escapedPath)'"

    if status == .ready {
      return accessHint(retry: retry)
        ?? "Select \(device?.name ?? summary.name) in Xcode and run your app. "
        + "It will request its own permissions."
    }

    switch recovery {
    case .copy:
      return "This copy is separate. The primary is unchanged. "
        + "Start another copy with \(retry) --new"
    case .recreate:
      return "To create a replacement primary from these dates, run \(retry) --recreate"
    case .primary:
      return accessHint(retry: retry) ?? recheckHint(retry: retry)
    }
  }

  private func accessHint(retry: String) -> String? {
    let deniedStores = Store.allCases.filter { stores[$0]?.status == .denied }
    guard !deniedStores.isEmpty else { return nil }

    let names = deniedStores.map { $0.rawValue.capitalized }.joined(separator: ", ")
    return "Give Somebody full access to \(names) in Settings → Apps → Somebody on this iPhone. "
      + "Retry with \(retry)"
  }

  private func recheckHint(retry: String) -> String {
    if status == .partial {
      "Existing records are preserved. Recheck with \(retry). For a clean copy use \(retry) --new"
    } else {
      "Check the error and retry with \(retry)"
    }
  }
}

// MARK: - Text

extension Report: CustomStringConvertible {
  var description: String {
    var lines = ["\(status.rawValue) · Somebody \(version)", "Profile: \(profilePath)"]
    if let device {
      lines.append("\(device.label) · iOS \(device.iOS)")
    }

    for store in Store.allCases {
      guard let report = stores[store] else { continue }
      let count = "\(report.confirmed)/\(report.expected)"
      lines.append("\(store.rawValue): \(count) confirmed (\(report.status.rawValue))")
    }

    if summary.images + summary.videos > 0 {
      lines.append(
        "Planned: \(summary.generatedImages) generated images, \(summary.testClips) test clips, "
          + "\(summary.bundledRecords) bundled records from \(summary.distinctOriginals) originals"
      )
    }

    lines += warnings + errors
    lines.append(nextStep)
    return lines.joined(separator: "\n")
  }
}
