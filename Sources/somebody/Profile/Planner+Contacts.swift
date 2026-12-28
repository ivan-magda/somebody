import Foundation

extension Planner {
  /// Contacts written out in the profile come first, then the generated groups.
  mutating func expandContacts() throws -> [Person] {
    var contacts = profile.contacts ?? []
    try checkRange(contacts.count, 0...500, "contacts")
    for (index, contact) in contacts.enumerated() {
      let field = "contacts[\(index)]"
      try register(contact.id, field + ".id")
      try checkContact(contact, field: field)
    }

    var names = NameGenerator(locale: profile.locale, seed: profile.seed)
    var usedNames = Set(contacts.map { ($0.givenName ?? "") + " " + ($0.familyName ?? "") })
    for (index, group) in (profile.contactGroups ?? []).enumerated() {
      try checkGroup(group, existingContacts: contacts.count, field: "contactGroups[\(index)]")

      for number in 1...group.count {
        contacts.append(
          Person(
            member: number,
            of: group,
            position: contacts.count + 1,
            name: names.next(excluding: &usedNames),
            phonePrefix: names.phonePrefix
          )
        )
      }
    }
    return contacts
  }
}

extension Person {
  /// The position among all contacts keeps generated phones and emails unique.
  fileprivate init(
    member number: Int,
    of group: ContactGroup,
    position: Int,
    name: NameGenerator.Name,
    phonePrefix: String
  ) {
    let phones = (0..<group.phoneCount).map { index in
      phonePrefix + String(format: "%07d", position * 10 + index)
    }
    self.init(
      id: "\(group.id).\(number)",
      givenName: name.given,
      familyName: name.family,
      organization: group.organization,
      phones: phones,
      emails: group.email == true ? ["contact\(position)@example.com"] : nil,
      avatar: group.avatar
    )
  }
}

// MARK: - Validation

extension Planner {
  private func checkContact(_ contact: Person, field: String) throws {
    let names = [
      ("givenName", contact.givenName),
      ("familyName", contact.familyName),
      ("nickname", contact.nickname),
      ("organization", contact.organization),
    ]
    let phones = contact.phones ?? []
    let emails = contact.emails ?? []

    let hasName = names.contains { $0.1 != nil }
    guard hasName || !phones.isEmpty || !emails.isEmpty else {
      throw Problem(field, "provide a name, organization, phone or email")
    }

    for (property, value) in names {
      try checkText(value, "\(field).\(property)")
    }
    for (property, values) in [("phones", phones), ("emails", emails)] {
      try checkRange(values.count, 0...5, "\(field).\(property)")
      for (index, value) in values.enumerated() {
        try checkText(value, "\(field).\(property)[\(index)]")
      }
    }
  }

  private mutating func checkGroup(
    _ group: ContactGroup,
    existingContacts: Int,
    field: String
  ) throws {
    try register(group.id, field + ".id")
    // Check the group alone first, so that a huge count cannot overflow the total.
    try checkRange(group.count, 1...500, field + ".count")
    try checkRange(existingContacts + group.count, 1...500, field + " (total contacts)")
    try checkRange(group.phoneCount, 0...3, field + ".phonesPerContact")
    try checkText(group.organization, field + ".organization")
  }
}

extension ContactGroup {
  fileprivate var phoneCount: Int { phonesPerContact ?? 1 }
}
