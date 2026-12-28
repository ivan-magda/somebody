import Foundation

extension VanyaYear {
  mutating func cameraRoll() throws {
    try winterLighthouse()
    try russianIsland()
    try seasideWithNinaAndDad()
    try oceanarium()
    try oldTown()
    try seaTerminal()
    try bridgeAtDayAndNight()
    try safari()
    try underwaterHousing()
  }

  private var spit: Place {
    Place(name: "Токаревская кошка", latitude: 43.070470, longitude: 131.847812)
  }

  private mutating func winterLighthouse() throws {
    add(
      Outing(
        id: "ice-walk",
        title: "С Лёшей на маяк · ищем ларг",
        date: try weekend(1, near: 26),
        time: "13:30",
        minutes: 135,
        place: spit,
        friend: "lesha",
        shots: [
          Shot("lighthouse.jpg", "14:07:52"), Shot("ice.jpg", "15:05:24", favorite: true),
        ]
      )
    )

    add(
      Outing(
        id: "beacon-walk",
        title: "Ночной маяк с Костей",
        date: try weekend(1, near: 12, sunday: true),
        time: "21:45",
        minutes: 60,
        place: spit,
        friend: "kostya",
        notes: "Взять штатив",
        shots: [
          Shot("beacon.jpg", "22:17:57"), Shot("moon.jpg", "22:26:33"),
        ]
      )
    )
  }

  private mutating func russianIsland() throws {
    let capeDay = try weekend(5, near: 21)
    add(
      Outing(
        id: "tobizina",
        title: "На Русский с Лёшей · мыс Тобизина",
        date: capeDay,
        time: "09:00",
        minutes: 300,
        place: Place(name: "Мыс Тобизина", latitude: 42.946161, longitude: 131.872331),
        friend: "lesha",
        notes: "Термос у меня. Лёша берёт бутерброды.",
        shots: [
          Shot("cape.jpg", "11:14:43"), Shot("rocks.jpg", "11:16:58"),
          Shot("cliffs.jpg", "11:29:12", favorite: true),
        ]
      )
    )

    tasks.append(
      ReminderSpec(
        id: "thermos",
        title: "Залить чай в большой термос",
        due: clock.day(capeDay) + "T08:15",
        completedAt: clock.day(capeDay) + "T08:07",
        contactID: "lesha",
        eventID: "tobizina"
      )
    )
  }

  private mutating func seasideWithNinaAndDad() throws {
    add(
      Outing(
        id: "hill",
        title: "Позавтракать с Ниной у моря",
        date: try weekend(6, near: 6, sunday: true),
        time: "09:00",
        minutes: 90,
        place: Place(name: "Набережная улица", latitude: 43.116531, longitude: 131.876958),
        friend: "nina",
        shots: [Shot("treetops.jpg", "09:35:12"), Shot("bay.jpg", "09:39:14")]
      )
    )

    add(
      Outing(
        id: "rail",
        title: "С папой на Санаторную",
        date: try weekend(6, near: 24),
        time: "14:00",
        minutes: 140,
        place: Place(name: "Парк Лазо", latitude: 43.230118, longitude: 131.979366),
        friend: "dad",
        shots: [
          Shot("train.mov", "14:32:11", at: Place(name: "Платформа Санаторная")),
          Shot("fountain.jpg", "14:34:58"), Shot("shore.jpg", "15:24:01"),
        ]
      )
    )
  }

  private mutating func oceanarium() throws {
    add(
      Outing(
        id: "ocean",
        title: "Океанариум с Аней и Мишкой",
        date: try weekend(7, near: 14),
        time: "09:30",
        minutes: 210,
        place: Place(name: "Приморский океанариум"),
        friend: "anya",
        shots: [
          Shot("aquarium.jpg", "09:49:29"), Shot("dome.jpg", "09:59:11"),
          Shot("boardwalk.jpg", "10:02:27"),
        ]
      )
    )
  }

