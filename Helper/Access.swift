import Contacts
import EventKit
import Photos

enum Access {
    /// Ask only for the current store, and only when iOS still has no answer.
    /// A write-only Calendar grant cannot support read-back.
    static func needsPrompt(_ store: Store) -> Bool {
        switch store {
        case .photos: PHPhotoLibrary.authorizationStatus(for: .readWrite) == .notDetermined
        case .contacts: CNContactStore.authorizationStatus(for: .contacts) == .notDetermined
        case .calendar: EKEventStore.authorizationStatus(for: .event) == .notDetermined
        case .reminders: EKEventStore.authorizationStatus(for: .reminder) == .notDetermined
        }
    }

    static func require(_ store: Store) async throws {
        switch store {
        case .photos:
            var status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
            if status == .notDetermined {
                status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            }
            guard status == .authorized || status == .limited else {
                throw Problem("Photos read/write access denied or restricted")
            }
        case .contacts:
            if CNContactStore.authorizationStatus(for: .contacts) == .notDetermined {
                _ = try await CNContactStore().requestAccess(for: .contacts)
            }
            let status = CNContactStore.authorizationStatus(for: .contacts)
            guard status == .authorized || status == .limited else {
                throw Problem("Contacts access denied or restricted")
            }
        case .calendar, .reminders:
            let type: EKEntityType = store == .calendar ? .event : .reminder
            if EKEventStore.authorizationStatus(for: type) == .notDetermined {
                let database = EKEventStore()
                if type == .event {
                    _ = try await database.requestFullAccessToEvents()
                } else {
                    _ = try await database.requestFullAccessToReminders()
                }
            }
            let status = EKEventStore.authorizationStatus(for: type)
            guard status == .fullAccess else {
                let reason = status == .writeOnly ? "write-only access" : "access denied or restricted"
                throw Problem(store.rawValue, "\(reason). Full access is needed to check saved records.")
            }
        }
    }
}
