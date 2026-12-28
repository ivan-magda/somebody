import Foundation
import Testing

@testable import somebody

struct TimeZoneTests {
  @Test(arguments: [
    "2025-02-29T12:34", "2024-01-32T12:00", "2024-01-01T24:00", "2026-03-08T02:12",
    "2026-11-01T01:34", "00:00", "2026-01-01T00:00Z", "2026-01-01T14:88",
  ])
  func rejectInvalidOrAmbiguousDates(stamp: String) throws {
    // given
    let clock = try ProfileClock("America/New_York")

    // when
    let error = try #require(throws: Problem.self) {
      try clock.parse(stamp, field: "start")
    }

    // then
    #expect(error.message.hasPrefix("start:"))
  }

  // given
  @Test(arguments: ["GMT", "UTC", "Asia/Calcutta", "Etc/UTC", "America/Argentina/Buenos_Aires"])
  func namedZonesResolve(_ value: String) throws {
    // when
    let clock = try ProfileClock(value)

    // then
    #expect(clock.calendar.timeZone == TimeZone(identifier: value))
  }

  // given
  @Test(arguments: [
    "PST", "GMT+05:30", "UTC-4", "SystemV/PST8PDT", "/etc/localtime", "../Asia/Tokyo",
    "Asia/Somewhere",
  ])
  func rejectAmbiguousOrUnknownZones(_ value: String) throws {
    // when
    let error = try #require(throws: Problem.self) { try ProfileClock(value) }

    // then
    #expect(error.message.hasPrefix("timeZone:"))
  }

  @Test(arguments: [
    "2026-01-01", "2026/01/01T10:03", "2026-1-01T10:03", "2026-01-01T0:03",
    "2026-01-01T10:3", "2026-01-01T10:03:", "2026-01-01T10:03:1", "2026-01-01T10:03:04Z",
    "2026-01-01t10:03", "2026-01-01T10:03:04\n", "2026-０1-01T10:03",
  ])
  func malformedTimeReportsTheFormat(_ value: String) throws {
    // given
    let clock = try ProfileClock("UTC")

    // when
    let error = try #require(throws: Problem.self) {
      try clock.parse(value, field: "start")
    }

    // then
    #expect(error.message == "start: expected local YYYY-MM-DDTHH:mm or YYYY-MM-DDTHH:mm:ss")
  }

  @Test func secondsAreOptionalButPreserved() throws {
    // given
    let clock = try ProfileClock("UTC")

    // when
    let minute = try clock.parse("2024-02-29T23:59", field: "start")
    let second = try clock.parse("2024-02-29T23:59:58", field: "start")

    // then
    #expect(clock.local(minute) == "2024-02-29T23:59:00")
    #expect(second.timeIntervalSince(minute) == 58)
  }

  @Test func indiaZonePreservesHalfHourAndCivilDay() throws {
    // given
    let input = Profile(
      kind: .dataset,
      id: "kolkata",
      locale: "en_IN",
      timeZone: "Asia/Kolkata",
      anchor: "2026-09-20",
      seed: 42,
      events: [EventSpec(id: "train", title: "Train", start: "2026-09-20T00:10", minutes: 30)],
      reminders: [
        ReminderSpec(id: "pack", title: "Pack", due: "2026-09-19T23:05"),
        ReminderSpec(id: "check", title: "Check the date", due: "2026-09-20"),
      ]
    )

    // when
    let plan = try Planner.expand(input)

    // then
    let utc = try ProfileClock("UTC")
    let local = try ProfileClock(plan.timeZone)
    #expect(plan.timeZone == "Asia/Kolkata")
    #expect(utc.local(plan.events[0].start) == "2026-09-19T18:40:00")
    #expect(utc.local(try #require(plan.reminders[0].due)) == "2026-09-19T17:35:00")
    #expect(plan.reminders[1].dateOnly)
    #expect(local.day(try #require(plan.reminders[1].due)) == "2026-09-20")
  }

  @Test func midnightTransitionPreservesCalendarDays() throws {
    // given
    let input = Profile(
      kind: .dataset,
      id: "santiago",
      locale: "es",
      timeZone: "America/Santiago",
      anchor: "2026-09-06",
      seed: 1,
      events: [
        EventSpec(
          id: "run",
          title: "Run",
          start: "2026-09-01T18:00",
          minutes: 45,
          recurrence: Recurrence(through: "2026-09-30", weekdays: Array(1...7))
        )
      ],
      reminders: [ReminderSpec(id: "call", title: "Call", due: "2026-09-06")],
      media: [MediaSpec(id: "runner", template: .date, offsetMinutes: 5, eventID: "run")]
    )

    // when
    let plan = try Planner.expand(input)

    // then
    #expect(plan.events.count == 30)
    #expect(plan.media.last?.id == "runner.2026-09-30")

    let clock = try ProfileClock(plan.timeZone)
    let due = try #require(plan.reminders.first?.due)
    #expect(clock.day(due) == "2026-09-06")
    #expect(throws: Problem.self) { try clock.parse("2026-09-06T00:15", field: "due") }
    #expect(throws: Problem.self) { try clock.parse("2026-02-30", field: "anchor", dateOnly: true) }
  }
}
