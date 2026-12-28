import Foundation

/// Step through a permutation of 540 names. There are more possible names
/// than the total contacts limit, including manually requested duplicates.
struct NameGenerator {
  typealias Name = (given: String, family: String)

  let phonePrefix: String

  private let given: [Substring]
  private let family: [Substring]
  private let hasGenderedFamilyNames: Bool
  private var index: Int

  init(locale: String, seed: Int) {
    hasGenderedFamilyNames = locale.hasPrefix("ru")
    index = seed % 540

    if hasGenderedFamilyNames {
      phonePrefix = "+7000"
      given = """
        Артём Никита Владислав Денис Андрей Дмитрий Павел Иван Максим Роман Олег Константин Юрий Илья Сергей \
        Мария Ирина Екатерина Александра Алина Ксения Нина Вера Елена Ольга Светлана Наталья Анна Соня Юлия
        """.split(separator: " ")
      family =
        """
        Орлов Петров Иванов Ветров Крылов Андреев Никитин Лебедев Новиков \
        Павлов Фомин Савин Мельников Лукин Титов Михайлов Егоров Соколов
        """.split(separator: " ")
    } else if locale.hasPrefix("ja") {
      phonePrefix = "+81000"
      given = """
        蓮 陽翔 湊 悠真 陽太 樹 大翔 颯太 朝陽 翔太 颯 陸 蒼 大和 結翔 \
        陽葵 凛 詩 紬 結菜 杏 澪 芽依 美月 葵 凪 咲良 結衣 ひかり 花
        """.split(separator: " ")
      family = "佐藤 鈴木 高橋 田中 伊藤 渡辺 山本 中村 小林 加藤 吉田 山田 佐々木 山口 松本 井上 木村 林".split(separator: " ")
    } else {
      phonePrefix = "+1555"
      given =
        """
        Noah Ren Luca Grace Alex Jordan Sam Jamie Max Miles Lily Amara Liam Theo Eva \
        Ben Mira Iris Finn Mo Ruby Jae Mina Leo Kai Remy Nina Ava Joy Rosa
        """.split(separator: " ")
      family =
        """
        Chen Patel Brown MacLeod Silva Hassan Lee Martin Kim \
        Rivera Hall Davis Tan Miller Wilson Carter Garcia Singh
        """.split(separator: " ")
    }
  }

  /// Skip the names that are already taken, and take the one returned.
  mutating func next(excluding usedNames: inout Set<String>) -> Name {
    var name = next()
    while !usedNames.insert(name.given + " " + name.family).inserted {
      name = next()
    }
    return name
  }

  private mutating func next() -> Name {
    let givenIndex = index % given.count
    let familyIndex = index / given.count
    index = (index + 37) % (given.count * family.count)

    // The second half of the Russian given names is feminine.
    let isFeminine = hasGenderedFamilyNames && givenIndex >= 15
    return (
      given: String(given[givenIndex]),
      family: family[familyIndex] + (isFeminine ? "а" : "")
    )
  }
}
