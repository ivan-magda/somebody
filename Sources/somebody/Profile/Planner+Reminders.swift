import Foundation

extension Planner {
  mutating func expandReminders(
    contactIDs: Set<String>,
    eventIDs: Set<String>,
    mediaIDs: Set<String>
  ) throws -> [Reminder] {
    let specs = profile.reminders ?? []
    try checkRange(specs.count, 0...500, "reminders")

    return try specs.enumerated().map { index, spec in
      let field = "reminders[\(index)]"
      try register(spec.id, field + ".id")
      try checkText(spec.title, field + ".title")
      try checkText(spec.notes, field + ".notes", limit: 1000)
      try checkReference(spec.contactID, in: contactIDs, field + ".contactID")
      try checkReference(spec.eventID, in: eventIDs, field + ".eventID")
      try checkReference(spec.mediaID, in: mediaIDs, field + ".mediaID")
      return try reminder(for: spec, field: field)
    }
  }

  private func reminder(for spec: ReminderSpec, field: String) throws -> Reminder {
    let isDateOnly = spec.due?.count == "YYYY-MM-DD".count
    let due = try spec.due.map {
      try clock.parse($0, field: field + ".due", dateOnly: isDateOnly)
    }
    let completedAt = try spec.completedAt.map {
      try clock.parse($0, field: field + ".completedAt")
    }

    return Reminder(
      id: spec.id,
      title: spec.title,
      due: due,
      dateOnly: isDateOnly,
      completedAt: completedAt,
      notes: spec.notes,
      contactID: spec.contactID,
      eventID: spec.eventID,
      mediaID: spec.mediaID
    )
  }
}
