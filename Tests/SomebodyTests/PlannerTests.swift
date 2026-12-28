import Foundation
import Testing

@testable import somebody

struct PlannerTests {
  private let profile = Profile(
    kind: .dataset,
    id: "sample",
    locale: "ru_RU",
    timeZone: "Europe/Moscow",
    anchor: "2026-09-20",
    seed: 428
  )

  @Test(arguments: ["dataset", "persona"])
  func portableExamples(name: String) throws {
    // given
    let (input, _) = try Profile.read(from: referenceProfile(name))

    // when
    let plan = try Planner.expand(input)
    let copy = try JSON.decode(Plan.self, from: JSON.encode(plan))

    // then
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

  @Test func distinctContacts() throws {
    // given
    var input = profile
    input.contacts = ["first", "second"].enumerated().map {
      Person(
        id: $0.element,
        givenName: "Иван",
        familyName: "Петров",
        phones: ["+7000100000\($0.offset)"]
      )
    }
    input.contactGroups = [
      ContactGroup(id: "two", count: 5, phonesPerContact: 2), ContactGroup(id: "one", count: 93),
    ]

    // when
    let plan = try Planner.expand(input)
    let summary = try Summary(plan, profile: input)

    // then
    #expect(summary.phoneNumbers == 105)
    #expect(plan.contacts.count == 100)
    #expect(Set(plan.contacts.flatMap { $0.phones ?? [] }).count == 105)
    #expect(plan.contacts.filter { $0.givenName == "Иван" && $0.familyName == "Петров" }.count == 2)
    #expect(plan.contacts.allSatisfy { $0.emails == nil })
    #expect(plan.stores == [.contacts])
  }

  @Test(arguments: ["ru_RU", "ja_JP", "en"])
  func largestNameSeries(locale: String) throws {
    // given
    let input = Profile(
      kind: .dataset,
      id: "names",
      locale: locale,
      timeZone: "UTC",
      anchor: "2026-01-01",
      seed: 2_147_483_647,
      contactGroups: [ContactGroup(id: "people", count: 500)]
    )

    // when
    let plan = try Planner.expand(input)
    let repeatedPlan = try Planner.expand(input)

    // then
    let names = Set(plan.contacts.map { ($0.givenName ?? "") + " " + ($0.familyName ?? "") })
    #expect(names.count == 500)
    #expect(repeatedPlan == plan)
  }

  @Test func movesEntireEpisodeAndSkipsSundays() throws {
    // given
    let park = Place(name: "上野公園", latitude: 35.714, longitude: 139.774)
    let input = sundayEpisode(at: park)
    let clock = try ProfileClock(input.timeZone)

    // when
    let plan = try Planner.expand(input)

    // then
    #expect(plan.events.count == 36)
    #expect(plan.media.count == 36)
    #expect(plan.reminders.first?.eventID == plan.events.last?.id)
    #expect(plan.reminders.first?.mediaID == plan.media.last?.id)
    #expect(plan.media.suffix(2).map { clock.day($0.capturedAt) } == ["2026-08-02", "2026-09-07"])
    #expect(
      zip(plan.media, plan.events).allSatisfy { image, event in
        image.place == park
          && image.eventID == event.id
          && image.capturedAt == event.start.addingTimeInterval(12 * 60)
      }
    )
  }

  @Test func exactMonthlyCounts() throws {
    // given
    var input = profile
    input.monthly = [MonthlySeries(id: "scroll", from: "2025-01", months: 24, perMonth: 10)]

    // when
    let plan = try Planner.expand(input)
    let summary = try Summary(plan, profile: input)

    // then
    #expect(summary.mediaByMonth.count == 24)
    #expect(summary.mediaByMonth.values.allSatisfy { $0 == 10 })
    #expect(summary.images == 240)
    #expect(summary.stores == [.photos])
    #expect(summary.withoutLocation == 240)

    // when
    input.monthly?[0].skipMonths = ["2025-05"]
    let sparse = try Summary(Planner.expand(input), profile: input)

    // then
    #expect(sparse.images == 230)
    #expect(sparse.mediaByMonth["2025-05"] == nil)
  }

