import Foundation

extension Planner {
    mutating func appointments(_ people: Set<String>) throws -> [Appointment] {
        var events: [Appointment] = []
        for (index, spec) in (profile.events ?? []).enumerated() {
            let field = "events[\(index)]"
            try register(spec.id, field + ".id")
            try text(spec.title, field + ".title")
            try text(spec.notes, field + ".notes", limit: 1000)
            try checkPlace(spec.place, field + ".place")
            try within(spec.minutes, 1...10080, field + ".minutes")
            let contacts = spec.contactIDs ?? []
            try within(contacts.count, 0...500, field + ".contactIDs")
            guard Set(contacts).count == contacts.count else {
                throw Problem(field + ".contactIDs", "a contact can be linked only once per event")
            }
            for (contactIndex, contact) in contacts.enumerated() {
                try reference(contact, in: people, field + ".contactIDs[\(contactIndex)]")
            }
            let start = try clock.parse(spec.start, field: field + ".start")
            let dates = try spec.recurrence.map {
                try occurrences(start, $0, field: field + ".recurrence")
            } ?? [start]
            try within(events.count + dates.count, 1...1500, field + " (total calendar events)")
            for date in dates {
                let id = spec.recurrence == nil ? spec.id : spec.id + "." + clock.day(date)
                let end = date.addingTimeInterval(TimeInterval(spec.minutes * 60))
                try within(clock.calendar.component(.year, from: end), 1900...2099, field + ".minutes (end year)")
                events.append(Appointment(
                    id: id, title: spec.title, start: date, end: end, place: spec.place,
                    notes: spec.notes, contactIDs: spec.contactIDs
                ))
            }
        }
        return events
    }

    /// Weekdays use ISO numbering (Monday = 1). Expand in calendar days,
    /// preserving wall time across offset changes. End dates are inclusive.
    private func occurrences(_ start: Date, _ rule: Recurrence, field: String) throws -> [Date] {
        let first = clock.calendar.startOfDay(for: start)
        let last = try clock.parse(rule.through, field: field + ".through", dateOnly: true)
        guard last >= first, last <= (try clock.adding(.month, 36, to: first)) else {
            throw Problem(field + ".through", "must be within 36 months of the start date")
        }
        let weekdays = Set(rule.weekdays)
        guard !weekdays.isEmpty, weekdays.count == rule.weekdays.count,
              weekdays.isSubset(of: Set(1...7)) else {
            throw Problem(field + ".weekdays", "expected distinct ISO weekdays (1 Monday … 7 Sunday)")
        }
        if let ordinal = rule.ordinal { try within(ordinal, 1...5, field + ".ordinal") }
        var dates = Set<String>()
        var day = first
        while day <= last {
            let weekday = (clock.calendar.component(.weekday, from: day) + 5) % 7 + 1
            let ordinal = (clock.calendar.component(.day, from: day) - 1) / 7 + 1
            if weekdays.contains(weekday), rule.ordinal == nil || rule.ordinal == ordinal {
                dates.insert(clock.day(day))
            }
            day = clock.calendar.startOfDay(for: try clock.adding(.day, 1, to: day))
        }
        for (index, exception) in (rule.except ?? []).enumerated() {
            guard dates.remove(exception) != nil else {
                throw Problem(field + ".except[\(index)]", "expected a matching occurrence date")
            }
        }
        let exclusions = Set(rule.except ?? [])
        for (index, addition) in (rule.include ?? []).enumerated() {
            let path = field + ".include[\(index)]"
            let date = try clock.parse(addition, field: path, dateOnly: true)
            guard first...last ~= date, !exclusions.contains(addition), dates.insert(addition).inserted else {
                throw Problem(path, "expected a new date in the recurrence range")
            }
        }
        guard !dates.isEmpty else { throw Problem(field, "rule yields no dates") }
        let time = String(clock.local(start).dropFirst(10))
        return try dates.sorted().map { try clock.parse($0 + time, field: field) }
    }
}
