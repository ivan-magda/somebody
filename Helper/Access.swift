import Contacts
import EventKit
import Photos

/// Asks iOS for access to one store at a time.
enum Access {
  /// Ask only for the current store, and only when iOS still has no answer.
  static func needsPrompt(_ store: Store) -> Bool {
    switch store {
    case .photos:
      PHPhotoLibrary.authorizationStatus(for: .readWrite) == .notDetermined
    case .contacts:
      CNContactStore.authorizationStatus(for: .contacts) == .notDetermined
    case .calendar:
      EKEventStore.authorizationStatus(for: .event) == .notDetermined
    case .reminders:
      EKEventStore.authorizationStatus(for: .reminder) == .notDetermined
    }
  }

  static func require(_ store: Store) async throws {
    if needsPrompt(store) {
      try await request(store)
    }

    switch store {
    case .photos:
      let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
      guard status == .authorized || status == .limited else {
        throw Problem("Photos read/write access denied or restricted")
      }
    case .contacts:
      let status = CNContactStore.authorizationStatus(for: .contacts)
      guard status == .authorized || status == .limited else {
        throw Problem("Contacts access denied or restricted")
      }
    case .calendar:
      try requireFullAccess(to: .event)
    case .reminders:
      try requireFullAccess(to: .reminder)
    }
  }

  private static func request(_ store: Store) async throws {
    switch store {
    case .photos:
      _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
    case .contacts:
      _ = try await CNContactStore().requestAccess(for: .contacts)
    case .calendar:
      _ = try await EKEventStore().requestFullAccessToEvents()
    case .reminders:
      _ = try await EKEventStore().requestFullAccessToReminders()
    }
  }

  /// A write-only Calendar grant cannot support read-back.
  private static func requireFullAccess(to type: EKEntityType) throws {
    let status = EKEventStore.authorizationStatus(for: type)
    guard status != .fullAccess else { return }

    let reason =
      status == .writeOnly ? "Calendar access is write-only" : "Access denied or restricted"
    throw Problem("\(reason). Full access is needed to check saved records.")
  }
}
