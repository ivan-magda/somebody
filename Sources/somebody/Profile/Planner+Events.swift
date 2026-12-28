import Foundation

extension Planner {
  /// Every occurrence of a recurring event becomes an event of its own.
  mutating func expandEvents(contactIDs: Set<String>) throws -> [Appointment] {
    var events: [Appointment] = []
    for (index, spec) in (profile.events ?? []).enumerated() {
      let field = "events[\(index)]"
      try checkEvent(spec, contactIDs: contactIDs, field: field)

      let start = try clock.parse(spec.start, field: field + ".start")
      var startDates = [start]
      if let rule = spec.recurrence {
        startDates = try occurrences(of: rule, from: start, field: field + ".recurrence")
      }
      try checkRange(
        events.count + startDates.count,
        1...1500,
        field + " (total calendar events)"
      )

      for date in startDates {
        events.append(try appointment(for: spec, startingAt: date, field: field))
      }
    }
    return events
  }

  private mutating func checkEvent(
    _ spec: EventSpec,
    contactIDs: Set<String>,
    field: String
  ) throws {
    try register(spec.id, field + ".id")
    try checkText(spec.title, field + ".title")
    try checkText(spec.notes, field + ".notes", limit: 1000)
    try checkPlace(spec.place, field + ".place")
    try checkRange(spec.minutes, 1...10080, field + ".minutes")

    let linkedIDs = spec.contactIDs ?? []
    try checkRange(linkedIDs.count, 0...500, field + ".contactIDs")
    guard Set(linkedIDs).count == linkedIDs.count else {
      throw Problem(field + ".contactIDs", "a contact can be linked only once per event")
    }
    for (index, id) in linkedIDs.enumerated() {
      try checkReference(id, in: contactIDs, field + ".contactIDs[\(index)]")
    }
  }

  private func appointment(
    for spec: EventSpec,
    startingAt start: Date,
    field: String
  ) throws -> Appointment {
    let end = start.addingTimeInterval(TimeInterval(spec.minutes * 60))
    try checkRange(
      clock.calendar.component(.year, from: end),
      ProfileClock.supportedYears,
      field + ".minutes (end year)"
    )

    return Appointment(
      id: spec.recurrence == nil ? spec.id : spec.id + "." + clock.day(start),
      title: spec.title,
      start: start,
      end: end,
      place: spec.place,
      notes: spec.notes,
      contactIDs: spec.contactIDs
    )
  }
}

// MARK: - Recurrence

extension Planner {
  /// Expand in calendar days, preserving wall time across offset changes.
  /// End dates are inclusive.
  private func occurrences(
    of rule: Recurrence,
    from start: Date,
    field: String
  ) throws -> [Date] {
    let firstDay = clock.calendar.startOfDay(for: start)
    let lastDay = try clock.parse(rule.through, field: field + ".through", dateOnly: true)
    guard lastDay >= firstDay, lastDay <= (try clock.adding(.month, 36, to: firstDay)) else {
      throw Problem(field + ".through", "must be within 36 months of the start date")
    }
    try checkWeekdays(of: rule, field: field)

    var days = try matchingDays(for: rule, in: firstDay...lastDay)
    try applyExceptions(of: rule, to: &days, in: firstDay...lastDay, field: field)
    guard !days.isEmpty else { throw Problem(field, "rule yields no dates") }

    let timeSuffix = String(clock.local(start).dropFirst("YYYY-MM-DD".count))
    return try days.sorted().map { try clock.parse($0 + timeSuffix, field: field) }
  }

  private func checkWeekdays(of rule: Recurrence, field: String) throws {
    let weekdays = Set(rule.weekdays)
    let areDistinct = weekdays.count == rule.weekdays.count
    guard !weekdays.isEmpty, areDistinct, weekdays.isSubset(of: 1...7) else {
      throw Problem(field + ".weekdays", "expected distinct ISO weekdays (1 Monday … 7 Sunday)")
    }

    if let ordinal = rule.ordinal {
      try checkRange(ordinal, 1...5, field + ".ordinal")
    }
  }

  private func matchingDays(
    for rule: Recurrence,
    in range: ClosedRange<Date>
  ) throws -> Set<String> {
    var days = Set<String>()
    var day = range.lowerBound
    while day <= range.upperBound {
      // Foundation counts weekdays from Sunday = 1, ISO from Monday = 1.
      let weekday = (clock.calendar.component(.weekday, from: day) + 5) % 7 + 1
      let ordinal = (clock.calendar.component(.day, from: day) - 1) / 7 + 1
      if rule.weekdays.contains(weekday), rule.ordinal == nil || rule.ordinal == ordinal {
        days.insert(clock.day(day))
      }
      day = clock.calendar.startOfDay(for: try clock.adding(.day, 1, to: day))
    }
    return days
  }

  private func applyExceptions(
    of rule: Recurrence,
    to days: inout Set<String>,
    in range: ClosedRange<Date>,
    field: String
  ) throws {
    let excludedDays = rule.except ?? []
    for (index, day) in excludedDays.enumerated() {
      guard days.remove(day) != nil else {
        throw Problem(field + ".except[\(index)]", "expected a matching occurrence date")
      }
    }

    for (index, day) in (rule.include ?? []).enumerated() {
      let includeField = field + ".include[\(index)]"
      let date = try clock.parse(day, field: includeField, dateOnly: true)
      guard range.contains(date), !excludedDays.contains(day), days.insert(day).inserted else {
        throw Problem(includeField, "expected a new date in the recurrence range")
      }
    }
  }
}
