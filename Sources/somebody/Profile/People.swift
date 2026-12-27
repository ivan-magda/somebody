import Foundation

extension Planner {
    mutating func people() throws -> [Person] {
        var people = profile.contacts ?? []
        try within(people.count, 0...500, "contacts")
        for (index, person) in people.enumerated() {
            let prefix = "contacts[\(index)]."
            try register(person.id, prefix + "id")
            let fields = [
                ("givenName", person.givenName), ("familyName", person.familyName),
                ("nickname", person.nickname), ("organization", person.organization),
            ]
            let phones = person.phones ?? []
            let emails = person.emails ?? []
            guard fields.contains(where: { $0.1 != nil }) || !phones.isEmpty || !emails.isEmpty else {
                throw Problem("contacts[\(index)]", "provide a name, organization, phone or email")
            }
            for (field, value) in fields { try text(value, prefix + field) }
            for (field, values) in [("phones", phones), ("emails", emails)] {
                try within(values.count, 0...5, prefix + field)
                for (itemIndex, value) in values.enumerated() { try text(value, prefix + "\(field)[\(itemIndex)]") }
            }
        }

        var generator = NameGenerator(locale: profile.locale, seed: profile.seed)
        var existing = Set(people.map { ($0.givenName ?? "") + " " + ($0.familyName ?? "") })
        for (groupIndex, group) in (profile.contactGroups ?? []).enumerated() {
            let field = "contactGroups[\(groupIndex)]"
            try register(group.id, field + ".id")
            try within(group.count, 1...500, field + ".count")
            try within(people.count + group.count, 1...500, field + " (total contacts)")
            try within(group.phonesPerContact ?? 1, 0...3, field + ".phonesPerContact")
            try text(group.organization, field + ".organization")
            for number in 1...group.count {
                var name = generator.next()
                while !existing.insert(name.given + " " + name.family).inserted {
                    name = generator.next()
                }
                let index = people.count + 1
                let phones = (0..<(group.phonesPerContact ?? 1)).map {
                    generator.prefix + String(format: "%07d", index * 10 + $0)
                }
                people.append(Person(
                    id: "\(group.id).\(number)", givenName: name.given, familyName: name.family,
                    organization: group.organization, phones: phones,
                    emails: group.email == true ? ["contact\(index)@example.com"] : nil, avatar: group.avatar
                ))
            }
        }
        return people
    }
}

/// Step through a permutation of 540 names. There are more possible names
/// than the total contacts limit, including manually requested duplicates.
private struct NameGenerator {
    let prefix: String
    private let given: [Substring]
    private let family: [Substring]
    private let gendered: Bool
    private var index: Int

    init(locale: String, seed: Int) {
        gendered = locale.hasPrefix("ru")
        index = seed % 540
        if gendered {
            prefix = "+7000"
            given = """
                Артём Никита Владислав Денис Андрей Дмитрий Павел Иван Максим Роман Олег Константин Юрий Илья Сергей \
                Мария Ирина Екатерина Александра Алина Ксения Нина Вера Елена Ольга Светлана Наталья Анна Соня Юлия
                """.split(separator: " ")
            family = "Орлов Петров Иванов Ветров Крылов Андреев Никитин Лебедев Новиков Павлов Фомин Савин Мельников Лукин Титов Михайлов Егоров Соколов".split(separator: " ")
        } else if locale.hasPrefix("ja") {
            prefix = "+81000"
            given = "蓮 陽翔 湊 悠真 陽太 樹 大翔 颯太 朝陽 翔太 颯 陸 蒼 大和 結翔 陽葵 凛 詩 紬 結菜 杏 澪 芽依 美月 葵 凪 咲良 結衣 ひかり 花".split(separator: " ")
            family = "佐藤 鈴木 高橋 田中 伊藤 渡辺 山本 中村 小林 加藤 吉田 山田 佐々木 山口 松本 井上 木村 林".split(separator: " ")
        } else {
            prefix = "+1555"
            given = "Noah Ren Luca Grace Alex Jordan Sam Jamie Max Miles Lily Amara Liam Theo Eva Ben Mira Iris Finn Mo Ruby Jae Mina Leo Kai Remy Nina Ava Joy Rosa".split(separator: " ")
            family = "Chen Patel Brown MacLeod Silva Hassan Lee Martin Kim Rivera Hall Davis Tan Miller Wilson Carter Garcia Singh".split(separator: " ")
        }
    }

    mutating func next() -> (given: String, family: String) {
        defer { index = (index + 37) % (given.count * family.count) }
        let first = index % given.count
        let last = index / given.count
        return (String(given[first]), String(family[last]) + (gendered && first >= 15 ? "а" : ""))
    }
}