  private mutating func oldTown() throws {
    let harbour = Place(
      name: "Корабельная набережная",
      latitude: 43.112814,
      longitude: 131.890751
    )
    let cityDay = try weekend(8, near: 10, sunday: true)
    add(
      Outing(
        id: "port",
        title: "С Юки по старому городу",
        date: cityDay,
        time: "08:15",
        minutes: 390,
        place: harbour,
        friend: "yuki",
        shots: [
          Shot("ship.jpg", "08:35:04"),
          Shot(
            "locomotive.jpg",
            "09:22:13",
            at: Place(name: "Вокзал", latitude: 43.111999, longitude: 131.882005)
          ),
          Shot(
            "yard.jpg",
            "13:35:35",
            at: Place(name: "Двор ГУМа", latitude: 43.115823, longitude: 131.887097)
          ),
          Shot("quay.jpg", "14:24:01"),
        ]
      )
    )

    tasks.append(
      ReminderSpec(
        id: "send-yard",
        title: "Отправить Юки фото дворика",
        due: clock.day(cityDay) + "T21:00",
        completedAt: clock.day(cityDay) + "T18:27",
        contactID: "yuki",
        eventID: "port",
        mediaID: "yard"
      )
    )
  }

  private mutating func seaTerminal() throws {
    add(
      Outing(
        id: "dock",
        title: "Встретить Никиту у морвокзала",
        date: try weekend(8, near: 25),
        time: "15:45",
        minutes: 165,
        place: Place(name: "Морской вокзал"),
        friend: "nikita",
        shots: [Shot("terminal.jpg", "15:59:24"), Shot("ferry.jpg", "18:14:20")]
      )
    )
  }

  private mutating func bridgeAtDayAndNight() throws {
    let lookout = Place(name: "Орлиное гнездо", latitude: 43.119475, longitude: 131.894149)
    let bridgeDay = try weekend(9, near: 6, sunday: true)
    add(
      Outing(
        id: "day-view",
        title: "Золотой мост для диптиха",
        date: bridgeDay,
        time: "09:00",
        minutes: 45,
        place: lookout,
        friend: "ira",
        shots: [
          Shot("bridge.jpg", "09:26:08"), Shot("city.jpg", "09:27:28"),
          Shot("wires.jpg", "09:29:44"),
        ]
      )
    )

    add(
      Outing(
        id: "night-view",
        title: "Тот же ракурс после заката",
        date: bridgeDay,
        time: "20:00",
        minutes: 45,
        place: lookout,
        friend: "ira",
        shots: [
          Shot("night.jpg", "20:12:03"), Shot("lights.jpg", "20:15:36", favorite: true),
        ]
      )
    )
  }

  private mutating func safari() throws {
    let trip = try weekend(9, near: 19)
    let friday = try day(-1, from: trip)
    let ponds = Place(name: "Штыковские пруды", latitude: 43.413800, longitude: 132.421933)
    add(
      Outing(
        id: "safari",
        title: "С Лёшей в сафари-парк, потом на пруды",
        date: trip,
        time: "11:00",
        minutes: 300,
        place: Place(name: "Приморский сафари-парк", latitude: 43.324332, longitude: 132.402538),
        friend: "lesha",
        shots: [
          Shot("bears.mov", "12:46:11"), Shot("raccoon.jpg", "13:36:48"),
          Shot("wildcat.jpg", "13:40:59"), Shot("cat.mov", "13:41:07", favorite: true),
          Shot("park.jpg", "14:11:04"), Shot("lotuses.jpg", "14:47:20", at: ponds),
          Shot("ponds.jpg", "15:09:21", at: ponds),
        ]
      )
    )

    tasks += [
      ReminderSpec(
        id: "park-tickets",
        title: "Купить два билета в парк",
        due: friday + "T21:00",
        completedAt: friday + "T19:42",
        contactID: "lesha",
        eventID: "safari"
      ),
      ReminderSpec(
        id: "send-cat",
        title: "Скинуть Лёше видео с котом",
        due: clock.day(trip) + "T21:00",
        contactID: "lesha",
        eventID: "safari",
        mediaID: "cat"
      ),
    ]
  }

  private mutating func underwaterHousing() throws {
    let underwaterDay = try weekend(11, near: 27)
    add(
      Outing(
        id: "underwater",
        title: "Испытать подводный бокс с Костей",
        date: underwaterDay,
        time: "15:30",
        minutes: 90,
        place: spit,
        friend: "kostya",
        shots: [
          Shot("pebbles.jpg", "16:02:52"), Shot("starfish.jpg", "16:25:21", favorite: true),
        ]
      )
    )

    tasks.append(
      ReminderSpec(
        id: "case",
        title: "Вернуть Владу подводный бокс",
        due: clock.day(underwaterDay) + "T19:00",
        completedAt: clock.day(underwaterDay) + "T18:36",
        contactID: "vlad",
        eventID: "underwater",
        mediaID: "starfish"
      )
    )
  }
}
