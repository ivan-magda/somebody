import Foundation

/// Compiled into both the CLI and the Simulator app. Only concrete records cross
/// that boundary. Dates here are instants, resolved on the Mac in the profile zone.
struct Plan: Codable, Equatable, Sendable {
    let id: String
    let name: String
    let kind: ProfileKind
    let anchor: String
    let timeZone: String
    let locale: String
    let seed: Int
    let contacts: [Person]
    let events: [Appointment]
    let reminders: [Reminder]
    let media: [Media]

    var estimatedMediaBytes: Int = 0

    func ids(for store: Store) -> [String] {
        switch store {
        case .photos: media.map(\.id)
        case .contacts: contacts.map(\.id)
        case .calendar: events.map(\.id)
        case .reminders: reminders.map(\.id)
        }
    }

    var stores: [Store] { Store.allCases.filter { !ids(for: $0).isEmpty } }
}

enum Store: String, Codable, CaseIterable, Sendable {
    case photos, contacts, calendar, reminders
}

enum ProfileKind: String, Codable, Sendable {
    case dataset, persona
}

struct Person: Codable, Equatable, Sendable {
    let id: String
    var givenName: String?
    var familyName: String?
    var nickname: String?
    var organization: String?
    var phones: [String]?
    var emails: [String]?
    var avatar: Bool?
}

struct Place: Codable, Equatable, Sendable {
    let name: String
    var latitude: Double?
    var longitude: Double?
}

struct Appointment: Codable, Equatable, Sendable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    var place: Place?
    var notes: String?
    var contactIDs: [String]?
}

struct Reminder: Codable, Equatable, Sendable {
    let id: String
    let title: String
    var due: Date?
    var dateOnly: Bool = false
    var completedAt: Date?
    var notes: String?
    var contactID: String?
    var eventID: String?
    var mediaID: String?
}

enum Template: String, Codable, Sendable {
    case date, poster, receipt, timetable, clip, bundled
}

struct Media: Codable, Equatable, Sendable {
    let id: String
    let template: Template
    let capturedAt: Date
    let favorite: Bool
    var place: Place?
    var title: String?
    var detail: String?
    var value: String?
    var displayDate: String?
    var asset: String?
    var eventID: String?
    var contactID: String?

    var isVideo: Bool { template == .clip || asset?.hasSuffix(".mov") == true }
    var filename: String { id + (isVideo ? ".mov" : ".jpg") }
}
