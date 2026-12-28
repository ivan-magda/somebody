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
    guard let components = Self.components(in: text, dateOnly: dateOnly) else {
      throw Problem(
        field,
        dateOnly ? "expected YYYY-MM-DD" : "expected local YYYY-MM-DDTHH:mm or YYYY-MM-DDTHH:mm:ss"
      )
    }

    guard let date = validDate(from: components, dateOnly: dateOnly) else {
      throw Problem(field, "invalid date or local time '\(text)' (years 1900–2099)")
    }

    if dateOnly { return calendar.startOfDay(for: date) }

    guard isUniqueTime(components, on: date) else {
      throw Problem(
        field,
        "ambiguous or nonexistent local time '\(text)' in \(calendar.timeZone.identifier)"
      )
    }
    return date
  }
}

// MARK: - Validation

extension ProfileClock {
  /// The profile grammar uses fixed-width ASCII numbers, independent of locale.
  private static func components(in text: String, dateOnly: Bool) -> DateComponents? {
    var bytes = text.utf8.makeIterator()
    let digits = UInt8(ascii: "0")...UInt8(ascii: "9")

    func number(_ width: Int = 2, after separator: Unicode.Scalar? = nil) -> Int? {
      if let separator, bytes.next() != UInt8(ascii: separator) {
        return nil
      }

      var value = 0
      for _ in 0..<width {
        guard let byte = bytes.next(), digits.contains(byte) else { return nil }
        value = value * 10 + Int(byte - digits.lowerBound)
      }
      return value
    }

    guard let year = number(4), let month = number(after: "-"), let day = number(after: "-") else {
      return nil
    }
    var parts = DateComponents(year: year, month: month, day: day, hour: 0, minute: 0, second: 0)
    if dateOnly {
      return bytes.next() == nil ? parts : nil
    }

    guard let hour = number(after: "T"), let minute = number(after: ":") else {
      return nil
    }
    parts.hour = hour
    parts.minute = minute

    if let separator = bytes.next() {
      guard separator == UInt8(ascii: ":"), let second = number(), bytes.next() == nil else {
        return nil
      }
      parts.second = second
    }
    return parts
  }

  private func validDate(from components: DateComponents, dateOnly: Bool) -> Date? {
    guard let year = components.year, Self.supportedYears.contains(year),
      let date = calendar.date(from: components),
      dateOnly || components.isValidDate(in: calendar)
    else {
      return nil
    }

    // A civil day can start after midnight. It must still be the requested day.
    let day = calendar.dateComponents([.year, .month, .day], from: date)
    guard day.year == year, day.month == components.month, day.day == components.day else {
      return nil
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
  private func isUniqueTime(_ requested: DateComponents, on date: Date) -> Bool {
    let time = calendar.dateComponents([.hour, .minute, .second], from: date)
    guard let hour = time.hour, let minute = time.minute, let second = time.second,
      hour == requested.hour, minute == requested.minute, second == requested.second
    else {
      return false
    }

    let lastMatch = calendar.date(
      bySettingHour: hour,
      minute: minute,
      second: second,
      of: date,
      matchingPolicy: .strict,
      repeatedTimePolicy: .last
    )
    return lastMatch == date
  }
}
