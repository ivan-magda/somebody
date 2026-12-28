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
      try addRecords(for: spec, occurrences: occurrences, field: field, to: &collection)
    }

    for (index, series) in (profile.monthly ?? []).enumerated() {
      let field = "monthly[\(index)]"
      try register(series.id, field + ".id")
      try addSeries(series, to: &collection, field: field)
    }
    return collection
  }
}

// MARK: - Occurrences

extension Planner {
  /// A fixed time gives one record. An offset gives one per event occurrence.
  private func addRecords(
    for spec: MediaSpec,
    occurrences: [Appointment],
    field: String,
    to collection: inout MediaCollection
  ) throws {
    switch (spec.capturedAt, spec.offsetMinutes) {
    case (let capturedAt?, nil):
      if let occurrence = occurrences.first, occurrence.id != spec.eventID {
        throw Problem(field + ".eventID", "use offsetMinutes to follow a recurring event")
      }
      let date = try clock.parse(capturedAt, field: field + ".capturedAt")
      try collection.add(spec.record(id: spec.id, at: date), field: field)

    case (nil, let offset?):
      guard !occurrences.isEmpty else {
        throw Problem(field + ".eventID", "required with offsetMinutes")
      }
      try checkRange(offset, -10080...10080, field + ".offsetMinutes")
      for event in occurrences {
        let date = event.start.addingTimeInterval(TimeInterval(offset * 60))
        try checkRange(
          clock.calendar.component(.year, from: date),
          ProfileClock.supportedYears,
          field + ".offsetMinutes (year)"
        )
        let id = spec.id + event.occurrenceSuffix
        try collection.add(spec.record(id: id, at: date, during: event), field: field)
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
