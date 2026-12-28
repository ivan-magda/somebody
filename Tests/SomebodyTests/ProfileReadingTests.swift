import Foundation
import Testing

@testable import somebody

struct ProfileReadingTests {
  @Test(arguments: [
    (
      #""nickname":null"#,
      "profile.contacts[0].nickname: unknown or null field, omit unused properties"
    ),
    (
      #""unexpected":{"nested":42},"id":"a","#,
      "profile.contacts[0].unexpected: unknown or null field, omit unused properties"
    ),
    (
      #""\u0069d":"a""#,
      "profile: duplicate JSON property, use each key only once"
    ),
  ])
  func nestedPropertyErrorsKeepTheirPriority(property: String, message: String) throws {
    // given
    let data = Data(
      """
      {
        "version":1, "generator":1, "kind":"dataset", "id":"test", "locale":"en",
        "timeZone":"UTC", "anchor":"2026-01-01", "seed":1,
        "contacts":[{"id":"a","givenName":"A",\(property)}]
      }
      """.utf8
    )

    // when
    let error = try #require(throws: Problem.self) {
      try Profile.decode(data)
    }

    // then
    #expect(error.message == message)
  }
}
