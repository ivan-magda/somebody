import CoreLocation
import EventKit
import Foundation

/// Writes events and reminders to a calendar and a list of their own.
enum EventKitStore {
  fileprivate static let containerTitle = "Somebody"

  static func write(
    _ store: Store,
    plan: Plan,
    beforeCommit: (SavedRecords) throws -> Void
  ) throws -> SavedRecords {
    let type = try entityType(of: store)
    let calendar = try calendar(for: plan)
    let database = EKEventStore()
    let container = try makeContainer(for: type, store: store, in: database)

    var items: [String: EKCalendarItem] = [:]
    if type == .event {
      for spec in plan.events {
        let event = makeEvent(for: spec, in: database, zone: calendar.timeZone)
        event.calendar = container
        try database.save(event, span: .thisEvent, commit: false)
        items[spec.id] = event
      }
    } else {
      for spec in plan.reminders {
        let reminder = makeReminder(for: spec, in: database, calendar: calendar)
        reminder.calendar = container
        try database.save(reminder, commit: false)
        items[spec.id] = reminder
      }
    }

    // The system can assign its final identifiers during the commit.
    func savedRecords() -> SavedRecords {
      SavedRecords(
        containerID: container.calendarIdentifier,
        ids: items.mapValues(\.calendarItemIdentifier)
      )
    }
    try beforeCommit(savedRecords())
    try database.commit()
    return savedRecords()
  }

  /// Return the differences for every record that does not match the profile.
  static func verify(
    _ store: Store,
    plan: Plan,
    saved: SavedRecords
  ) throws -> [String: [String]] {
    let type = try entityType(of: store)
    let verifier = Verifier(calendar: try calendar(for: plan), saved: saved)

    var differences: [String: [String]] = [:]
    if type == .event {
      for spec in plan.events {
        differences[spec.id] = verifier.differences(from: spec)
      }
    } else {
      for spec in plan.reminders {
        differences[spec.id] = verifier.differences(from: spec)
      }
    }
    return differences
  }

  private static func entityType(of store: Store) throws -> EKEntityType {
    switch store {
    case .calendar:
      .event
    case .reminders:
      .reminder
    case .photos, .contacts:
      throw Problem("Expected calendar or reminders")
    }
  }

  private static func calendar(for plan: Plan) throws -> Calendar {
    guard let zone = TimeZone(identifier: plan.timeZone) else {
      throw Problem("timeZone", "Unknown on this device: \(plan.timeZone)")
    }

    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    return calendar
  }
}

// MARK: - Writing

extension EventKitStore {
  private static func makeContainer(
    for type: EKEntityType,
    store: Store,
    in database: EKEventStore
  ) throws -> EKCalendar {
    let writableLocalCalendar = database.calendars(for: type).first { calendar in
      calendar.source?.sourceType == .local && calendar.allowsContentModifications
    }
    guard let source = writableLocalCalendar?.source else {
      throw Problem(store.rawValue, "No writable local source available")
    }

    let container = EKCalendar(for: type, eventStore: database)
    container.title = containerTitle
    container.source = source
    try database.saveCalendar(container, commit: false)
    return container
  }

  private static func makeEvent(
    for spec: Appointment,
    in database: EKEventStore,
    zone: TimeZone
  ) -> EKEvent {
    let event = EKEvent(eventStore: database)
    event.title = spec.title
    event.notes = spec.notes
    event.timeZone = zone
    event.startDate = spec.start
    event.endDate = spec.end
    event.structuredLocation = spec.place.map(makeLocation)
    return event
  }

  private static func makeLocation(for place: Place) -> EKStructuredLocation {
    let location = EKStructuredLocation(title: place.name)
    if let latitude = place.latitude, let longitude = place.longitude {
      location.geoLocation = CLLocation(latitude: latitude, longitude: longitude)
    }
    return location
  }

