import CoreLocation
import EventKit
import Foundation

enum EventKitStore {
    private static let containerTitle = "Somebody"

    static func write(_ store: Store, plan: Plan, beforeCommit: (Saved) throws -> Void) throws -> Saved {
        let type: EKEntityType
        switch store {
        case .calendar: type = .event
        case .reminders: type = .reminder
        default: throw Problem("Expected calendar or reminders")
        }
        let clock = try calendar(for: plan)
        let database = EKEventStore()
        guard let source = database.calendars(for: type).first(where: {
            $0.source?.sourceType == .local && $0.allowsContentModifications
        })?.source else {
            throw Problem(store.rawValue, "No writable local source available")
        }

        let container = EKCalendar(for: type, eventStore: database)
        container.title = containerTitle
        container.source = source
        try database.saveCalendar(container, commit: false)

        var items: [String: EKCalendarItem] = [:]
        if type == .event {
            for spec in plan.events {
                let event = makeEvent(for: spec, in: database, calendar: container, zone: clock.timeZone)
                try database.save(event, span: .thisEvent, commit: false)
                items[spec.id] = event
            }
        } else {
            for spec in plan.reminders {
                let task = makeReminder(for: spec, in: database, calendar: container, clock: clock)
                try database.save(task, commit: false)
                items[spec.id] = task
            }
        }

        func receipt() -> Saved {
            Saved(containerID: container.calendarIdentifier, ids: items.mapValues(\.calendarItemIdentifier))
        }
        try beforeCommit(receipt())
        try database.commit()
        return receipt()
    }

    private static func makeEvent(
        for spec: Appointment, in database: EKEventStore, calendar: EKCalendar, zone: TimeZone
    ) -> EKEvent {
        let event = EKEvent(eventStore: database)
        event.calendar = calendar
        event.title = spec.title
        event.notes = spec.notes
        event.timeZone = zone
        event.startDate = spec.start
        event.endDate = spec.end
        if let place = spec.place {
            let location = EKStructuredLocation(title: place.name)
            if let latitude = place.latitude, let longitude = place.longitude {
                location.geoLocation = CLLocation(latitude: latitude, longitude: longitude)
            }
            event.structuredLocation = location
        }
        return event
    }

    private static func makeReminder(
        for spec: Reminder, in database: EKEventStore, calendar: EKCalendar, clock: Calendar
    ) -> EKReminder {
        let task = EKReminder(eventStore: database)
        task.calendar = calendar
        task.title = spec.title
        task.notes = spec.notes
        if let due = dueComponents(for: spec, in: clock) {
            // On iOS a due date requires a start date as well.
            task.startDateComponents = due
            task.dueDateComponents = due
        }
        // Assigning isCompleted would set the completion date to now.
        task.completionDate = spec.completedAt
        return task
    }

    static func verify(_ store: Store, plan: Plan, saved: Saved) throws -> [String: [String]] {
        let clock = try calendar(for: plan)
        let database = EKEventStore()
        var differences: [String: [String]] = [:]

        func changed(_ id: String, _ field: String) {
            differences[id, default: []].append("\(field) changed")
        }

        func read<Item: EKCalendarItem>(_ id: String, title: String, notes: String?) -> Item? {
            guard let identifier = saved.ids[id] else {
                differences[id] = ["missing saved identifier"]
                return nil
            }
            guard let item = database.calendarItem(withIdentifier: identifier) as? Item else {
                differences[id] = ["missing or unavailable"]
                return nil
            }
            if item.calendar?.calendarIdentifier != saved.containerID || item.calendar?.title != containerTitle {
                changed(id, "calendar")
            }
            if item.title != title { changed(id, "title") }
            if item.notes != notes { changed(id, "notes") }
            if item.hasRecurrenceRules { changed(id, "recurrence") }
            return item
        }

        switch store {
        case .calendar:
            for spec in plan.events {
                let id = spec.id
                guard let event: EKEvent = read(id, title: spec.title, notes: spec.notes) else { continue }
                for field in changes(to: event, from: spec, zone: clock.timeZone) { changed(id, field) }
            }
        case .reminders:
            for spec in plan.reminders {
                let id = spec.id
                guard let task: EKReminder = read(id, title: spec.title, notes: spec.notes) else { continue }
                for field in changes(to: task, from: spec, clock: clock) { changed(id, field) }
            }
        default: throw Problem("Expected calendar or reminders")
        }
        return differences
    }

    private static func changes(to event: EKEvent, from spec: Appointment, zone: TimeZone) -> [String] {
        var fields: [String] = []
        if event.isAllDay { fields.append("all-day status") }
        if event.startDate != spec.start { fields.append("start") }
        if event.endDate != spec.end { fields.append("end") }
        if event.timeZone != zone { fields.append("timeZone") }
        if event.location != spec.place?.name { fields.append("place") }
        let coordinate = event.structuredLocation?.geoLocation?.coordinate
        if coordinate?.latitude != spec.place?.latitude || coordinate?.longitude != spec.place?.longitude {
            fields.append("coordinates")
        }
        return fields
    }

    private static func changes(to task: EKReminder, from spec: Reminder, clock: Calendar) -> [String] {
        var fields: [String] = []
        let components: [Calendar.Component] = [.year, .month, .day, .hour, .minute, .second]
        let expected = dueComponents(for: spec, in: clock)
        let actual = task.dueDateComponents
        if components.contains(where: { actual?.value(for: $0) != expected?.value(for: $0) }) {
            fields.append("due")
        }
        if actual?.timeZone != expected?.timeZone { fields.append("timeZone") }
        if task.isCompleted != (spec.completedAt != nil) { fields.append("completion") }
        if task.completionDate != spec.completedAt { fields.append("completedAt") }
        return fields
    }

    private static func calendar(for plan: Plan) throws -> Calendar {
        guard let zone = TimeZone(identifier: plan.timeZone) else {
            throw Problem("timeZone", "Unknown on this device: \(plan.timeZone)")
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar
    }

    private static func dueComponents(for spec: Reminder, in calendar: Calendar) -> DateComponents? {
        guard let due = spec.due else { return nil }
        if spec.dateOnly {
            // Extract the profile's civil day, then leave it floating in Reminders.
            var day = calendar.dateComponents([.year, .month, .day], from: due)
            day.calendar = Calendar(identifier: .gregorian)
            return day
        }
        return calendar.dateComponents([.calendar, .timeZone, .year, .month, .day, .hour, .minute, .second], from: due)
    }
}
