import Foundation

struct Planner {
    static let maxBytes = 512 * 1024 * 1024

    let profile: Profile
    let clock: ProfileClock
    private var ids: Set<String> = []

    static func expand(_ profile: Profile) throws -> Plan {
        guard profile.version == 1 else { throw Problem("version", "supported profile version is 1") }
        guard profile.generator == 1 else { throw Problem("generator", "supported generator version is 1") }
        var planner = try Planner(profile: profile, clock: ProfileClock(profile.timeZone))
        return try planner.expand()
    }

    private mutating func expand() throws -> Plan {
        try checkID(profile.id, "id")
        try text(profile.name, "name", limit: 48)
        try text(profile.owner, "owner")
        guard profile.locale.wholeMatch(of: /[a-z]{2}(?:[_-][A-Z]{2})?/) != nil else {
            throw Problem("locale", "expected a language or language and region, e.g. ru_RU")
        }
        try within(profile.seed, 0...2_147_483_647, "seed")
        _ = try clock.parse(profile.anchor, field: "anchor", dateOnly: true)
        switch profile.kind {
        case .dataset:
            guard profile.owner == nil else { throw Problem("owner", "only personas have an owner") }
            guard profile.historyMonths == nil else { throw Problem("historyMonths", "only for personas") }
        case .persona:
            guard profile.owner != nil else { throw Problem("owner", "required for a persona") }
            try within(profile.historyMonths ?? 12, 1...36, "historyMonths")
        }

        let contacts = try people()
        let peopleIDs = Set(contacts.map(\.id))
        let events = try appointments(peopleIDs)
        let media = try pictures(peopleIDs, events)
        let reminders = try tasks(peopleIDs, Set(events.map(\.id)), Set(media.records.map(\.id)))
        let plan = Plan(
            id: profile.id, name: profile.name ?? profile.owner ?? profile.id, kind: profile.kind,
            anchor: profile.anchor, timeZone: profile.timeZone, locale: profile.locale, seed: profile.seed,
            contacts: contacts, events: events, reminders: reminders, media: media.records,
            estimatedMediaBytes: media.estimate
        )
        guard !plan.stores.isEmpty else { throw Problem("profile", "add at least one record or finite rule") }
        return plan
    }

    mutating func register(_ id: String, _ field: String) throws {
        try checkID(id, field)
        guard ids.insert(id).inserted else { throw Problem(field, "duplicate ID '\(id)'") }
    }

    private func checkID(_ id: String, _ field: String) throws {
        guard id.wholeMatch(of: /[a-z][a-z0-9-]{0,47}/) != nil else {
            throw Problem(field, "use 1–48 lowercase letters, digits or hyphens starting with a letter")
        }
    }

    func text(_ value: String?, _ field: String, limit: Int = 200) throws {
        guard let value else { return }
        guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              value.unicodeScalars.count <= limit,
              !value.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }) else {
            throw Problem(field, "expected 1–\(limit) printable characters")
        }
    }

    func within(_ value: Int, _ range: ClosedRange<Int>, _ field: String) throws {
        guard range.contains(value) else {
            throw Problem(field, "expected \(range.lowerBound)…\(range.upperBound), got \(value)")
        }
    }

    func reference(_ id: String?, in known: Set<String>, _ field: String) throws {
        if let id, !known.contains(id) { throw Problem(field, "unknown ID '\(id)'") }
    }

    func checkPlace(_ place: Place?, _ field: String) throws {
        guard let place else { return }
        try text(place.name, field + ".name")
        switch (place.latitude, place.longitude) {
        case (nil, nil): return
        case (let lat?, let lon?) where (-90...90).contains(lat) && (-180...180).contains(lon): return
        default: throw Problem(field, "provide both latitude (−90…90) and longitude (−180…180), or neither")
        }
    }

    private mutating func tasks(
        _ people: Set<String>, _ events: Set<String>, _ media: Set<String>
    ) throws -> [Reminder] {
        let tasks = profile.reminders ?? []
        try within(tasks.count, 0...500, "reminders")
        return try tasks.enumerated().map { index, task in
            let field = "reminders[\(index)]"
            try register(task.id, field + ".id")
            try text(task.title, field + ".title")
            try text(task.notes, field + ".notes", limit: 1000)
            try reference(task.contactID, in: people, field + ".contactID")
            try reference(task.eventID, in: events, field + ".eventID")
            try reference(task.mediaID, in: media, field + ".mediaID")
            let dateOnly = task.due?.count == 10
            let due = try task.due.map { try clock.parse($0, field: field + ".due", dateOnly: dateOnly) }
            let completed = try task.completedAt.map { try clock.parse($0, field: field + ".completedAt") }
            return Reminder(
                id: task.id, title: task.title, due: due, dateOnly: dateOnly, completedAt: completed,
                notes: task.notes, contactID: task.contactID, eventID: task.eventID, mediaID: task.mediaID
            )
        }
    }
}
