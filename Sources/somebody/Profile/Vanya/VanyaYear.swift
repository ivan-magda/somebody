import Foundation

/// The dated records of one rolling year, collected in a few themed passes.
struct VanyaYear {
  let clock: ProfileClock
  let today: Date
  var events: [EventSpec] = []
  var tasks: [ReminderSpec] = []
  var media: [MediaSpec] = []

  func day(_ offset: Int, from date: Date? = nil) throws -> String {
    try clock.day(clock.adding(.day, offset, to: date ?? today))
  }

  /// Keep the ice in January and the green hills in summer. Choose a real
  /// weekend in the rolling year, leaving room for tickets bought earlier.
  func weekend(_ month: Int, near target: Int, sunday: Bool = false) throws -> Date {
    let calendar = clock.calendar
    let weekday = sunday ? 1 : 7
    let daysBack = (calendar.component(.weekday, from: today) - weekday + 6) % 7 + 1
    let pastWeekends = try (0..<51).map { weeks in
      try clock.adding(.day, -daysBack - weeks * 7, to: today)
    }

    func distanceToTarget(_ date: Date) -> Int {
      abs(calendar.component(.day, from: date) - target)
    }
    let closest =
      pastWeekends
      .filter { calendar.component(.month, from: $0) == month }
      .min { distanceToTarget($0) < distanceToTarget($1) }
    guard let closest else {
      throw Problem("anchor", "cannot find a weekend in month \(month)")
    }
    return closest
  }

  mutating func routines() throws {
    let first = try day(1, from: clock.adding(.year, -1, to: today))
    let last = try day(-1)
    let workshop = Place(name: "Мастерская «Третий оттиск»")
    events += [
      EventSpec(
        id: "swim",
        title: "Бассейн с Димой",
        start: first + "T07:30",
        minutes: 60,
        place: Place(name: "Бассейн «Олимпиец»"),
        contactIDs: ["dima"],
        recurrence: Recurrence(through: last, weekdays: [4])
      ),
      EventSpec(
        id: "dinner",
        title: "Ужин у родителей",
        start: first + "T18:30",
        minutes: 120,
        contactIDs: ["mum", "dad", "anya"],
        recurrence: Recurrence(through: last, weekdays: [5], ordinal: 1)
      ),
      EventSpec(
        id: "linocut",
        title: "Курс цветной линогравюры у Иры",
        start: try day(-302) + "T19:00",
        minutes: 120,
        place: workshop,
        contactIDs: ["ira"],
        recurrence: Recurrence(through: try day(-221), weekdays: [2])
      ),
      EventSpec(
        id: "print",
        title: "Открытая мастерская · печать",
        start: try day(-167) + "T18:30",
        minutes: 150,
        place: workshop,
        notes: "Свой валик и фартук",
        contactIDs: ["ira"],
        recurrence: Recurrence(through: try day(-6), weekdays: [2])
      ),
    ]
  }
}

// MARK: - Records

extension VanyaYear {
  struct Shot {
    let file: String
    let time: String
    let favorite: Bool
    let place: Place?

    init(_ file: String, _ time: String, favorite: Bool = false, at place: Place? = nil) {
      self.file = file
      self.time = time
      self.favorite = favorite
      self.place = place
    }
  }

  struct Outing {
    let id: String
    let title: String
    let date: Date
    let time: String
    let minutes: Int
    let place: Place
    let friend: String
    var notes: String?
    let shots: [Shot]
  }

  struct Poster {
    let id: String
    let title: String
    let detail: String
    let date: Date
    let time: String
    let venue: String
    let friend: String
    let saved: (daysBefore: Int, time: String)
  }

  struct Purchase {
    let id: String
    let title: String
    let amount: String
    let date: Date
    let time: String
    let shop: String
    let contact: String
    let detail: String
  }

  mutating func add(_ outing: Outing) {
    let day = clock.day(outing.date)
    events.append(
      EventSpec(
        id: outing.id,
        title: outing.title,
        start: day + "T" + outing.time,
        minutes: outing.minutes,
        place: outing.place,
        notes: outing.notes,
        contactIDs: [outing.friend]
      )
    )
    for shot in outing.shots {
      let key = (shot.file as NSString).deletingPathExtension
      media.append(
        MediaSpec(
          id: key,
          template: .bundled,
          capturedAt: day + "T" + shot.time,
          favorite: shot.favorite,
          place: shot.place ?? outing.place,
          asset: shot.file,
          eventID: outing.id,
          contactID: outing.friend
        )
      )
    }
  }

  mutating func add(_ poster: Poster) throws {
    let place = Place(name: poster.venue)
    let day = clock.day(poster.date)
    events.append(
      EventSpec(
        id: poster.id,
        title: poster.title,
        start: day + "T" + poster.time,
        minutes: 120,
        place: place,
        notes: poster.detail,
        contactIDs: [poster.friend]
      )
    )

    media.append(
      MediaSpec(
        id: poster.id + "-poster",
        template: .poster,
        capturedAt: try self.day(-poster.saved.daysBefore, from: poster.date) + "T"
          + poster.saved.time,
        place: place,
        title: poster.title,
        detail: poster.detail,
        value: poster.time,
        displayDate: day,
        eventID: poster.id,
        contactID: poster.friend
      )
    )
  }

  mutating func add(_ purchase: Purchase) {
    let place = Place(name: purchase.shop)
    let start = clock.day(purchase.date) + "T" + purchase.time
    events.append(
      EventSpec(
        id: purchase.id,
        title: purchase.title,
        start: start,
        minutes: 30,
        place: place,
        notes: "\(purchase.detail) · \(purchase.amount)",
        contactIDs: [purchase.contact]
      )
    )

    media.append(
      MediaSpec(
        id: purchase.id + "-receipt",
        template: .receipt,
        capturedAt: start,
        place: place,
        title: purchase.title,
        detail: purchase.detail,
        value: purchase.amount,
        eventID: purchase.id,
        contactID: purchase.contact
      )
    )
  }
}
