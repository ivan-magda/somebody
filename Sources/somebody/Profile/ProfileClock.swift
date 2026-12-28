import Foundation

/// Local wall times in the document, UTC instants in the handoff to the phone.
struct ProfileClock {
    let calendar: Calendar

    init(_ timeZone: String) throws {
        // Foundation resolves names such as Asia/Kolkata that its suggested
        // identifiers omit. The initializer alone also accepts PST and GMT+5.
        let region = timeZone.wholeMatch(of: /[A-Za-z][A-Za-z0-9_+-]*(?:\/[A-Za-z0-9_+-]+)+/) != nil
        guard timeZone == "UTC" || timeZone == "GMT" || (region && !timeZone.hasPrefix("SystemV/")),
              let zone = TimeZone(identifier: timeZone) else {
            throw Problem("timeZone", "expected a supported IANA region such as Asia/Tokyo, UTC or GMT")
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = zone
        self.calendar = calendar
    }

    func day(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }

    func local(_ date: Date) -> String {
        let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
        return day(date) + String(format: "T%02d:%02d:%02d", parts.hour!, parts.minute!, parts.second!)
    }

    func parse(_ text: String, field: String, dateOnly: Bool = false) throws -> Date {
        guard let match = text.wholeMatch(
            of: /([0-9]{4})-([0-9]{2})-([0-9]{2})(?:T([0-9]{2}):([0-9]{2})(?::([0-9]{2}))?)?/
        ), dateOnly == (match.4 == nil) else {
            throw Problem(field, dateOnly ? "expected YYYY-MM-DD" : "expected local YYYY-MM-DDTHH:mm or YYYY-MM-DDTHH:mm:ss")
        }
        let parts = DateComponents(
            year: Int(match.1), month: Int(match.2), day: Int(match.3),
            hour: Int(match.4 ?? "00"), minute: Int(match.5 ?? "00"), second: Int(match.6 ?? "00")
        )
        guard (1900...2099).contains(parts.year!), let date = calendar.date(from: parts),
              (dateOnly || parts.isValidDate(in: calendar)), day(date) == text.prefix(10) else {
            throw Problem(field, "invalid date or local time '\(text)' (years 1900–2099)")
        }
        if dateOnly { return calendar.startOfDay(for: date) }
        // Foundation otherwise silently moves times across a DST gap or selects
        // one of two instants during a fall-back transition.
        guard local(date) == (text.count == 16 ? text + ":00" : text),
              let last = calendar.date(
                bySettingHour: parts.hour!, minute: parts.minute!, second: parts.second!, of: date,
                matchingPolicy: .strict, repeatedTimePolicy: .last
              ), last == date else {
            throw Problem(field, "ambiguous or nonexistent local time '\(text)' in \(calendar.timeZone.identifier)")
        }
        return date
    }

    func adding(_ unit: Calendar.Component, _ count: Int, to date: Date) throws -> Date {
        guard let result = calendar.date(byAdding: unit, value: count, to: date) else {
            throw Problem("date", "cannot advance \(count) \(unit)")
        }
        return result
    }
}
