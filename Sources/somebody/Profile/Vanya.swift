import Foundation

/// A year in Vladivostok. Resolve the dates once, then serialize the same
/// ordinary profile that a person or an agent could have written by hand.
enum Vanya {
    static func profile(on date: Date) throws -> Profile {
        let zone = "Asia/Vladivostok"
        let clock = try ProfileClock(zone)
        var year = Year(clock: clock, today: clock.calendar.startOfDay(for: date))
        try year.routines()
        try year.cameraRoll()
        try year.aroundTown()
        try year.thisWeek()
        return Profile(
            kind: .persona, id: "vanya", name: "Vanya", locale: "ru_RU", timeZone: zone,
            anchor: clock.day(date), seed: 131_882, owner: "Ваня Климов", historyMonths: 12,
            contacts: contacts, events: year.events.sorted { $0.start < $1.start },
            reminders: year.tasks, media: year.media.sorted { ($0.capturedAt ?? "") < ($1.capturedAt ?? "") }
        )
    }

    private static let contacts = [
        Person(id: "lesha", givenName: "Алексей", familyName: "Ветров", nickname: "Лёша",
               phones: ["+70005550123", "+70005550144"], emails: ["lesha@example.com"], avatar: true),
        Person(id: "mum", givenName: "Мама", phones: ["+70005550127"], avatar: true),
        Person(id: "dad", givenName: "Папа", phones: ["+70005550185", "+70005550186"]),
        Person(id: "anya", givenName: "Аня", familyName: "Климова", phones: ["+70005550125"], avatar: true),
        Person(id: "dima", givenName: "Дима", familyName: "Пак", phones: ["+70005550171"]),
        Person(id: "ira", givenName: "Ирина", familyName: "Ли", nickname: "Ира",
               organization: "Третий оттиск", phones: ["+70005550118"], emails: ["ira@example.com"], avatar: true),
        Person(id: "kostya", givenName: "Костя", familyName: "Зимин", phones: ["+70005550150"]),
        Person(id: "nina", givenName: "Нина", familyName: "Юдина", phones: ["+70005550110"], avatar: true),
        Person(id: "lena", givenName: "Лена", organization: "Багетная мастерская", phones: ["+70005550152"]),
        Person(id: "vlad", givenName: "Влад", organization: "Прокат оптики", phones: ["+70005550163"]),
        Person(id: "yuki", givenName: "Yuki", familyName: "Sato", emails: ["yuki@example.com"]),
        Person(id: "valera", givenName: "Валера", nickname: "Гараж", phones: ["+70005550175"]),
        Person(id: "vera", givenName: "Вера Петровна", organization: "ТСЖ", phones: ["+70005550115"]),
        Person(id: "nikita", givenName: "Никита", familyName: "Ким", phones: ["+70005550141"]),
        Person(id: "coach", givenName: "Антон", familyName: "Ким", organization: "Бассейн",
               phones: ["+70005550120"]),
        Person(id: "studio", organization: "Третий оттиск", emails: ["print@example.com"]),
        Person(id: "service", organization: "Велоремонт на Луговой", phones: ["+70005550113"]),
        Person(id: "paper", organization: "Склад бумаги", phones: ["+70005550117"], emails: ["paper@example.com"]),
    ]

    private struct Year {
        let clock: ProfileClock
        let today: Date
        var events: [EventSpec] = []
        var tasks: [ReminderSpec] = []
        var media: [MediaSpec] = []

        func day(_ offset: Int, from date: Date? = nil) throws -> String {
            try clock.day(clock.adding(.day, offset, to: date ?? today))
        }

        // Keep the ice in January and the green hills in summer. Choose a real
        // weekend in the rolling year, leaving room for tickets bought earlier.
        func weekend(_ month: Int, near target: Int, sunday: Bool = false) throws -> Date {
            let calendar = clock.calendar
            let weekday = sunday ? 1 : 7
            let daysBack = (calendar.component(.weekday, from: today) - weekday + 6) % 7 + 1
            let candidates = try (0..<51).map { try clock.adding(.day, -daysBack - $0 * 7, to: today) }
                .filter { calendar.component(.month, from: $0) == month }
            func distance(_ date: Date) -> Int { abs(calendar.component(.day, from: date) - target) }
            guard let closest = candidates.min(by: { distance($0) < distance($1) })
            else { throw Problem("anchor", "cannot find a weekend in month \(month)") }
            return closest
        }

