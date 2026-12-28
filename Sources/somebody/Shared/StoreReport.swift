import Foundation

enum StoreStatus: String, Codable, Sendable {
  case skipped
  case queued

  case checking
  case permission
  case writing
  case verifying

  case verified
  case denied
  case changed
  case uncertain
  case blocked
  case failed
}

struct StoreReport: Codable, Sendable {
  let expected: Int
  var confirmed = 0
  var status: StoreStatus
  var attempted = false
  var errors: [String] = []

  /// Count the records that were found unchanged and explain every other one.
  mutating func check(
    expectedIDs: [String],
    saved: SavedRecords,
    differences: [String: [String]],
    pending: Bool
  ) {
    let unexpectedIDs = Set(saved.ids.keys).subtracting(expectedIDs)
    for id in unexpectedIDs.sorted() {
      errors.append("\(id): unexpected record in receipt")
    }

    let ambiguousIDs = Self.idsSharingSystemIdentifier(in: saved)
    for id in expectedIDs {
      if saved.ids[id]?.isEmpty != false {
        errors.append("\(id): no recorded system identifier")
      } else if ambiguousIDs.contains(id) {
        errors.append("\(id): duplicate system identifier")
      } else if let changes = differences[id], !changes.isEmpty {
        errors.append("\(id): " + changes.joined(separator: ", "))
      } else {
        confirmed += 1
      }
    }

    if errors.isEmpty && confirmed == expected {
      status = .verified
    } else if pending {
      status = .uncertain
      errors.append("A previous write could not be confirmed. It was not repeated.")
    } else {
      status = .changed
    }
  }

  private static func idsSharingSystemIdentifier(in saved: SavedRecords) -> Set<String> {
    let idsBySystemIdentifier = Dictionary(grouping: saved.ids.keys) { saved.ids[$0] }
    let shared = idsBySystemIdentifier.values.filter { $0.count > 1 }
    return Set(shared.joined())
  }
}
