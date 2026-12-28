import Foundation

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
  case date
  case poster
  case receipt
  case timetable
  case clip
  case bundled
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