        mutating func routines() throws {
            let first = try day(1, from: clock.adding(.year, -1, to: today))
            let last = try day(-1)
            let workshop = Place(name: "Мастерская «Третий оттиск»")
            events += [
                EventSpec(id: "swim", title: "Бассейн с Димой", start: first + "T07:30",
                          minutes: 60, place: Place(name: "Бассейн «Олимпиец»"), contactIDs: ["dima"],
                          recurrence: Recurrence(through: last, weekdays: [4])),
                EventSpec(id: "dinner", title: "Ужин у родителей", start: first + "T18:30",
                          minutes: 120, contactIDs: ["mum", "dad", "anya"],
                          recurrence: Recurrence(through: last, weekdays: [5], ordinal: 1)),
                EventSpec(id: "linocut", title: "Курс цветной линогравюры у Иры", start: try day(-302) + "T19:00",
                          minutes: 120, place: workshop, contactIDs: ["ira"],
                          recurrence: Recurrence(through: try day(-221), weekdays: [2])),
                EventSpec(id: "print", title: "Открытая мастерская · печать", start: try day(-167) + "T18:30",
                          minutes: 150, place: workshop, notes: "Свой валик и фартук", contactIDs: ["ira"],
                          recurrence: Recurrence(through: try day(-6), weekdays: [2])),
            ]
        }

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

        mutating func outing(
            _ id: String, _ title: String, on date: Date, at time: String, minutes: Int,
            place: Place, with friend: String, notes: String? = nil, shots: [Shot]
        ) {
            let day = clock.day(date)
            events.append(EventSpec(id: id, title: title, start: day + "T" + time, minutes: minutes,
                                    place: place, notes: notes, contactIDs: [friend]))
            for shot in shots {
                let key = (shot.file as NSString).deletingPathExtension
                media.append(MediaSpec(
                    id: key, template: .bundled, capturedAt: day + "T" + shot.time,
                    favorite: shot.favorite, place: shot.place ?? place,
                    asset: shot.file, eventID: id, contactID: friend
                ))
            }
        }