  private static func makeReminder(
    for spec: Reminder,
    in database: EKEventStore,
    calendar: Calendar
  ) -> EKReminder {
    let reminder = EKReminder(eventStore: database)
    reminder.title = spec.title
    reminder.notes = spec.notes
    if let due = dueComponents(for: spec, in: calendar) {
      // On iOS a due date requires a start date as well.
      reminder.startDateComponents = due
      reminder.dueDateComponents = due
    }
    // Assigning isCompleted would set the completion date to now.
    reminder.completionDate = spec.completedAt
    return reminder
  }

  fileprivate static func dueComponents(
    for spec: Reminder,
    in calendar: Calendar
  ) -> DateComponents? {
    guard let due = spec.due else { return nil }

    guard spec.dateOnly else {
      return calendar.dateComponents(
        [.calendar, .timeZone, .year, .month, .day, .hour, .minute, .second],
        from: due
      )
    }

    // Extract the profile's civil day, then leave it floating in Reminders.
    var day = calendar.dateComponents([.year, .month, .day], from: due)
    day.calendar = Calendar(identifier: .gregorian)
    return day
  }
}

// MARK: - Verification

/// Compares the items that iOS returns for the saved identifiers with the plan.
private struct Verifier {
  let calendar: Calendar
  let saved: SavedRecords
  let database = EKEventStore()

  func differences(from spec: Appointment) -> [String]? {
    differences(for: spec.id) { (event: EKEvent) in
      commonChanges(to: event, title: spec.title, notes: spec.notes)
        + changes(to: event, from: spec)
    }
  }

  func differences(from spec: Reminder) -> [String]? {
    differences(for: spec.id) { (reminder: EKReminder) in
      commonChanges(to: reminder, title: spec.title, notes: spec.notes)
        + changes(to: reminder, from: spec)
    }
  }

  /// Return nil if the saved item exists and has no changes.
  private func differences<Item: EKCalendarItem>(
    for id: String,
    changes: (Item) -> [String]
  ) -> [String]? {
    guard let identifier = saved.ids[id] else {
      return ["missing saved identifier"]
    }
    guard let item = database.calendarItem(withIdentifier: identifier) as? Item else {
      return ["missing or unavailable"]
    }

    let fields = changes(item)
    return fields.isEmpty ? nil : fields.map { "\($0) changed" }
  }

  private func commonChanges(
    to item: EKCalendarItem,
    title: String,
    notes: String?
  ) -> [String] {
    var fields: [String] = []
    let isInContainer = item.calendar?.calendarIdentifier == saved.containerID
    if !isInContainer || item.calendar?.title != EventKitStore.containerTitle {
      fields.append("calendar")
    }
    if item.title != title { fields.append("title") }
    if item.notes != notes { fields.append("notes") }
    if item.hasRecurrenceRules { fields.append("recurrence") }
    return fields
  }

  private func changes(
    to event: EKEvent,
    from spec: Appointment
  ) -> [String] {
    var fields: [String] = []
    if event.isAllDay { fields.append("all-day status") }
    if event.startDate != spec.start { fields.append("start") }
    if event.endDate != spec.end { fields.append("end") }
    if event.timeZone != calendar.timeZone { fields.append("timeZone") }
    if event.location != spec.place?.name { fields.append("place") }

    let coordinate = event.structuredLocation?.geoLocation?.coordinate
    let isSameLatitude = coordinate?.latitude == spec.place?.latitude
    let isSameLongitude = coordinate?.longitude == spec.place?.longitude
    if !isSameLatitude || !isSameLongitude { fields.append("coordinates") }
    return fields
  }

  private func changes(
    to reminder: EKReminder,
    from spec: Reminder
  ) -> [String] {
    var fields: [String] = []
    let expected = EventKitStore.dueComponents(for: spec, in: calendar)
    let actual = reminder.dueDateComponents
    let components: [Calendar.Component] = [.year, .month, .day, .hour, .minute, .second]
    let isSameDue = components.allSatisfy { component in
      actual?.value(for: component) == expected?.value(for: component)
    }
    if !isSameDue { fields.append("due") }
    if actual?.timeZone != expected?.timeZone { fields.append("timeZone") }

    if reminder.isCompleted != (spec.completedAt != nil) { fields.append("completion") }
    if reminder.completionDate != spec.completedAt { fields.append("completedAt") }
    return fields
  }
}
