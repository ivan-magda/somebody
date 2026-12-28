import Foundation

extension Planner {
  mutating func expandMedia(
    contactIDs: Set<String>,
    events: [Appointment]
  ) throws -> MediaCollection {
    let occurrencesByEventID = Dictionary(grouping: events, by: \.eventSpecID)
    var collection = MediaCollection()

    for (index, spec) in (profile.media ?? []).enumerated() {
      let field = "media[\(index)]"
      try register(spec.id, field + ".id")
      try checkReference(spec.contactID, in: contactIDs, field + ".contactID")
      try checkPlace(spec.place, field + ".place")
      try checkArtwork(spec, field: field)

      let occurrences = spec.eventID.flatMap { occurrencesByEventID[$0] } ?? []
      if let id = spec.eventID, occurrences.isEmpty {
        throw Problem(field + ".eventID", "unknown ID '\(id)'")
      }
      for media in try records(for: spec, occurrences: occurrences, field: field) {
        try collection.add(media, field: field)
      }
    }

    for (index, series) in (profile.monthly ?? []).enumerated() {
      let field = "monthly[\(index)]"
      try register(series.id, field + ".id")
      try addSeries(series, to: &collection, field: field)
    }
    return collection
  }

  /// A fixed time gives one record. An offset gives one per event occurrence.
  private func records(
    for spec: MediaSpec,
    occurrences: [Appointment],
    field: String
  ) throws -> [Media] {
    switch (spec.capturedAt, spec.offsetMinutes) {
    case (let capturedAt?, nil):
      if let occurrence = occurrences.first, occurrence.id != spec.eventID {
        throw Problem(field + ".eventID", "use offsetMinutes to follow a recurring event")
      }
      let date = try clock.parse(capturedAt, field: field + ".capturedAt")
      return [spec.record(id: spec.id, at: date)]

    case (nil, let offset?):
      guard !occurrences.isEmpty else {
        throw Problem(field + ".eventID", "required with offsetMinutes")
      }
      try checkRange(offset, -10080...10080, field + ".offsetMinutes")
      return try occurrences.map { event in
        let date = event.start.addingTimeInterval(TimeInterval(offset * 60))
        try checkRange(
          clock.calendar.component(.year, from: date),
          ProfileClock.supportedYears,
          field + ".offsetMinutes (year)"
        )
        return spec.record(id: spec.id + event.occurrenceSuffix, at: date, during: event)
      }

    default:
      throw Problem(
        field + ".capturedAt",
        "specify either capturedAt or offsetMinutes with eventID"
      )
    }
  }
}

extension Appointment {
  /// Occurrences of a recurring event are named "event.YYYY-MM-DD".
  fileprivate var eventSpecID: String { String(id.prefix { $0 != "." }) }
  fileprivate var occurrenceSuffix: String { String(id.drop { $0 != "." }) }
}

extension MediaSpec {
  fileprivate func record(id: String, at date: Date, during event: Appointment? = nil) -> Media {
    Media(
      id: id,
      template: template,
      capturedAt: date,
      favorite: favorite ?? false,
      place: place ?? event?.place,
      title: title,
      detail: detail,
      value: value,
      displayDate: displayDate,
      asset: asset,
      eventID: event?.id ?? eventID,
      contactID: contactID
    )
  }
}

// MARK: - Artwork validation

extension Planner {
  private func checkArtwork(_ spec: MediaSpec, field: String) throws {
    try checkText(spec.title, field + ".title", limit: 48)
    try checkText(spec.detail, field + ".detail", limit: 72)
    try checkText(spec.value, field + ".value", limit: 32)

    if [.timetable, .poster, .receipt].contains(spec.template), spec.title == nil {
      throw Problem(field + ".title", "required for \(spec.template.rawValue)")
    }
    try checkAsset(spec, field: field)
    if spec.template == .timetable, !isDepartureTime(spec.value) {
      throw Problem(field + ".value", "a timetable needs a departure time HH:mm")
    }
    try checkDisplayDate(spec, field: field)
    try checkUnusedOverlays(spec, field: field)
    if spec.template == .receipt, spec.value == nil {
      throw Problem(field + ".value", "a receipt needs a total including the currency")
    }
  }

