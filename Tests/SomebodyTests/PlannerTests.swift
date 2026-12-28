import Foundation
import Testing
@testable import somebody

struct PlannerTests {
    private let profile = Profile(
        kind: .dataset, id: "sample", locale: "ru_RU", timeZone: "Europe/Moscow",
        anchor: "2026-09-20", seed: 428
    )

    @Test(arguments: ["dataset", "persona"])
    func portableExamples(name: String) throws {
        let url = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "skills/somebody/references/\(name).json")
        let (input, _) = try Profile.read(from: url)
        let plan = try Planner.expand(input)
        let copy = try JSON.decode(Plan.self, from: JSON.encode(plan))
        #expect(plan == copy)
        if name == "dataset" {
            #expect(plan.stores == [.photos])
            #expect(plan.media.count == 2)
            #expect(try Summary(plan, profile: input).mediaByMonth == ["2026-05": 1, "2026-06": 1])
        } else {
            #expect(plan.stores == Store.allCases)
            #expect(plan.events.count == 14)
            #expect(plan.media.count == 14)
            #expect(plan.events.contains { $0.id == "tech.2026-03-31" })
            #expect(!plan.events.contains { $0.id == "tech.2026-04-01" })
        }
    }

    @Test(arguments: ["2025-02-29T12:34", "2024-01-32T12:00", "2024-01-01T24:00", "2026-03-08T02:12",
                      "2026-11-01T01:34", "00:00", "2026-01-01T00:00Z", "2026-01-01T14:88"])
    func rejectInvalidOrAmbiguousDates(stamp: String) throws {
        let clock = try ProfileClock("America/New_York")
        #expect(throws: Problem.self) { try clock.parse(stamp, field: "start") }
    }

    @Test func distinctContacts() throws {
        var input = profile
        input.contacts = ["first", "second"].enumerated().map {
            Person(id: $0.element, givenName: "Иван", familyName: "Петров", phones: ["+7000100000\($0.offset)"])
        }
        input.contactGroups = [ContactGroup(id: "two", count: 5, phonesPerContact: 2), ContactGroup(id: "one", count: 93)]
        let plan = try Planner.expand(input)
        let summary = try Summary(plan, profile: input)
        #expect(summary.phoneNumbers == 105)
        #expect(plan.contacts.count == 100)
        #expect(Set(plan.contacts.flatMap { $0.phones ?? [] }).count == 105)
        #expect(plan.contacts.filter { $0.givenName == "Иван" && $0.familyName == "Петров" }.count == 2)
        #expect(plan.contacts.allSatisfy { $0.emails == nil })
        #expect(plan.stores == [.contacts])
    }

    @Test(arguments: ["ru_RU", "ja_JP", "en"])
    func largestNameSeries(locale: String) throws {
        let input = Profile(
            kind: .dataset, id: "names", locale: locale, timeZone: "UTC", anchor: "2026-01-01",
            seed: 2_147_483_647, contactGroups: [ContactGroup(id: "people", count: 500)]
        )
        let plan = try Planner.expand(input)
        #expect(Set(plan.contacts.map { ($0.givenName ?? "") + " " + ($0.familyName ?? "") }).count == 500)
        #expect(try Planner.expand(input) == plan)
    }

    @Test func movesEntireEpisodeAndSkipsSundays() throws {
        let park = Place(name: "上野公園", latitude: 35.714, longitude: 139.774)
        let input = Profile(
            kind: .persona, id: "aki", locale: "ja", timeZone: "Asia/Tokyo", anchor: "2026-09-20",
            seed: 2, owner: "アキ", historyMonths: 36,
            contacts: [Person(id: "rin", givenName: "凛")],
            events: [EventSpec(
                id: "shoot", title: "公園", start: "2023-10-01T08:00", minutes: 60, place: park, contactIDs: ["rin"],
                recurrence: Recurrence(through: "2026-09-20", weekdays: [7], ordinal: 1,
                                       except: ["2026-09-06"], include: ["2026-09-07"])
            )],
            reminders: [ReminderSpec(
                id: "send", title: "Send photo", eventID: "shoot.2026-09-07", mediaID: "shot.2026-09-07"
            )],
            media: [MediaSpec(id: "shot", template: .date, offsetMinutes: 12, eventID: "shoot")]
        )
        let plan = try Planner.expand(input)
        let clock = try ProfileClock(input.timeZone)
        #expect(plan.events.count == 36)
        #expect(plan.media.count == 36)
        #expect(plan.reminders.first?.eventID == plan.events.last?.id)
        #expect(plan.reminders.first?.mediaID == plan.media.last?.id)
        #expect(plan.media.suffix(2).map { clock.day($0.capturedAt) } == ["2026-08-02", "2026-09-07"])
        #expect(zip(plan.media, plan.events).allSatisfy { image, event in
            image.place == park && image.eventID == event.id && image.capturedAt == event.start.addingTimeInterval(720)
        })
    }

    @Test func exactMonthlyCounts() throws {
        var input = profile
        input.monthly = [MonthlySeries(id: "scroll", from: "2025-01", months: 24, perMonth: 10)]
        let plan = try Planner.expand(input)
        let summary = try Summary(plan, profile: input)
        #expect(summary.mediaByMonth.count == 24)
        #expect(summary.mediaByMonth.values.allSatisfy { $0 == 10 })
        #expect(summary.images == 240)
        #expect(summary.stores == [.photos])
        #expect(summary.withoutLocation == 240)
        input.monthly?[0].skipMonths = ["2025-05"]
        let sparse = try Summary(Planner.expand(input), profile: input)
        #expect(sparse.images == 230)
        #expect(sparse.mediaByMonth["2025-05"] == nil)
    }

    @Test(arguments: [
        (#""version":9"#, "version"),
        (#""generator":2"#, "generator"),
        (#""contacts":[{"id":"one","phone":"456"}]"#, "phone"),
        (#""media":[{"template":"clip","id":"film","favourite":true}]"#, "favourite"),
        (#""media":[{"template":"bundled","id":"film","asset":"../film.mov","capturedAt":"2026-01-01T05:00"}]"#, "asset"),
        (#""media":[{"template":"bundled","id":"film","asset":"unknown.mov","capturedAt":"2026-01-01T05:00"}]"#, "asset"),
        (#""reminders":[{"id":"t","title":"Call","contactID":"gone"}]"#, "contactID"),
        (#""events":[{"id":"x","title":"X","start":"2026-03-01T09:00","minutes":60,"recurrence":{"weekdays":[1]}}]"#, "through"),
        (#""monthly":[{"id":"s","from":"2025-01","months":36,"perMonth":99}]"#, "600"),
        (#""contactGroups":[{"id":"a","count":9223372036854775807}]"#, "500"),
    ])
    func rejectsInvalidInput(pair: (String, String)) throws {
        let head = #""kind":"dataset","id":"x","locale":"en","timeZone":"UTC","anchor":"2026-09-20","seed":1"#
        let version = pair.1 == "version" ? "" : #""version":1,"#
        let generator = pair.1 == "generator" ? "" : #""generator":1,"#
        let data = Data("{\(version)\(generator)\(head),\(pair.0)}".utf8)
        let error = try #require(throws: (any Error).self) {
            try Planner.expand(Profile.decode(data))
        }
        #expect(error.localizedDescription.contains(pair.1))
    }
}

extension PlannerTests {
    @Test func indiaZonePreservesHalfHourAndCivilDay() throws {
        let input = Profile(
            kind: .dataset, id: "kolkata", locale: "en_IN", timeZone: "Asia/Kolkata",
            anchor: "2026-09-20", seed: 42,
            events: [EventSpec(id: "train", title: "Train", start: "2026-09-20T00:10", minutes: 30)],
            reminders: [
                ReminderSpec(id: "pack", title: "Pack", due: "2026-09-19T23:05"),
                ReminderSpec(id: "check", title: "Check the date", due: "2026-09-20")
            ]
        )
        let plan = try Planner.expand(input)
        let utc = try ProfileClock("UTC")
        let local = try ProfileClock(plan.timeZone)
        #expect(plan.timeZone == "Asia/Kolkata")
        #expect(utc.local(plan.events[0].start) == "2026-09-19T18:40:00")
        #expect(utc.local(try #require(plan.reminders[0].due)) == "2026-09-19T17:35:00")
        #expect(plan.reminders[1].dateOnly)
        #expect(local.day(try #require(plan.reminders[1].due)) == "2026-09-20")
    }

    @Test(arguments: ["GMT", "UTC", "Asia/Calcutta", "Etc/UTC", "America/Argentina/Buenos_Aires"])
    func namedZonesResolve(_ value: String) throws {
        _ = try ProfileClock(value)
    }

    @Test(arguments: [
        "PST", "GMT+05:30", "UTC-4", "SystemV/PST8PDT", "/etc/localtime", "../Asia/Tokyo", "Asia/Somewhere"
    ])
    func rejectAmbiguousOrUnknownZones(_ value: String) {
        #expect(throws: Problem.self) { try ProfileClock(value) }
    }

    @Test func midnightTransitionPreservesCalendarDays() throws {
        let input = Profile(
            kind: .dataset, id: "santiago", locale: "es", timeZone: "America/Santiago",
            anchor: "2026-09-06", seed: 1,
            events: [EventSpec(
                id: "run", title: "Run", start: "2026-09-01T18:00", minutes: 45,
                recurrence: Recurrence(through: "2026-09-30", weekdays: Array(1...7))
            )],
            reminders: [ReminderSpec(id: "call", title: "Call", due: "2026-09-06")],
            media: [MediaSpec(id: "runner", template: .date, offsetMinutes: 5, eventID: "run")]
        )
        let plan = try Planner.expand(input)
        #expect(plan.events.count == 30)
        #expect(plan.media.last?.id == "runner.2026-09-30")
        let clock = try ProfileClock(plan.timeZone)
        let due = try #require(plan.reminders.first?.due)
        #expect(clock.day(due) == "2026-09-06")
        #expect(throws: Problem.self) { try clock.parse("2026-09-06T00:15", field: "due") }
        #expect(throws: Problem.self) { try clock.parse("2026-02-30", field: "anchor", dateOnly: true) }
    }

    @Test func conflictingExceptions() {
        var input = profile
        input.events = [EventSpec(
            id: "meet", title: "Meet", start: "2026-09-01T18:00", minutes: 60,
            recurrence: Recurrence(through: "2026-09-30", weekdays: [7],
                                   except: ["2026-09-06"], include: ["2026-09-06"])
        )]
        #expect(throws: Problem.self) { try Planner.expand(input) }
    }

    @Test func preservesJoinersAndQuotedColons() throws {
        var input = profile
        input.contacts = [Person(id: "one", givenName: "علی\u{200C}رضا", nickname: #"👨‍👩‍👧 "family": \ "#)]
        let data = try JSON.encode(input)
        let plan = try Planner.expand(Profile.decode(data))
        #expect(plan.contacts == input.contacts)
        let duplicate = Data(#"{"seed":0,"#.utf8) + data.dropFirst()
        #expect(throws: Problem.self) { try Profile.decode(duplicate) }
    }

    @Test func rejectNonportableJSON() throws {
        var input = profile
        input.contacts = [Person(id: "one", givenName: #"A, } \"#, nickname: ",]")]
        let data = try JSON.encode(input)
        let text = try #require(String(data: data, encoding: .utf8))
        _ = try Profile.decode(data)
        for encoding in [String.Encoding.utf16LittleEndian, .utf32BigEndian] {
            let encoded = try #require(text.data(using: encoding))
            #expect(throws: Problem.self) { try Profile.decode(encoded) }
        }
        let objectComma = String(text.dropLast()) + ",\n }"
        let arrayComma = text.replacingOccurrences(of: "}]", with: "},\t]")
        for invalid in [objectComma, arrayComma] {
            #expect(throws: Problem.self) { try Profile.decode(Data(invalid.utf8)) }
        }
    }
}

extension PlannerTests {
    @Test func repeatedReferencesCannotMultiplyWithoutBound() {
        var input = profile
        input.contacts = [Person(id: "a", givenName: "A")]
        input.events = [EventSpec(
            id: "meet", title: "Meet", start: "2026-09-01T10:00", minutes: 10,
            contactIDs: ["a", "a"], recurrence: Recurrence(through: "2026-12-01", weekdays: [1])
        )]
        #expect(throws: Problem.self) { try Planner.expand(input) }
    }

    @Test func sizeLimitsCountUnicodeScalarsAsInTheSchema() {
        var input = profile
        // A single grapheme cluster can contain arbitrarily many combining marks.
        input.contacts = [Person(id: "a", givenName: "e" + String(repeating: "\u{0301}", count: 200))]
        #expect(throws: Problem.self) { try Planner.expand(input) }
    }
}