        mutating func cameraRoll() throws {
            let spit = Place(name: "Токаревская кошка", latitude: 43.070470, longitude: 131.847812)
            outing("ice-walk", "С Лёшей на маяк · ищем ларг", on: try weekend(1, near: 26),
                   at: "13:30", minutes: 135, place: spit, with: "lesha", shots: [
                    Shot("lighthouse.jpg", "14:07:52"), Shot("ice.jpg", "15:05:24", favorite: true),
                   ])
            outing("beacon-walk", "Ночной маяк с Костей", on: try weekend(1, near: 12, sunday: true),
                   at: "21:45", minutes: 60, place: spit, with: "kostya", notes: "Взять штатив", shots: [
                    Shot("beacon.jpg", "22:17:57"), Shot("moon.jpg", "22:26:33"),
                   ])
            let capeDay = try weekend(5, near: 21)
            outing("tobizina", "На Русский с Лёшей · мыс Тобизина", on: capeDay, at: "09:00",
                   minutes: 300, place: Place(name: "Мыс Тобизина", latitude: 42.946161, longitude: 131.872331),
                   with: "lesha", notes: "Термос у меня. Лёша берёт бутерброды.", shots: [
                    Shot("cape.jpg", "11:14:43"), Shot("rocks.jpg", "11:16:58"),
                    Shot("cliffs.jpg", "11:29:12", favorite: true),
                   ])
            tasks.append(ReminderSpec(id: "thermos", title: "Залить чай в большой термос",
                                      due: clock.day(capeDay) + "T08:15", completedAt: clock.day(capeDay) + "T08:07",
                                      contactID: "lesha", eventID: "tobizina"))
            outing("hill", "Позавтракать с Ниной у моря", on: try weekend(6, near: 6, sunday: true),
                   at: "09:00", minutes: 90,
                   place: Place(name: "Набережная улица", latitude: 43.116531, longitude: 131.876958),
                   with: "nina", shots: [Shot("treetops.jpg", "09:35:12"), Shot("bay.jpg", "09:39:14")])
            outing("rail", "С папой на Санаторную", on: try weekend(6, near: 24),
                   at: "14:00", minutes: 140, place: Place(name: "Парк Лазо", latitude: 43.230118, longitude: 131.979366),
                   with: "dad", shots: [
                    Shot("train.mov", "14:32:11", at: Place(name: "Платформа Санаторная")),
                    Shot("fountain.jpg", "14:34:58"), Shot("shore.jpg", "15:24:01"),
                   ])
            outing("ocean", "Океанариум с Аней и Мишкой", on: try weekend(7, near: 14),
                   at: "09:30", minutes: 210, place: Place(name: "Приморский океанариум"), with: "anya", shots: [
                    Shot("aquarium.jpg", "09:49:29"), Shot("dome.jpg", "09:59:11"),
                    Shot("boardwalk.jpg", "10:02:27"),
                   ])
            let harbour = Place(name: "Корабельная набережная", latitude: 43.112814, longitude: 131.890751)
            let cityDay = try weekend(8, near: 10, sunday: true)
            outing("port", "С Юки по старому городу", on: cityDay,
                   at: "08:15", minutes: 390, place: harbour, with: "yuki", shots: [
                    Shot("ship.jpg", "08:35:04"),
                    Shot("locomotive.jpg", "09:22:13", at: Place(name: "Вокзал", latitude: 43.111999, longitude: 131.882005)),
                    Shot("yard.jpg", "13:35:35", at: Place(name: "Двор ГУМа", latitude: 43.115823, longitude: 131.887097)),
                    Shot("quay.jpg", "14:24:01"),
                   ])
            tasks.append(ReminderSpec(id: "send-yard", title: "Отправить Юки фото дворика",
                                      due: clock.day(cityDay) + "T21:00", completedAt: clock.day(cityDay) + "T18:27",
                                      contactID: "yuki", eventID: "port", mediaID: "yard"))
            outing("dock", "Встретить Никиту у морвокзала", on: try weekend(8, near: 25),
                   at: "15:45", minutes: 165, place: Place(name: "Морской вокзал"), with: "nikita",
                   shots: [Shot("terminal.jpg", "15:59:24"), Shot("ferry.jpg", "18:14:20")])
            let lookout = Place(name: "Орлиное гнездо", latitude: 43.119475, longitude: 131.894149)
            let bridgeDay = try weekend(9, near: 6, sunday: true)
            outing("day-view", "Золотой мост для диптиха", on: bridgeDay, at: "09:00", minutes: 45,
                   place: lookout, with: "ira", shots: [
                    Shot("bridge.jpg", "09:26:08"), Shot("city.jpg", "09:27:28"), Shot("wires.jpg", "09:29:44"),
                   ])
            outing("night-view", "Тот же ракурс после заката", on: bridgeDay, at: "20:00", minutes: 45,
                   place: lookout, with: "ira", shots: [
                    Shot("night.jpg", "20:12:03"), Shot("lights.jpg", "20:15:36", favorite: true),
                   ])
            try safari()
            let underwaterDay = try weekend(11, near: 27)
            outing("underwater", "Испытать подводный бокс с Костей", on: underwaterDay, at: "15:30",
                   minutes: 90, place: spit, with: "kostya", shots: [
                    Shot("pebbles.jpg", "16:02:52"), Shot("starfish.jpg", "16:25:21", favorite: true),
                   ])
            tasks.append(ReminderSpec(id: "case", title: "Вернуть Владу подводный бокс",
                                      due: clock.day(underwaterDay) + "T19:00",
                                      completedAt: clock.day(underwaterDay) + "T18:36", contactID: "vlad",
                                      eventID: "underwater", mediaID: "starfish"))
        }

        mutating func safari() throws {
            let trip = try weekend(9, near: 19)
            let friday = try day(-1, from: trip)
            let ponds = Place(name: "Штыковские пруды", latitude: 43.413800, longitude: 132.421933)
            outing("safari", "С Лёшей в сафари-парк, потом на пруды", on: trip, at: "11:00", minutes: 300,
                   place: Place(name: "Приморский сафари-парк", latitude: 43.324332, longitude: 132.402538),
                   with: "lesha", shots: [
                    Shot("bears.mov", "12:46:11"), Shot("raccoon.jpg", "13:36:48"),
                    Shot("wildcat.jpg", "13:40:59"), Shot("cat.mov", "13:41:07", favorite: true),
                    Shot("park.jpg", "14:11:04"), Shot("lotuses.jpg", "14:47:20", at: ponds),
                    Shot("ponds.jpg", "15:09:21", at: ponds),
                   ])
            tasks += [
                ReminderSpec(id: "park-tickets", title: "Купить два билета в парк", due: friday + "T21:00",
                             completedAt: friday + "T19:42", contactID: "lesha", eventID: "safari"),
                ReminderSpec(id: "send-cat", title: "Скинуть Лёше видео с котом", due: clock.day(trip) + "T21:00",
                             contactID: "lesha", eventID: "safari", mediaID: "cat"),
            ]
        }