  private func checkAsset(_ spec: MediaSpec, field: String) throws {
    if spec.template == .bundled, spec.asset == nil {
      throw Problem(field + ".asset", "required for bundled media")
    }
    if spec.template != .bundled, spec.asset != nil {
      throw Problem(field + ".asset", "only valid with template bundled")
    }
  }

  private func isDepartureTime(_ value: String?) -> Bool {
    value?.wholeMatch(of: /(?:[01][0-9]|2[0-3]):[0-5][0-9]/) != nil
  }

  private func checkDisplayDate(_ spec: MediaSpec, field: String) throws {
    guard let day = spec.displayDate else { return }
    guard spec.template == .timetable || spec.template == .poster else {
      throw Problem(field + ".displayDate", "only valid with timetable or poster")
    }
    _ = try clock.parse(day, field: field + ".displayDate", dateOnly: true)
  }

  private func checkUnusedOverlays(_ spec: MediaSpec, field: String) throws {
    guard [.bundled, .clip, .date].contains(spec.template) else { return }

    if spec.detail != nil {
      throw Problem(field + ".detail", "only for posters, timetables and receipts")
    }
    if spec.value != nil {
      throw Problem(field + ".value", "only for posters, timetables and receipts")
    }
    if spec.template == .bundled, spec.title != nil {
      throw Problem(field + ".title", "bundled media has no overlays")
    }
  }
}

// MARK: - Monthly series

extension Planner {
  private func addSeries(
    _ series: MonthlySeries,
    to collection: inout MediaCollection,
    field: String
  ) throws {
    try checkSeries(series, field: field)
    let firstMonth = try clock.parse(
      series.from + "-01",
      field: field + ".from (YYYY-MM)",
      dateOnly: true
    )

    var skippedMonths = Set(series.skipMonths ?? [])
    let areDistinct = skippedMonths.count == (series.skipMonths ?? []).count
    guard areDistinct, skippedMonths.count < series.months else {
      throw Problem(
        field + ".skipMonths",
        "use distinct months and leave at least one active month"
      )
    }

    for monthIndex in 0..<series.months {
      let month = try clock.adding(.month, monthIndex, to: firstMonth)
      let monthName = String(clock.day(month).prefix("YYYY-MM".count))
      if skippedMonths.remove(monthName) != nil { continue }

      for position in 0..<series.perMonth {
        let date = try captureDate(
          at: position,
          of: series.perMonth,
          in: (monthIndex, month),
          field: field
        )
        try collection.add(
          Media(
            id: "\(series.id).\(monthName).\(position + 1)",
            template: series.template ?? .date,
            capturedAt: date,
            favorite: series.favorite ?? false,
            place: series.place,
            title: series.title
          ),
          field: field
        )
      }
    }

    if let unknownMonth = skippedMonths.min() {
      throw Problem(field + ".skipMonths", "'\(unknownMonth)' is outside the series")
    }
  }

  private func checkSeries(_ series: MonthlySeries, field: String) throws {
    try checkRange(series.months, 1...36, field + ".months")
    try checkRange(series.perMonth, 1...100, field + ".perMonth")
    try checkText(series.title, field + ".title", limit: 48)
    try checkPlace(series.place, field + ".place")
    guard [nil, .date, .clip].contains(series.template) else {
      throw Problem(field + ".template", "expected date or clip")
    }
  }

  /// Midpoints of equal bins give exact counts even in short Februarys.
  /// Hours and minutes vary, but each result stays inside its own day.
  private func captureDate(
    at position: Int,
    of count: Int,
    in month: (index: Int, start: Date),
    field: String
  ) throws -> Date {
    guard let days = clock.calendar.range(of: .day, in: .month, for: month.start) else {
      throw Problem(field + ".from", "invalid month")
    }

    let day = (2 * position + 1) * days.count / (2 * count) + 1
    let minutesAfterEight = (profile.seed + month.index * 59 + position * 137) % 720
    let monthName = clock.day(month.start).prefix("YYYY-MM".count)
    let dayAndTime = String(
      format: "-%02dT%02d:%02d",
      day,
      8 + minutesAfterEight / 60,
      minutesAfterEight % 60
    )
    return try clock.parse(monthName + dayAndTime, field: field + ".months")
  }
}
