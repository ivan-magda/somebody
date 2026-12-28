import Foundation

/// A year in Vladivostok. Resolve the dates once, then serialize the same
/// ordinary profile that a person or an agent could have written by hand.
enum Vanya {
  static func profile(on date: Date) throws -> Profile {
    let zone = "Asia/Vladivostok"
    let clock = try ProfileClock(zone)
    var year = VanyaYear(clock: clock, today: clock.calendar.startOfDay(for: date))
    try year.routines()
    try year.cameraRoll()
    try year.aroundTown()
    try year.thisWeek()
    return Profile(
      kind: .persona,
      id: "vanya",
      name: "Vanya",
      locale: "ru_RU",
      timeZone: zone,
      anchor: clock.day(date),
      seed: 131_882,
      owner: "Ваня Климов",
      historyMonths: 12,
      contacts: contacts,
      events: year.events.sorted { $0.start < $1.start },
      reminders: year.tasks,
      media: year.media.sorted { ($0.capturedAt ?? "") < ($1.capturedAt ?? "") }
    )
  }

  private static let contacts = [
    Person(
      id: "lesha",
      givenName: "Алексей",
      familyName: "Ветров",
      nickname: "Лёша",
      phones: ["+70005550123", "+70005550144"],
      emails: ["lesha@example.com"],
      avatar: true
    ),
    Person(id: "mum", givenName: "Мама", phones: ["+70005550127"], avatar: true),
    Person(id: "dad", givenName: "Папа", phones: ["+70005550185", "+70005550186"]),
    Person(
      id: "anya",
      givenName: "Аня",
      familyName: "Климова",
      phones: ["+70005550125"],
      avatar: true
    ),
    Person(id: "dima", givenName: "Дима", familyName: "Пак", phones: ["+70005550171"]),
    Person(
      id: "ira",
      givenName: "Ирина",
      familyName: "Ли",
      nickname: "Ира",
      organization: "Третий оттиск",
      phones: ["+70005550118"],
      emails: ["ira@example.com"],
      avatar: true
    ),
    Person(id: "kostya", givenName: "Костя", familyName: "Зимин", phones: ["+70005550150"]),
    Person(
      id: "nina",
      givenName: "Нина",
      familyName: "Юдина",
      phones: ["+70005550110"],
      avatar: true
    ),
    Person(
      id: "lena",
      givenName: "Лена",
      organization: "Багетная мастерская",
      phones: ["+70005550152"]
    ),
    Person(id: "vlad", givenName: "Влад", organization: "Прокат оптики", phones: ["+70005550163"]),
    Person(id: "yuki", givenName: "Yuki", familyName: "Sato", emails: ["yuki@example.com"]),
    Person(id: "valera", givenName: "Валера", nickname: "Гараж", phones: ["+70005550175"]),
    Person(id: "vera", givenName: "Вера Петровна", organization: "ТСЖ", phones: ["+70005550115"]),
    Person(id: "nikita", givenName: "Никита", familyName: "Ким", phones: ["+70005550141"]),
    Person(
      id: "coach",
      givenName: "Антон",
      familyName: "Ким",
      organization: "Бассейн",
      phones: ["+70005550120"]
    ),
    Person(id: "studio", organization: "Третий оттиск", emails: ["print@example.com"]),
    Person(id: "service", organization: "Велоремонт на Луговой", phones: ["+70005550113"]),
    Person(
      id: "paper",
      organization: "Склад бумаги",
      phones: ["+70005550117"],
      emails: ["paper@example.com"]
    ),
  ]
}
