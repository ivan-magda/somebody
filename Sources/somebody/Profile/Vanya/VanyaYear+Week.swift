import Foundation

extension VanyaYear {
  mutating func thisWeek() throws {
    try upcomingEvents()
    try timetables()
    try tripTasks()
    try homeTasks()
  }

  private var route: String { "Владивосток → Уссурийск" }
  private var departure: String { "20:10" }
  private var travelDay: String { clock.day(today) }
  private var station: Place { Place(name: "Ж/д вокзал Владивостока") }

  private mutating func upcomingEvents() throws {
    events += [
      EventSpec(
        id: "ussuriysk",
        title: "\(route) с Лёшей",
        start: travelDay + "T" + departure,
        minutes: 135,
        place: station,
        notes: "Лёша ждёт у входа под часами.",
        contactIDs: ["lesha"]
      ),
      EventSpec(
        id: "pick-up",
        title: "К Лене за паспарту",
        start: try day(3) + "T14:10",
        minutes: 30,
        place: Place(name: "Багетная мастерская"),
        contactIDs: ["lena"]
      ),
      EventSpec(
        id: "proof",
        title: "С Ирой выбрать снимки для обложки",
        start: try day(5) + "T18:30",
        minutes: 90,
        place: Place(name: "У Иры на кухне"),
        notes: "Маяк или скалы с Русского?",
        contactIDs: ["ira"]
      ),
    ]
  }

  private mutating func timetables() throws {
    media += [
      MediaSpec(
        id: "earlier",
        template: .timetable,
        capturedAt: try day(-5) + "T12:25",
        place: station,
        title: route,
        detail: "2 места",
        value: "18:40",
        displayDate: travelDay,
        eventID: "ussuriysk",
        contactID: "lesha"
      ),
      MediaSpec(
        id: "current",
        template: .timetable,
        capturedAt: try day(-1) + "T23:05",
        place: station,
        title: route,
        detail: "Новое время",
        value: departure,
        displayDate: travelDay,
        eventID: "ussuriysk",
        contactID: "lesha"
      ),
    ]
  }

  private mutating func tripTasks() throws {
    tasks += [
      ReminderSpec(
        id: "buy",
        title: "Купить билеты в Уссурийск",
        due: try day(-5) + "T14:00",
        completedAt: try day(-5) + "T12:29",
        contactID: "lesha",
        eventID: "ussuriysk",
        mediaID: "earlier"
      ),
      ReminderSpec(
        id: "send",
        title: "Скинуть Лёше новые билеты",
        due: travelDay + "T17:00",
        contactID: "lesha",
        eventID: "ussuriysk",
        mediaID: "current"
      ),
    ]
  }

  private mutating func homeTasks() throws {
    tasks += [
      ReminderSpec(
        id: "meter",
        title: "Передать Вере Петровне показания",
        due: try day(-3),
        completedAt: try day(-3) + "T09:17",
        contactID: "vera"
      ),
      ReminderSpec(id: "slides", title: "Оцифровать папины слайды", contactID: "dad"),
      ReminderSpec(id: "returns", title: "Забрать насос из гаража", contactID: "valera"),
      ReminderSpec(
        id: "swim-pass",
        title: "Уточнить у Антона про абонемент",
        due: try day(2),
        contactID: "coach"
      ),
      ReminderSpec(
        id: "passe-partout",
        title: "Взять с собой оттиск для Лены",
        due: try day(3) + "T09:00",
        contactID: "lena",
        eventID: "pick-up"
      ),
      ReminderSpec(
        id: "crop",
        title: "Попробовать квадратный кадр со скалами",
        due: try day(4) + "T19:30",
        contactID: "ira",
        eventID: "proof",
        mediaID: "cliffs"
      ),
      ReminderSpec(
        id: "mum-post",
        title: "Маме оставить открытку с маяком",
        contactID: "mum",
        mediaID: "lighthouse"
      ),
    ]
  }
}
