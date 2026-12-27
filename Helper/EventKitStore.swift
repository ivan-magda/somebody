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
                let event = EKEvent(eventStore: database)
                event.calendar = container
                event.title = spec.title
                event.notes = spec.notes
                event.timeZone = clock.timeZone
                event.startDate = spec.start
                event.endDate = spec.end
                if let place = spec.place {
                    let location = EKStructuredLocation(title: place.name)
                    if let latitude = place.latitude, let longitude = place.longitude {
                        location.geoLocation = CLLocation(latitude: latitude, longitude: longitude)
                    }
                    event.structuredLocation = location
                }
                try database.save(event, span: .thisEvent, commit: false)
                items[spec.id] = event
            }
        } else {
            for spec in plan.reminders {
                let task = EKReminder(eventStore: database)
                task.calendar = container
                task.title = spec.title
                task.notes = spec.notes
                if let due = dueComponents(for: spec, in: clock) {
                    // On iOS a due date requires a start date as well.
                    task.startDateComponents = due
                    task.dueDateComponents = due
                }
                // Assigning isCompleted would set the completion date to now.
                task.completionDate = spec.completedAt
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
                if event.isAllDay { changed(id, "all-day status") }
                if event.startDate != spec.start { changed(id, "start") }
                if event.endDate != spec.end { changed(id, "end") }
                if event.timeZone != clock.timeZone { changed(id, "timeZone") }
                if event.location != spec.place?.name { changed(id, "place") }
                let coordinate = event.structuredLocation?.geoLocation?.coordinate
                if coordinate?.latitude != spec.place?.latitude || coordinate?.longitude != spec.place?.longitude {
                    changed(id, "coordinates")
                }
            }
        case .reminders:
            let fields: [Calendar.Component] = [.year, .month, .day, .hour, .minute, .second]
            for spec in plan.reminders {
                let id = spec.id
                guard let task: EKReminder = read(id, title: spec.title, notes: spec.notes) else { continue }
                let expected = dueComponents(for: spec, in: clock)
                let actual = task.dueDateComponents
                if fields.contains(where: { actual?.value(for: $0) != expected?.value(for: $0) }) {
                    changed(id, "due")
                }
                if actual?.timeZone != expected?.timeZone { changed(id, "timeZone") }
                if task.isCompleted != (spec.completedAt != nil) { changed(id, "completion") }
                if task.completionDate != spec.completedAt { changed(id, "completedAt") }
            }
        default: throw Problem("Expected calendar or reminders")
        }
        return differences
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
