import Contacts
import UIKit

enum ContactsStore {
  static func write(
    _ people: [Person],
    beforeCommit: (SavedRecords) throws -> Void
  ) throws -> SavedRecords {
    let request = CNSaveRequest()
    var contacts: [String: CNMutableContact] = [:]
    for person in people {
      let contact = makeContact(for: person)
      request.add(contact, toContainerWithIdentifier: nil)
      contacts[person.id] = contact
    }

    try beforeCommit(SavedRecords(ids: contacts.mapValues(\.identifier)))
    try CNContactStore().execute(request)
    return SavedRecords(ids: contacts.mapValues(\.identifier))
  }

  /// Return the differences for every person that does not match the profile.
  static func verify(_ people: [Person], saved: SavedRecords) throws -> [String: [String]] {
    guard !saved.ids.isEmpty else { return [:] }

    let contacts = try fetchContacts(withIdentifiers: Array(saved.ids.values))
    var differences: [String: [String]] = [:]
    for person in people {
      guard let identifier = saved.ids[person.id], let contact = contacts[identifier] else {
        differences[person.id] = ["missing or unavailable"]
        continue
      }

      let changes = changes(to: contact, from: person)
      if !changes.isEmpty { differences[person.id] = changes }
    }
    return differences
  }
}

// MARK: - Records

extension ContactsStore {
  private static func makeContact(for person: Person) -> CNMutableContact {
    let contact = CNMutableContact()
    contact.givenName = person.givenName ?? ""
    contact.familyName = person.familyName ?? ""
    contact.nickname = person.nickname ?? ""
    contact.organizationName = person.organization ?? ""
    contact.phoneNumbers = (person.phones ?? []).map {
      CNLabeledValue(label: CNLabelPhoneNumberMobile, value: CNPhoneNumber(stringValue: $0))
    }
    contact.emailAddresses = (person.emails ?? []).map {
      CNLabeledValue(label: CNLabelHome, value: $0 as NSString)
    }
    if let avatar = avatar(for: person) {
      contact.imageData = avatar
    }
    return contact
  }

  private static func fetchContacts(
    withIdentifiers identifiers: [String]
  ) throws -> [String: CNContact] {
    let keys = [
      CNContactGivenNameKey,
      CNContactFamilyNameKey,
      CNContactNicknameKey,
      CNContactOrganizationNameKey,
      CNContactPhoneNumbersKey,
      CNContactEmailAddressesKey,
      CNContactImageDataKey,
    ]
    let request = CNContactFetchRequest(keysToFetch: keys as [CNKeyDescriptor])
    request.unifyResults = false
    request.predicate = CNContact.predicateForContacts(withIdentifiers: identifiers)

    var contacts: [String: CNContact] = [:]
    try CNContactStore().enumerateContacts(with: request) { contact, _ in
      contacts[contact.identifier] = contact
    }
    return contacts
  }

  private static func changes(to contact: CNContact, from person: Person) -> [String] {
    let phones = contact.phoneNumbers.map(\.value.stringValue)
    let emails = contact.emailAddresses.map { $0.value as String }
    let checks = [
      ("givenName", contact.givenName == person.givenName ?? ""),
      ("familyName", contact.familyName == person.familyName ?? ""),
      ("nickname", contact.nickname == person.nickname ?? ""),
      ("organization", contact.organizationName == person.organization ?? ""),
      ("phones", phones == person.phones ?? []),
      ("emails", emails == person.emails ?? []),
      ("avatar", contact.imageData == avatar(for: person)),
    ]
    return checks.compactMap { field, matches in
      matches ? nil : "\(field) changed"
    }
  }
}

// MARK: - Avatar

extension ContactsStore {
  /// Initials on a color that depends only on the person's ID.
  private static func avatar(for person: Person) -> Data? {
    guard person.avatar == true else { return nil }

    let side: CGFloat = 256
    let bounds = CGRect(x: 0, y: 0, width: side, height: side)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1

    let renderer = UIGraphicsImageRenderer(size: bounds.size, format: format)
    return renderer.pngData { context in
      avatarColor(for: person).setFill()
      context.fill(bounds)

      let attributes: [NSAttributedString.Key: Any] = [
        .font: UIFont.systemFont(ofSize: 94, weight: .medium),
        .foregroundColor: UIColor.white,
      ]
      let initials = initials(of: person) as NSString
      let textSize = initials.size(withAttributes: attributes)
      let origin = CGPoint(x: (side - textSize.width) / 2, y: (side - textSize.height) / 2)
      initials.draw(at: origin, withAttributes: attributes)
    }
  }

  private static func avatarColor(for person: Person) -> UIColor {
    let checksum = person.id.utf8.reduce(0) { $0 + Int($1) }
    return UIColor(
      hue: CGFloat(checksum % 360) / 360,
      saturation: 0.56,
      brightness: 0.65,
      alpha: 1
    )
  }

  private static func initials(of person: Person) -> String {
    let names = [person.givenName, person.familyName, person.nickname, person.organization]
    let letters = names.compactMap { $0?.first }.prefix(2)
    return letters.isEmpty ? "•" : String(letters).uppercased()
  }
}
