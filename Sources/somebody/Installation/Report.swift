import Foundation

/// The result of one install command, for people and for agents.
struct Report: Encodable {
  var status: Outcome = .failed
  let stateDirectory: String
  let profilePath: String
  let digest: String
  let version = CLI.version
  let summary: Summary

  var device: Device?
  var templateUDID: UUID?
  var removal: Removal?
  var deviceTimeZone: String?
  var stores: [String: StoreReport]
  var errors: [String] = []
  var warnings: [String] = []

  var elapsedSeconds: Double = 0
  var bootSeconds: Double?
  var permissionSeconds: Double = 0
  var stagedMediaBytes = 0
  var nextStep = ""

  init(_ input: Input, home: URL = Registry.home) {
    stateDirectory = home.path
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

  mutating func finish(
    since start: ContinuousClock.Instant,
    recovery: InstallMode,
    builtIn: BuiltInProfile? = nil
  ) {
    elapsedSeconds = start.duration(to: .now).seconds
    if let deviceTimeZone, deviceTimeZone != summary.timeZone {
      warnings.append(
        """
        Profile time zone: \(summary.timeZone). iPhone: \(deviceTimeZone). \
        Apps may show times in the iPhone’s zone.
        """
      )
    }
    if let device, removal == nil {
      warnings.append(
        "For removal, inspect \(device.label) in Device Hub. Ownership is unverified."
      )
    }
    nextStep = nextStep(recovery: recovery, builtIn: builtIn)
  }
}

// MARK: - Next step

extension Report {
  private func nextStep(recovery: InstallMode, builtIn: BuiltInProfile?) -> String {
    // A file retry cannot recreate a missing primary automatically.
    let argument: String
    if let builtIn, recovery == .primary, status == .failed {
      argument = builtIn.rawValue
    } else {
      argument = shellQuoted(profilePath)
    }

    let retry = localCommand("install \(argument)", in: stateDirectory)
    if status == .ready {
      if let hint = accessHint(retry: retry) {
        return hint
      }

      let name = device?.name ?? summary.name
      return """
        Select \(name) in Xcode and run your app. \
        It will request its own permissions.
        """
    }

    switch recovery {
    case .copy(.fresh):
      return """
        This copy is separate. The primary is unchanged. \
        Start another copy with \(retry) --new
        """

    case .copy(.clone):
      return """
        The primary is unchanged. Use --new for a fresh iPhone. \
        To request another clone, run \(retry) --clone
        """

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
    return """
      Give Somebody full access to \(names) in Settings → Apps → Somebody on this iPhone. \
      Retry with \(retry)
      """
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
    var text: String
    if status == .ready, let device {
      text = readyDescription(device: device)
    } else {
      text = detailedDescription
    }

    if let templateUDID {
      text += "\nTemplate UDID: \(templateUDID.uuidString)"
    }
    if let removal {
      text += "\nDelete this \(removal.kind) and all its apps and data:\n\(removal.command)"
    }
    return text
  }

  private func readyDescription(device: Device) -> String {
    let confirmedCount = stores.values.reduce(0) { $0 + $1.confirmed }
    let storeCounts = summary.stores.map { store in
      "\(store.rawValue.capitalized) \(stores[store]?.confirmed ?? 0)"
    }

    var lines = [
      "",
      "Ready · \(confirmedCount) verified in \(Int(elapsedSeconds))s · Somebody \(version)",
      storeCounts.joined(separator: " · "),
      nextStep,
      "iOS \(device.iOS) · UDID \(device.id)",
      "Profile: \(profilePath)",
    ]
    if let media = summary.mediaDescription {
      lines.append(media)
    }
    if stagedMediaBytes > 0 {
      lines.append("iOS may use extra CPU for a few minutes while Photos analyzes new media.")
    }
    lines += warnings
    return lines.joined(separator: "\n")
  }

  private var detailedDescription: String {
    var lines = ["\(status.rawValue) · Somebody \(version)", "Profile: \(profilePath)"]
    if let device {
      lines.append("\(device.label) · iOS \(device.iOS)")
    }

    for store in Store.allCases {
      guard let report = stores[store] else { continue }
      let count = "\(report.confirmed)/\(report.expected)"
      lines.append("\(store.rawValue): \(count) confirmed (\(report.status.rawValue))")
    }

    if let media = summary.mediaDescription {
      lines.append("Planned \(media.lowercased())")
    }
    lines += warnings + errors
    lines.append(nextStep)
    return lines.joined(separator: "\n")
  }
}
