import Foundation

/// Validates a profile and expands its rules into concrete records.
/// Works offline and never touches a simulator.
struct Planner {
  static let maxMediaBytes = 512 * 1024 * 1024

  let profile: Profile
  let clock: ProfileClock
  let idPattern = /[a-z][a-z0-9-]{0,47}/

  private var registeredIDs: Set<String> = []

  static func expand(_ profile: Profile) throws -> Plan {
    guard profile.version == 1 else {
      throw Problem("version", "supported profile version is 1")
    }
    guard profile.generator == 1 else {
      throw Problem("generator", "supported generator version is 1")
    }

    var planner = try Planner(profile: profile, clock: ProfileClock(profile.timeZone))
    return try planner.expand()
  }

  /// IDs are unique across every section of the profile.
  mutating func register(_ id: String, _ field: String) throws {
    try checkID(id, field)
    guard registeredIDs.insert(id).inserted else {
      throw Problem(field, "duplicate ID '\(id)'")
    }
  }

  private mutating func expand() throws -> Plan {
    try checkDescription()
    try checkKind()

    let contacts = try expandContacts()
    let contactIDs = Set(contacts.map(\.id))
    let events = try expandEvents(contactIDs: contactIDs)
    let media = try expandMedia(contactIDs: contactIDs, events: events)
    let reminders = try expandReminders(
      contactIDs: contactIDs,
      eventIDs: Set(events.map(\.id)),
      mediaIDs: Set(media.records.map(\.id))
    )

    let plan = Plan(
      id: profile.id,
      name: profile.name ?? profile.owner ?? profile.id,
      kind: profile.kind,
      anchor: profile.anchor,
      timeZone: profile.timeZone,
      locale: profile.locale,
      seed: profile.seed,
      contacts: contacts,
      events: events,
      reminders: reminders,
      media: media.records,
      estimatedMediaBytes: media.estimatedBytes
    )
    guard !plan.stores.isEmpty else {
      throw Problem("profile", "add at least one record or finite rule")
    }
    return plan
  }

  private func checkDescription() throws {
    try checkID(profile.id, "id")
    try checkText(profile.name, "name", limit: 48)
    try checkText(profile.owner, "owner")
    guard profile.locale.wholeMatch(of: /[a-z]{2}(?:[_-][A-Z]{2})?/) != nil else {
      throw Problem("locale", "expected a language or language and region, e.g. ru_RU")
    }
    try checkRange(profile.seed, 0...Int(Int32.max), "seed")
    _ = try clock.parse(profile.anchor, field: "anchor", dateOnly: true)
  }

  private func checkKind() throws {
    switch profile.kind {
    case .dataset:
      guard profile.owner == nil else {
        throw Problem("owner", "only personas have an owner")
      }
      guard profile.historyMonths == nil else {
        throw Problem("historyMonths", "only for personas")
      }
    case .persona:
      guard profile.owner != nil else {
        throw Problem("owner", "required for a persona")
      }
      try checkRange(profile.historyMonths ?? 12, 1...36, "historyMonths")
    }
  }
}
