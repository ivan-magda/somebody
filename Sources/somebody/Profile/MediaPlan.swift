import Foundation

extension Planner {
    mutating func pictures(_ people: Set<String>, _ events: [Appointment]) throws -> (records: [Media], estimate: Int) {
        let byID = Dictionary(grouping: events) { event in
            String(event.id.prefix { $0 != "." })
        }
        var collection = MediaCollection()
        for (index, spec) in (profile.media ?? []).enumerated() {
            let field = "media[\(index)]"
            try register(spec.id, field + ".id")
            try reference(spec.contactID, in: people, field + ".contactID")
            try checkPlace(spec.place, field + ".place")
            try checkArtwork(spec, field: field)
            let links = spec.eventID.flatMap { byID[$0] } ?? []
            if let id = spec.eventID, links.isEmpty { throw Problem(field + ".eventID", "unknown ID '\(id)'") }

            func item(_ id: String, at date: Date, event: Appointment?) -> Media {
                Media(
                    id: id, template: spec.template, capturedAt: date, favorite: spec.favorite ?? false,
                    place: spec.place ?? event?.place, title: spec.title, detail: spec.detail,
                    value: spec.value, displayDate: spec.displayDate, asset: spec.asset,
                    eventID: event?.id ?? spec.eventID, contactID: spec.contactID
                )
            }

            switch (spec.capturedAt, spec.offsetMinutes) {
            case (let stamp?, nil):
                if let linked = links.first, linked.id != spec.eventID {
                    throw Problem(field + ".eventID", "use offsetMinutes to follow a recurring event")
                }
                let date = try clock.parse(stamp, field: field + ".capturedAt")
                try collection.add(item(spec.id, at: date, event: nil), field: field)
            case (nil, let offset?):
                guard !links.isEmpty else { throw Problem(field + ".eventID", "required with offsetMinutes") }
                try within(offset, -10080...10080, field + ".offsetMinutes")
                for event in links {
                    let date = event.start.addingTimeInterval(Double(offset * 60))
                    try within(clock.calendar.component(.year, from: date), 1900...2099, field + ".offsetMinutes (year)")
                    let id = spec.id + String(event.id.drop { $0 != "." })
                    try collection.add(item(id, at: date, event: event), field: field)
                }
            default:
                throw Problem(field + ".capturedAt", "specify either capturedAt or offsetMinutes with eventID")
            }
        }
        for (index, series) in (profile.monthly ?? []).enumerated() {
            let field = "monthly[\(index)]"
            try register(series.id, field + ".id")
            try addSeries(series, to: &collection, field: field)
        }
        return (collection.records, collection.estimate)
    }

    private func checkArtwork(_ spec: MediaSpec, field: String) throws {
        try text(spec.title, field + ".title", limit: 48)
        try text(spec.detail, field + ".detail", limit: 72)
        try text(spec.value, field + ".value", limit: 32)
        if [.timetable, .poster, .receipt].contains(spec.template), spec.title == nil {
            throw Problem(field + ".title", "required for \(spec.template.rawValue)")
        }
        if spec.template == .bundled {
            guard spec.asset != nil else { throw Problem(field + ".asset", "required for bundled media") }
        } else if spec.asset != nil {
            throw Problem(field + ".asset", "only valid with template bundled")
        }
        if spec.template == .timetable {
            guard let value = spec.value, value.wholeMatch(of: /(?:[01][0-9]|2[0-3]):[0-5][0-9]/) != nil else {
                throw Problem(field + ".value", "a timetable needs a departure time HH:mm")
            }
        }
        if let day = spec.displayDate {
            guard spec.template == .timetable || spec.template == .poster else {
                throw Problem(field + ".displayDate", "only valid with timetable or poster")
            }
            _ = try clock.parse(day, field: field + ".displayDate", dateOnly: true)
        }
        if [.bundled, .clip, .date].contains(spec.template) {
            if spec.detail != nil { throw Problem(field + ".detail", "only for posters, timetables and receipts") }
            if spec.value != nil { throw Problem(field + ".value", "only for posters, timetables and receipts") }
            if spec.template == .bundled, spec.title != nil {
                throw Problem(field + ".title", "bundled media has no overlays")
            }
        }
        if spec.template == .receipt, spec.value == nil {
            throw Problem(field + ".value", "a receipt needs a total including the currency")
        }
    }

    private func addSeries(_ series: MonthlySeries, to collection: inout MediaCollection, field: String) throws {
        try within(series.months, 1...36, field + ".months")
        try within(series.perMonth, 1...100, field + ".perMonth")
        try text(series.title, field + ".title", limit: 48)
        try checkPlace(series.place, field + ".place")
        let template = series.template ?? .date
        guard template == .date || template == .clip else {
            throw Problem(field + ".template", "expected date or clip")
        }
        let start = try clock.parse(series.from + "-01", field: field + ".from (YYYY-MM)", dateOnly: true)
        var skips = Set(series.skipMonths ?? [])
        guard skips.count == (series.skipMonths ?? []).count, skips.count < series.months else {
            throw Problem(field + ".skipMonths", "use distinct months and leave at least one active month")
        }
        for month in 0..<series.months {
            let first = try clock.adding(.month, month, to: start)
            let key = String(clock.day(first).prefix(7))
            if skips.remove(key) != nil { continue }
            guard let days = clock.calendar.range(of: .day, in: .month, for: first) else {
                throw Problem(field + ".from", "invalid month")
            }
            // Midpoints of equal bins give exact counts even in short Februarys.
            // Hours and minutes vary, but each result stays inside its own day.
            for position in 0..<series.perMonth {
                let day = (2 * position + 1) * days.count / (2 * series.perMonth) + 1
                let minute = (profile.seed + month * 59 + position * 137) % 720
                let stamp = key + String(format: "-%02dT%02d:%02d", day, 8 + minute / 60, minute % 60)
                let date = try clock.parse(stamp, field: field + ".months")
                try collection.add(Media(
                    id: "\(series.id).\(key).\(position + 1)", template: template, capturedAt: date,
                    favorite: series.favorite ?? false, place: series.place, title: series.title
                ), field: field)
            }
        }
        if let unknown = skips.sorted().first {
            throw Problem(field + ".skipMonths", "'\(unknown)' is outside the series")
        }
    }
}

private struct MediaCollection {
    var records: [Media] = []
    var videos = 0
    var estimate = 0
    var sizes: [String: Int] = [:]

    mutating func add(_ item: Media, field: String) throws {
        if item.isVideo { videos += 1 }
        guard videos <= 48 else { throw Problem(field, "limit is 48 videos") }
        guard records.count + 1 - videos <= 600 else { throw Problem(field, "limit is 600 images") }
        if let asset = item.asset {
            if sizes[asset] == nil {
                let url = try Resources.asset(named: asset, field: field + ".asset")
                sizes[asset] = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize
            }
            estimate += sizes[asset] ?? 0
        } else {
            estimate += item.isVideo ? 3_500_000 : 350_000
        }
        guard estimate <= Planner.maxBytes else { throw Problem(field, "estimated media exceeds 512 MiB") }
        records.append(item)
    }
}
