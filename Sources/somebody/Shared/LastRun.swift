import Foundation

/// A historical result for display only. Never use it to authorize a write or deletion.
struct LastRun: Codable, Sendable {
  struct Counts: Codable, Sendable {
    let status: StoreStatus
    let expected: Int
    let confirmed: Int
  }

  let runID: UUID
  let profileName: String
  let isCopy: Bool
  let date: Date
  let outcome: Outcome?
  let stores: [String: Counts]

  init(
    runID: UUID,
    profileName: String,
    isCopy: Bool,
    outcome: Outcome? = nil,
    reports: [String: StoreReport] = [:]
  ) {
    self.runID = runID
    self.profileName = profileName
    self.isCopy = isCopy
    date = .now
    self.outcome = outcome
    stores = reports.filter { $0.value.expected > 0 }.mapValues { report in
      Counts(status: report.status, expected: report.expected, confirmed: report.confirmed)
    }
  }

  static func file(in documents: URL) -> URL {
    documents.appendingPathComponent("LastRun.json")
  }
}