        mutating func poster(
            _ id: String, _ title: String, _ detail: String, on date: Date, at time: String,
            venue: String, with friend: String, saved: (daysBefore: Int, time: String)
        ) throws {
            let place = Place(name: venue)
            let day = clock.day(date)
            events.append(EventSpec(id: id, title: title, start: day + "T" + time, minutes: 120,
                                    place: place, notes: detail, contactIDs: [friend]))
            media.append(MediaSpec(id: id + "-poster", template: .poster,
                                   capturedAt: try self.day(-saved.daysBefore, from: date) + "T" + saved.time,
                                   place: place, title: title, detail: detail, value: time, displayDate: day,
                                   eventID: id, contactID: friend))
        }

        mutating func purchase(
            _ id: String, _ title: String, _ amount: String, on date: Date, at time: String,
            shop: String, contact: String, detail: String
        ) {
            let place = Place(name: shop)
            let start = clock.day(date) + "T" + time
            events.append(EventSpec(id: id, title: title, start: start, minutes: 30, place: place,
                                    notes: "\(detail) · \(amount)", contactIDs: [contact]))
            media.append(MediaSpec(id: id + "-receipt", template: .receipt, capturedAt: start, place: place,
                                   title: title, detail: detail, value: amount, eventID: id, contactID: contact))
        }

        mutating func aroundTown() throws {
            let cinema = try weekend(2, near: 14)
            try poster("cinema", "Немое кино", "Сеанс с тапёром", on: cinema, at: "19:30",
                       venue: "Кинотеатр «Океан»", with: "nina", saved: (6, "08:19"))
            tasks.append(ReminderSpec(id: "book", title: "Забронировать два места у прохода",
                                      due: try day(-4, from: cinema) + "T12:00",
                                      completedAt: try day(-5, from: cinema) + "T18:10", contactID: "nina",
                                      eventID: "cinema", mediaID: "cinema-poster"))
            purchase("camera", "Чистка матрицы", "1 800 ₽", on: try weekend(2, near: 22, sunday: true),
                     at: "15:30", shop: "Мастерская Влада", contact: "vlad", detail: "Заказ 0183")
            try poster("market", "Бумажный март", "Открытки и авторские книги", on: weekend(3, near: 9),
                       at: "12:00", venue: "Цех № 3", with: "ira", saved: (3, "16:32"))
            purchase("bike", "Подготовка к сезону", "2 400 ₽", on: try weekend(4, near: 6),
                     at: "12:30", shop: "Велоремонт на Луговой", contact: "service", detail: "Цепь и две камеры")
            let vinyl = try weekend(4, near: 19, sunday: true)
            try poster("vinyl", "Виниловый обмен", "Захвати пластинку", on: vinyl,
                       at: "16:00", venue: "Двор «Чайки»", with: "kostya", saved: (4, "09:22"))
            events.append(EventSpec(id: "records", title: "К папе за пластинками", start: try day(-2, from: vinyl) + "T12:45",
                                    minutes: 50, notes: "Проверить обе стороны на проигрывателе.", contactIDs: ["dad"]))
            tasks.append(ReminderSpec(id: "needle", title: "Захватить для папы новую иглу",
                                      due: try day(-2, from: vinyl) + "T11:00", completedAt: try day(-2, from: vinyl) + "T08:26",
                                      contactID: "dad", eventID: "records"))
            purchase("frames", "Две рамки для гравюр", "1 240 ₽", on: try weekend(5, near: 10, sunday: true),
                     at: "11:45", shop: "Багетная мастерская", contact: "lena", detail: "Чёрный ясень, 21 × 30")
            try poster("dance", "Танцы у моря", "Джазовый квартет", on: weekend(7, near: 26, sunday: true),
                       at: "19:00", venue: "Спортивная набережная", with: "nina", saved: (1, "12:18"))
            let paperDay = try weekend(10, near: 4)
            purchase("stock", "Бумага для открыток", "1 650 ₽", on: paperDay,
                     at: "10:15", shop: "Склад бумаги", contact: "paper", detail: "50 листов, хлопок")
            tasks.append(ReminderSpec(id: "paper-order", title: "Переслать Ире чек за бумагу",
                                      due: clock.day(paperDay) + "T12:00", completedAt: clock.day(paperDay) + "T10:24",
                                      contactID: "ira", eventID: "stock", mediaID: "stock-receipt"))
            try poster("walk", "Городские буквы", "Прогулка по старым вывескам", on: weekend(10, near: 17, sunday: true),
                       at: "14:30", venue: "Начало у почтамта", with: "ira", saved: (2, "18:47"))
            try poster("gig", "Пятый причал", "Акустический концерт", on: weekend(11, near: 7, sunday: true),
                       at: "20:00", venue: "Бар «Швартов»", with: "dima", saved: (5, "13:05"))
            try poster("fair", "Море в конверте", "Ярмарка печатной графики", on: weekend(12, near: 14),
                       at: "11:00", venue: "Мастерская «Третий оттиск»", with: "ira", saved: (7, "20:43"))
            purchase("cards", "Печать открыток", "900 ₽", on: try weekend(12, near: 22, sunday: true),
                     at: "16:30", shop: "Третий оттиск", contact: "studio", detail: "15 штук, два цвета")
        }

