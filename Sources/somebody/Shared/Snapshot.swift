import Foundation

enum Outcome: String, Codable, Sendable {
  case ready
  case partial
  case failed

  var exitCode: Int32 {
    switch self {
    case .ready: 0
    case .partial: 2
    case .failed: 1
    }
  }
}

/// The state of a whole import. The helper publishes it after every step.
struct Snapshot: Codable, Sendable {
  var stores: [String: StoreReport] = [:]
  var timeZone: String?
  var message = "Starting Somebody"
  var done = false
  var errors: [String] = []

  init(plan: Plan, receipt: Receipt? = nil) {
    for store in Store.allCases {
      let count = plan.ids(for: store).count
      stores[store] = StoreReport(
        expected: count,
        status: count == 0 ? .skipped : .queued,
        attempted: receipt?.saved[store] != nil
      )
    }
  }

  var outcome: Outcome {
    if done && errors.isEmpty && isEveryRecordVerified {
      return .ready
    }

    let hasTouchedStores = stores.values.contains { $0.attempted || $0.confirmed > 0 }
    return hasTouchedStores ? .partial : .failed
  }

  var isWaitingForPermission: Bool {
    stores.values.contains { $0.status == .permission }
  }

  var isWaitingForPhotosPermission: Bool {
    stores[.photos]?.status == .permission
  }

  private var isEveryRecordVerified: Bool {
    let requested = stores.values.filter { $0.expected > 0 }
    return !requested.isEmpty
      && requested.allSatisfy { report in
        report.status == .verified
          && report.errors.isEmpty
          && report.confirmed == report.expected
      }
  }
}
