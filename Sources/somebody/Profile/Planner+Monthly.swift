import Foundation

/// One month of a monthly series.
private struct SeriesMonth {
  let index: Int
  let start: Date

  /// The month as YYYY-MM.
  let name: String
}

extension Planner {
  func addSeries(
    _ series: MonthlySeries,
    to collection: inout MediaCollection,
    field: String
  ) throws {
    try checkSeries(series, field: field)
    let months = try months(of: series, field: field)
    let skippedNames = Set(series.skipMonths ?? [])

    for month in months where !skippedNames.contains(month.name) {
      for position in 0..<series.perMonth {
        let media = Media(
          id: "\(series.id).\(month.name).\(position + 1)",
          template: series.template ?? .date,
          capturedAt: try captureDate(
            at: position,
            of: series.perMonth,
            in: month,
            field: field
          ),
          favorite: series.favorite ?? false,
          place: series.place,
          title: series.title
        )
        try collection.add(media, field: field)
      }
    }

    if let unknownName = skippedNames.subtracting(months.map(\.name)).min() {
      throw Problem(field + ".skipMonths", "'\(unknownName)' is outside the series")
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

  private func months(of series: MonthlySeries, field: String) throws -> [SeriesMonth] {
    let firstMonth = try clock.parse(
      series.from + "-01",
      field: field + ".from (YYYY-MM)",
      dateOnly: true
    )
    let skippedNames = series.skipMonths ?? []
    let areDistinct = Set(skippedNames).count == skippedNames.count
    guard areDistinct, skippedNames.count < series.months else {
      throw Problem(
        field + ".skipMonths",
        "use distinct months and leave at least one active month"
      )
    }

    return try (0..<series.months).map { index in
      let start = try clock.adding(.month, index, to: firstMonth)
      let name = String(clock.day(start).prefix("YYYY-MM".count))
      return SeriesMonth(index: index, start: start, name: name)
    }
  }

  /// Midpoints of equal bins give exact counts even in short Februarys.
  /// Hours and minutes vary, but each result stays inside its own day.
  private func captureDate(
    at position: Int,
    of count: Int,
    in month: SeriesMonth,
    field: String
  ) throws -> Date {
    guard let days = clock.calendar.range(of: .day, in: .month, for: month.start) else {
      throw Problem(field + ".from", "invalid month")
    }

    let day = (2 * position + 1) * days.count / (2 * count) + 1
    let minutesAfterEight = (profile.seed + month.index * 59 + position * 137) % 720
    let dayAndTime = String(
      format: "-%02dT%02d:%02d",
      day,
      8 + minutesAfterEight / 60,
      minutesAfterEight % 60
    )
    return try clock.parse(month.name + dayAndTime, field: field + ".months")
  }
}
