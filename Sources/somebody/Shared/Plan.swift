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

  var estimatedMediaBytes = 0

  var stores: [Store] {
    Store.allCases.filter { !ids(for: $0).isEmpty }
  }

  func ids(for store: Store) -> [String] {
    switch store {
    case .photos: media.map(\.id)
    case .contacts: contacts.map(\.id)
    case .calendar: events.map(\.id)
    case .reminders: reminders.map(\.id)
    }
  }
}

enum Store: String, Codable, CaseIterable, Sendable {
  case photos
  case contacts
  case calendar
  case reminders
}

enum ProfileKind: String, Codable, Sendable {
  case dataset
  case persona
}

/// The files shared by the Mac and the iPhone key their stores by raw value.
extension Dictionary where Key == String {
  subscript(store: Store) -> Value? {
    get { self[store.rawValue] }
    set { self[store.rawValue] = newValue }
  }
}
