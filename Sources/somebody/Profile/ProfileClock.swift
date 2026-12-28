import Foundation

/// Local wall times in the document, UTC instants in the handoff to the phone.
struct ProfileClock {
  static let supportedYears = 1900...2099

  let calendar: Calendar

  init(_ timeZone: String) throws {
    guard Self.isSupported(timeZone), let zone = TimeZone(identifier: timeZone) else {
      throw Problem("timeZone", "expected a supported IANA region such as Asia/Tokyo, UTC or GMT")
    }

    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = Locale(identifier: "en_US_POSIX")
    calendar.timeZone = zone
    self.calendar = calendar
  }

  func day(_ date: Date) -> String {
    let year = calendar.component(.year, from: date)
    let month = calendar.component(.month, from: date)
    let day = calendar.component(.day, from: date)
    return String(format: "%04d-%02d-%02d", year, month, day)
  }

  func local(_ date: Date) -> String {
    let hour = calendar.component(.hour, from: date)
    let minute = calendar.component(.minute, from: date)
    let second = calendar.component(.second, from: date)
    return day(date) + String(format: "T%02d:%02d:%02d", hour, minute, second)
  }

  func adding(_ unit: Calendar.Component, _ count: Int, to date: Date) throws -> Date {
    guard let result = calendar.date(byAdding: unit, value: count, to: date) else {
      throw Problem("date", "cannot advance \(count) \(unit)")
    }
    return result
  }

  /// Read "YYYY-MM-DD", or a local time "YYYY-MM-DDTHH:mm" with optional seconds.
  func parse(_ text: String, field: String, dateOnly: Bool = false) throws -> Date {
    let pattern = /([0-9]{4})-([0-9]{2})-([0-9]{2})(?:T([0-9]{2}):([0-9]{2})(?::([0-9]{2}))?)?/
    guard let match = text.wholeMatch(of: pattern), dateOnly == (match.4 == nil) else {
      throw Problem(
        field,
        dateOnly ? "expected YYYY-MM-DD" : "expected local YYYY-MM-DDTHH:mm or YYYY-MM-DDTHH:mm:ss"
      )
    }

    let components = DateComponents(
      year: Int(match.1),
      month: Int(match.2),
      day: Int(match.3),
      hour: Int(match.4 ?? "00"),
      minute: Int(match.5 ?? "00"),
      second: Int(match.6 ?? "00")
    )
    guard let year = components.year, Self.supportedYears.contains(year),
      let date = calendar.date(from: components),
      dateOnly || components.isValidDate(in: calendar),
      day(date) == text.prefix("YYYY-MM-DD".count)
    else {
      throw Problem(field, "invalid date or local time '\(text)' (years 1900–2099)")
    }

    if dateOnly { return calendar.startOfDay(for: date) }

    let hasSeconds = match.6 != nil
    guard local(date) == (hasSeconds ? text : text + ":00"), isUnambiguous(date) else {
      throw Problem(
        field,
        "ambiguous or nonexistent local time '\(text)' in \(calendar.timeZone.identifier)"
      )
    }
    return date
  }

  /// Foundation resolves names such as Asia/Kolkata that its suggested
  /// identifiers omit. Its initializer alone also accepts PST and GMT+5.
  private static func isSupported(_ timeZone: String) -> Bool {
    if timeZone == "UTC" || timeZone == "GMT" { return true }

    let region = /[A-Za-z][A-Za-z0-9_+-]*(?:\/[A-Za-z0-9_+-]+)+/
    return timeZone.wholeMatch(of: region) != nil && !timeZone.hasPrefix("SystemV/")
  }

  /// Foundation otherwise silently moves times across a DST gap or selects
  /// one of two instants during a fall-back transition.
  private func isUnambiguous(_ date: Date) -> Bool {
    let lastMatch = calendar.date(
      bySettingHour: calendar.component(.hour, from: date),
      minute: calendar.component(.minute, from: date),
      second: calendar.component(.second, from: date),
      of: date,
      matchingPolicy: .strict,
      repeatedTimePolicy: .last
    )
    return lastMatch == date
  }
}
