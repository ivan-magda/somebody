import Contacts
import UIKit

enum ContactsStore {
    static func write(_ people: [Person], beforeCommit: (Saved) throws -> Void) throws -> Saved {
        let request = CNSaveRequest()
        var contacts: [String: CNMutableContact] = [:]
        for person in people {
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
            if person.avatar == true { contact.imageData = avatar(person) }
            request.add(contact, toContainerWithIdentifier: nil)
            contacts[person.id] = contact
        }
        func saved() -> Saved { Saved(ids: contacts.mapValues(\.identifier)) }
        try beforeCommit(saved())
        try CNContactStore().execute(request)
        return saved()
    }

    static func verify(_ people: [Person], saved: Saved) throws -> [String: [String]] {
        guard !saved.ids.isEmpty else { return [:] }
        let keys = [
            CNContactGivenNameKey, CNContactFamilyNameKey, CNContactNicknameKey, CNContactOrganizationNameKey,
            CNContactPhoneNumbersKey, CNContactEmailAddressesKey, CNContactImageDataKey,
        ] as [CNKeyDescriptor]
        let request = CNContactFetchRequest(keysToFetch: keys)
        request.unifyResults = false
        request.predicate = CNContact.predicateForContacts(withIdentifiers: Array(saved.ids.values))
        var fetched: [String: CNContact] = [:]
        try CNContactStore().enumerateContacts(with: request) { contact, _ in
            fetched[contact.identifier] = contact
        }
        var differences: [String: [String]] = [:]
        for person in people {
            let id = person.id
            guard let identifier = saved.ids[id], let contact = fetched[identifier] else {
                differences[id] = ["missing or unavailable"]
                continue
            }
            func check(_ matches: Bool, _ field: String) {
                if !matches { differences[id, default: []].append("\(field) changed") }
            }
            check(contact.givenName == person.givenName ?? "", "givenName")
            check(contact.familyName == person.familyName ?? "", "familyName")
            check(contact.nickname == person.nickname ?? "", "nickname")
            check(contact.organizationName == person.organization ?? "", "organization")
            check(contact.phoneNumbers.map(\.value.stringValue) == person.phones ?? [], "phones")
            check(contact.emailAddresses.map { $0.value as String } == person.emails ?? [], "emails")
            check(contact.imageData == (person.avatar == true ? avatar(person) : nil), "avatar")
        }
        return differences
    }

    private static func avatar(_ person: Person) -> Data {
        let letters = [person.givenName, person.familyName, person.nickname, person.organization]
            .compactMap { $0?.first }.prefix(2)
        let label = (letters.isEmpty ? "•" : String(letters).uppercased()) as NSString
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 256, height: 256), format: format).pngData { context in
            let hue = CGFloat(person.id.utf8.reduce(0) { $0 + Int($1) } % 360) / 360
            UIColor(hue: hue, saturation: 0.56, brightness: 0.65, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 256, height: 256))
            let style: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 94, weight: .medium), .foregroundColor: UIColor.white,
            ]
            let size = label.size(withAttributes: style)
            label.draw(at: CGPoint(x: (256 - size.width) / 2, y: (256 - size.height) / 2), withAttributes: style)
        }
    }
}