  @Test(arguments: [
    (#""version":9"#, "version"),
    (#""generator":2"#, "generator"),
    (#""contacts":[{"id":"one","phone":"456"}]"#, "phone"),
    (#""media":[{"template":"clip","id":"film","favourite":true}]"#, "favourite"),
    (
      #""media":[{"template":"bundled","id":"film","asset":"../film.mov","capturedAt":"2026-01-01T05:00"}]"#,
      "asset"
    ),
    (
      #""media":[{"template":"bundled","id":"film","asset":"unknown.mov","capturedAt":"2026-01-01T05:00"}]"#,
      "asset"
    ),
    (#""reminders":[{"id":"t","title":"Call","contactID":"gone"}]"#, "contactID"),
    (
      #""events":[{"id":"x","title":"X","start":"2026-03-01T09:00","minutes":60,"recurrence":{"weekdays":[1]}}]"#,
      "through"
    ),
    (#""monthly":[{"id":"s","from":"2025-01","months":36,"perMonth":99}]"#, "600"),
    (#""contactGroups":[{"id":"a","count":9223372036854775807}]"#, "500"),
  ])
  func rejectsInvalidInput(section: String, expectedMessage: String) throws {
    // given
    let head =
      #""kind":"dataset","id":"x","locale":"en","timeZone":"UTC","anchor":"2026-09-20","seed":1"#
    let version = expectedMessage == "version" ? "" : #""version":1,"#
    let generator = expectedMessage == "generator" ? "" : #""generator":1,"#
    let data = Data("{\(version)\(generator)\(head),\(section)}".utf8)

    // when
    let error = try #require(throws: (any Error).self) {
      try Planner.expand(Profile.decode(data))
    }

    // then
    #expect(error.localizedDescription.contains(expectedMessage))
  }
}

// MARK: - Exceptions and JSON

extension PlannerTests {
  @Test func conflictingExceptions() {
    // given
    var input = profile
    input.events = [
      EventSpec(
        id: "meet",
        title: "Meet",
        start: "2026-09-01T18:00",
        minutes: 60,
        recurrence: Recurrence(
          through: "2026-09-30",
          weekdays: [7],
          except: ["2026-09-06"],
          include: ["2026-09-06"]
        )
      )
    ]

    // then
    #expect(throws: Problem.self) { try Planner.expand(input) }
  }

  @Test func preservesJoinersAndQuotedColons() throws {
    // given
    var input = profile
    input.contacts = [Person(id: "one", givenName: "علی\u{200C}رضا", nickname: #"👨‍👩‍👧 "family": \ "#)]
    let data = try JSON.encode(input)

    // when
    let plan = try Planner.expand(Profile.decode(data))

    // then
    #expect(plan.contacts == input.contacts)

    // given
    let duplicate = Data(#"{"seed":0,"#.utf8) + data.dropFirst()

    // then
    #expect(throws: Problem.self) { try Profile.decode(duplicate) }
  }

  @Test func rejectNonportableJSON() throws {
    // given
    var input = profile
    input.contacts = [Person(id: "one", givenName: #"A, } \"#, nickname: ",]")]
    let data = try JSON.encode(input)
    let text = try #require(String(data: data, encoding: .utf8))

    // then
    #expect(throws: Never.self) { try Profile.decode(data) }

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

// MARK: - Limits

extension PlannerTests {
  @Test func repeatedReferencesCannotMultiplyWithoutBound() {
    // given
    var input = profile
    input.contacts = [Person(id: "a", givenName: "A")]
    input.events = [
      EventSpec(
        id: "meet",
        title: "Meet",
        start: "2026-09-01T10:00",
        minutes: 10,
        contactIDs: ["a", "a"],
        recurrence: Recurrence(through: "2026-12-01", weekdays: [1])
      )
    ]

    // then
    #expect(throws: Problem.self) { try Planner.expand(input) }
  }

  @Test(arguments: [
    ("  ", false),
    (" ~", true),
    ("x\u{7f}", false),
    ("A\tB", false),
    ("\u{a0}", false),
    ("Павел", true),
    (String(repeating: "x", count: 200), true),
    (String(repeating: "x", count: 201), false),
  ])
  func contactTextLimits(name: String, isValid: Bool) {
    // given
    var input = profile
    input.contacts = [Person(id: "a", givenName: name)]

    // when
    let plan = try? Planner.expand(input)

    // then
    #expect((plan != nil) == isValid)
  }

  @Test func sizeLimitsCountUnicodeScalarsAsInTheSchema() {
    // given
    var input = profile
    // A single grapheme cluster can contain arbitrarily many combining marks.
    input.contacts = [Person(id: "a", givenName: "e" + String(repeating: "\u{0301}", count: 200))]

    // then
    #expect(throws: Problem.self) { try Planner.expand(input) }
  }
}

// MARK: - Fixtures

extension PlannerTests {
  private func sundayEpisode(at park: Place) -> Profile {
    Profile(
      kind: .persona,
      id: "aki",
      locale: "ja",
      timeZone: "Asia/Tokyo",
      anchor: "2026-09-20",
      seed: 2,
      owner: "アキ",
      historyMonths: 36,
      contacts: [Person(id: "rin", givenName: "凛")],
      events: [
        EventSpec(
          id: "shoot",
          title: "公園",
          start: "2023-10-01T08:00",
          minutes: 60,
          place: park,
          contactIDs: ["rin"],
          recurrence: Recurrence(
            through: "2026-09-20",
            weekdays: [7],
            ordinal: 1,
            except: ["2026-09-06"],
            include: ["2026-09-07"]
          )
        )
      ],
      reminders: [
        ReminderSpec(
          id: "send",
          title: "Send photo",
          eventID: "shoot.2026-09-07",
          mediaID: "shot.2026-09-07"
        )
      ],
      media: [MediaSpec(id: "shot", template: .date, offsetMinutes: 12, eventID: "shoot")]
    )
  }
}

extension PlannerTests {
  @Test func videoLimitPrecedesLaterDateOverflow() throws {
    // given
    let daily = Recurrence(through: "2099-12-31", weekdays: Array(1...7))
    let walk = EventSpec(
      id: "walk",
      title: "Walk",
      start: "2099-11-01T12:00",
      minutes: 1,
      recurrence: daily
    )
    let clip = MediaSpec(id: "clip", template: .clip, offsetMinutes: 1440, eventID: walk.id)
    let input = Profile(
      kind: .dataset,
      id: "daily",
      locale: "en",
      timeZone: "UTC",
      anchor: "2099-12-31",
      seed: 7,
      events: [walk],
      media: [clip]
    )

    // when
    let error = try #require(throws: Problem.self) { try Planner.expand(input) }

    // then
    #expect(error.message == "media[0]: limit is 48 videos")
  }
}
