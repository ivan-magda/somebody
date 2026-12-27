import Foundation

/// The portable input. Optional sections stay absent unless explicitly requested.
struct Profile: Codable, Sendable {
    var version = 1
    var generator = 1
    let kind: ProfileKind
    let id: String
    var name: String?
    let locale: String
    let timeZone: String
    let anchor: String
    let seed: Int
    var owner: String?
    var historyMonths: Int?
    var contacts: [Person]?
    var contactGroups: [ContactGroup]?
    var events: [EventSpec]?
    var reminders: [ReminderSpec]?
    var media: [MediaSpec]?
    var monthly: [MonthlySeries]?
}

struct ContactGroup: Codable, Sendable {
    let id: String
    let count: Int
    var phonesPerContact: Int?
    var email: Bool?
    var avatar: Bool?
    var organization: String?
}

struct EventSpec: Codable, Sendable {
    let id: String
    let title: String
    let start: String
    let minutes: Int
    var place: Place?
    var notes: String?
    var contactIDs: [String]?
    var recurrence: Recurrence?
}

struct Recurrence: Codable, Sendable {
    let through: String
    let weekdays: [Int]
    var ordinal: Int?
    var except: [String]?
    var include: [String]?
}

struct ReminderSpec: Codable, Sendable {
    let id: String
    let title: String
    var due: String?
    var completedAt: String?
    var notes: String?
    var contactID: String?
    var eventID: String?
    var mediaID: String?
}

struct MediaSpec: Codable, Sendable {
    let id: String
    let template: Template
    var capturedAt: String?
    var offsetMinutes: Int?
    var favorite: Bool?
    var place: Place?
    var title: String?
    var detail: String?
    var value: String?
    var displayDate: String?
    var asset: String?
    var eventID: String?
    var contactID: String?
}

struct MonthlySeries: Codable, Sendable {
    let id: String
    let from: String
    let months: Int
    let perMonth: Int
    var skipMonths: [String]?
    var template: Template?
    var place: Place?
    var favorite: Bool?
    var title: String?
}