        mutating func thisWeek() throws {
            let route = "Владивосток → Уссурийск"
            let departure = "20:10"
            let travelDay = clock.day(today)
            let station = Place(name: "Ж/д вокзал Владивостока")
            events += [
                EventSpec(id: "ussuriysk", title: "\(route) с Лёшей", start: travelDay + "T" + departure,
                          minutes: 135, place: station, notes: "Лёша ждёт у входа под часами.", contactIDs: ["lesha"]),
                EventSpec(id: "pick-up", title: "К Лене за паспарту", start: try day(3) + "T14:10",
                          minutes: 30, place: Place(name: "Багетная мастерская"), contactIDs: ["lena"]),
                EventSpec(id: "proof", title: "С Ирой выбрать снимки для обложки", start: try day(5) + "T18:30",
                          minutes: 90, place: Place(name: "У Иры на кухне"),
                          notes: "Маяк или скалы с Русского?", contactIDs: ["ira"]),
            ]
            media += [
                MediaSpec(id: "earlier", template: .timetable, capturedAt: try day(-5) + "T12:25",
                          place: station, title: route, detail: "2 места", value: "18:40",
                          displayDate: travelDay, eventID: "ussuriysk", contactID: "lesha"),
                MediaSpec(id: "current", template: .timetable, capturedAt: try day(-1) + "T23:05",
                          place: station, title: route, detail: "Новое время", value: departure,
                          displayDate: travelDay, eventID: "ussuriysk", contactID: "lesha"),
            ]
            tasks += [
                ReminderSpec(id: "buy", title: "Купить билеты в Уссурийск", due: try day(-5) + "T14:00",
                             completedAt: try day(-5) + "T12:29", contactID: "lesha",
                             eventID: "ussuriysk", mediaID: "earlier"),
                ReminderSpec(id: "send", title: "Скинуть Лёше новые билеты", due: travelDay + "T17:00",
                             contactID: "lesha", eventID: "ussuriysk", mediaID: "current"),
                ReminderSpec(id: "meter", title: "Передать Вере Петровне показания", due: try day(-3),
                             completedAt: try day(-3) + "T09:17", contactID: "vera"),
                ReminderSpec(id: "slides", title: "Оцифровать папины слайды", contactID: "dad"),
                ReminderSpec(id: "returns", title: "Забрать насос из гаража", contactID: "valera"),
                ReminderSpec(id: "swim-pass", title: "Уточнить у Антона про абонемент", due: try day(2),
                             contactID: "coach"),
                ReminderSpec(id: "passe-partout", title: "Взять с собой оттиск для Лены",
                             due: try day(3) + "T09:00", contactID: "lena", eventID: "pick-up"),
                ReminderSpec(id: "crop", title: "Попробовать квадратный кадр со скалами",
                             due: try day(4) + "T19:30", contactID: "ira", eventID: "proof", mediaID: "cliffs"),
                ReminderSpec(id: "mum-post", title: "Маме оставить открытку с маяком", contactID: "mum",
                             mediaID: "lighthouse"),
            ]
        }
    }
}
