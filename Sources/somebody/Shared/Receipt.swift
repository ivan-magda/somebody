import Foundation

/// Local to an installation. A portable profile never contains Apple identifiers.
struct SavedRecords: Codable, Sendable {
  var containerID: String?

  /// System identifiers keyed by the record IDs of the profile.
  var ids: [String: String] = [:]
}

/// Ties a receipt to one iPhone, one installation and one version of the profile.
struct InstallationBinding: Codable, Sendable, Equatable {
  let udid: UUID
  let token: UUID
  let digest: String
}

/// A key is absent only if the store has never been attempted. A pending entry
/// survives termination between a framework commit and local confirmation.
struct Receipt: Codable, Sendable {
  let binding: InstallationBinding
  var saved: [String: SavedRecords] = [:]
  var pending: Set<String> = []

  func checked(_ expected: InstallationBinding) throws -> Receipt {
    guard binding == expected, pending.isSubset(of: saved.keys) else {
      throw Problem("The installation receipt does not match this iPhone and profile. Use --new.")
    }
    return self
  }
}
