import Foundation

extension VanyaYear {
  mutating func aroundTown() throws {
    try cinemaAndCamera()
    try marketAndBike()
    try vinylSwap()
    try framesAndDance()
    try cardPaper()
    try autumnEvenings()
    try winterFair()
  }

  private mutating func cinemaAndCamera() throws {
    let cinema = try weekend(2, near: 14)
    try add(
      Poster(
        id: "cinema",
        title: "Немое кино",
        detail: "Сеанс с тапёром",
        date: cinema,
        time: "19:30",
        venue: "Кинотеатр «Океан»",
        friend: "nina",
        saved: (6, "08:19")
      )
    )

    tasks.append(
      ReminderSpec(
        id: "book",
        title: "Забронировать два места у прохода",
        due: try day(-4, from: cinema) + "T12:00",
        completedAt: try day(-5, from: cinema) + "T18:10",
        contactID: "nina",
        eventID: "cinema",
        mediaID: "cinema-poster"
      )
    )

    add(
      Purchase(
        id: "camera",
        title: "Чистка матрицы",
        amount: "1 800 ₽",
        date: try weekend(2, near: 22, sunday: true),
        time: "15:30",
        shop: "Мастерская Влада",
        contact: "vlad",
        detail: "Заказ 0183"
      )
    )
  }

  private mutating func marketAndBike() throws {
    try add(
      Poster(
        id: "market",
        title: "Бумажный март",
        detail: "Открытки и авторские книги",
        date: weekend(3, near: 9),
        time: "12:00",
        venue: "Цех № 3",
        friend: "ira",
        saved: (3, "16:32")
      )
    )

    add(
      Purchase(
        id: "bike",
        title: "Подготовка к сезону",
        amount: "2 400 ₽",
        date: try weekend(4, near: 6),
        time: "12:30",
        shop: "Велоремонт на Луговой",
        contact: "service",
        detail: "Цепь и две камеры"
      )
    )
  }

  private mutating func vinylSwap() throws {
    let vinyl = try weekend(4, near: 19, sunday: true)
    try add(
      Poster(
        id: "vinyl",
        title: "Виниловый обмен",
        detail: "Захвати пластинку",
        date: vinyl,
        time: "16:00",
        venue: "Двор «Чайки»",
        friend: "kostya",
        saved: (4, "09:22")
      )
    )

    events.append(
      EventSpec(
        id: "records",
        title: "К папе за пластинками",
        start: try day(-2, from: vinyl) + "T12:45",
        minutes: 50,
        notes: "Проверить обе стороны на проигрывателе.",
        contactIDs: ["dad"]
      )
    )

    tasks.append(
      ReminderSpec(
        id: "needle",
        title: "Захватить для папы новую иглу",
        due: try day(-2, from: vinyl) + "T11:00",
        completedAt: try day(-2, from: vinyl) + "T08:26",
        contactID: "dad",
        eventID: "records"
      )
    )
  }

  private mutating func framesAndDance() throws {
    add(
      Purchase(
        id: "frames",
        title: "Две рамки для гравюр",
        amount: "1 240 ₽",
        date: try weekend(5, near: 10, sunday: true),
        time: "11:45",
        shop: "Багетная мастерская",
        contact: "lena",
        detail: "Чёрный ясень, 21 × 30"
      )
    )

    try add(
      Poster(
        id: "dance",
        title: "Танцы у моря",
        detail: "Джазовый квартет",
        date: weekend(7, near: 26, sunday: true),
        time: "19:00",
        venue: "Спортивная набережная",
        friend: "nina",
        saved: (1, "12:18")
      )
    )
  }

  private mutating func cardPaper() throws {
    let paperDay = try weekend(10, near: 4)
    add(
      Purchase(
        id: "stock",
        title: "Бумага для открыток",
        amount: "1 650 ₽",
        date: paperDay,
        time: "10:15",
        shop: "Склад бумаги",
        contact: "paper",
        detail: "50 листов, хлопок"
      )
    )

    tasks.append(
      ReminderSpec(
        id: "paper-order",
        title: "Переслать Ире чек за бумагу",
        due: clock.day(paperDay) + "T12:00",
        completedAt: clock.day(paperDay) + "T10:24",
        contactID: "ira",
        eventID: "stock",
        mediaID: "stock-receipt"
      )
    )
  }

  private mutating func autumnEvenings() throws {
    try add(
      Poster(
        id: "walk",
        title: "Городские буквы",
        detail: "Прогулка по старым вывескам",
        date: weekend(10, near: 17, sunday: true),
        time: "14:30",
        venue: "Начало у почтамта",
        friend: "ira",
        saved: (2, "18:47")
      )
    )

    try add(
      Poster(
        id: "gig",
        title: "Пятый причал",
        detail: "Акустический концерт",
        date: weekend(11, near: 7, sunday: true),
        time: "20:00",
        venue: "Бар «Швартов»",
        friend: "dima",
        saved: (5, "13:05")
      )
    )
  }

  private mutating func winterFair() throws {
    try add(
      Poster(
        id: "fair",
        title: "Море в конверте",
        detail: "Ярмарка печатной графики",
        date: weekend(12, near: 14),
        time: "11:00",
        venue: "Мастерская «Третий оттиск»",
        friend: "ira",
        saved: (7, "20:43")
      )
    )

    add(
      Purchase(
        id: "cards",
        title: "Печать открыток",
        amount: "900 ₽",
        date: try weekend(12, near: 22, sunday: true),
        time: "16:30",
        shop: "Третий оттиск",
        contact: "studio",
        detail: "15 штук, два цвета"
      )
    )
  }
}
