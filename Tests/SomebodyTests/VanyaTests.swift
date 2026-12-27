import Foundation
import Testing
@testable import somebody

struct VanyaTests {
    private let clock: ProfileClock

    init() throws {
        clock = try ProfileClock("Asia/Vladivostok")
    }

    @Test
    func timetableChangeSurvivesAnOfflineRoundTrip() throws {
        // Already the 27th in Vladivostok, still the 26th in UTC.
        let now = try Date("2026-12-26T14:00:00Z", strategy: .iso8601)
        let profile = try Vanya.profile(on: now)
        let data = try JSON.encode(profile)
        let sameDay = try Vanya.profile(on: now.addingTimeInterval(86_399))
        #expect(try JSON.encode(sameDay) == data)
        let plan = try Planner.expand(Profile.decode(data))
        #expect(plan.anchor == "2026-12-27")
        #expect(plan.kind == .persona)
        #expect(plan.timeZone == "Asia/Vladivostok")
        #expect(plan.stores == Store.allCases)

        let today = plan.events.filter { clock.day($0.start) == plan.anchor }
        try #require(today.count == 1)
        let train = today[0]
        #expect(train.title.contains("Уссурийск"))
        #expect(train.start == (try Date("2026-12-27T10:10:00Z", strategy: .iso8601)))

        let friends = plan.contacts.filter { $0.nickname == "Лёша" }
        try #require(friends.count == 1)
        #expect(train.contactIDs == [friends[0].id])
        let cards = plan.media.filter { $0.template == .timetable }.sorted { $0.capturedAt < $1.capturedAt }
        try #require(cards.count == 2)
        #expect(cards.compactMap(\.value) == ["18:40", "20:10"])
        #expect(cards.allSatisfy { $0.eventID == train.id && $0.displayDate == plan.anchor })

        let task = try #require(plan.reminders.first { $0.title == "Скинуть Лёше новые билеты" })
        #expect(task.completedAt == nil)
        #expect(task.mediaID == cards[1].id)
        #expect(task.contactID == friends[0].id)
        #expect(task.eventID == train.id)
    }

    @Test
    func safariMatchesTheRecordedTrip() throws {
        let date = try clock.parse("2026-12-27", field: "anchor", dateOnly: true)
        let plan = try Planner.expand(Vanya.profile(on: date))
        let cat = try #require(plan.media.first { $0.asset == "cat.mov" })
        #expect(cat.favorite)
        #expect(clock.local(cat.capturedAt) == "2026-09-19T13:41:07")
        let trip = try #require(plan.events.first { $0.id == cat.eventID })
        #expect(cat.place == trip.place)
        #expect(trip.contactIDs == ["lesha"])
        let tickets = try #require(plan.reminders.first { $0.id == "park-tickets" })
        let purchased = try #require(tickets.completedAt)
        #expect(clock.local(purchased) == "2026-09-18T19:42:00")
        #expect(tickets.eventID == trip.id)
        let send = try #require(plan.reminders.first { $0.mediaID == cat.id })
        let due = try #require(send.due)
        #expect(trip.end < due && due < date)
        #expect(send.completedAt == nil)
        #expect(send.contactID == "lesha")
    }

    @Test(arguments: ["2024-02-29", "2026-01-01", "2026-09-19", "2026-09-20", "2026-12-31"])
    func yearHasFourLinkedQuartersAndNoFuturePhotos(_ anchor: String) throws {
        let today = try clock.parse(anchor, field: "anchor", dateOnly: true)
        let start = try clock.adding(.day, 1, to: clock.adding(.year, -1, to: today))
        let profile = try Vanya.profile(on: today)
        #expect(profile.historyMonths == 12)
        let plan = try Planner.expand(profile)
        #expect(plan.events.filter { clock.day($0.start) == anchor }.map(\.id) == ["ussuriysk"])
        #expect(plan.events.contains { $0.start > today && clock.day($0.start) > anchor })
        #expect(plan.reminders.contains { $0.due == nil })
        #expect(plan.media.allSatisfy { (start..<today).contains($0.capturedAt) })
        #expect(Set(plan.media.compactMap(\.asset)).count == plan.media.filter { $0.template == .bundled }.count)

        let pastTrips = plan.events.filter { $0.start < today && $0.contactIDs == ["lesha"] }
        #expect(Set(pastTrips.compactMap(\.place?.name)).count >= 2)
        let linked = Set(plan.media.compactMap(\.eventID))
        for month in stride(from: 0, to: 12, by: 3) {
            let first = try clock.adding(.month, month, to: start)
            let last = try clock.adding(.month, month + 3, to: start)
            #expect(plan.events.contains { (first..<last).contains($0.start) && linked.contains($0.id) })
        }

        for shot in plan.media where shot.template == .bundled {
            let event = try #require(plan.events.first { $0.id == shot.eventID })
            #expect((event.start..<event.end).contains(shot.capturedAt))
        }
    }
}
