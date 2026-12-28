import Foundation
import Testing

@testable import somebody

struct ReceiptTests {
  @Test func mismatchedReceiptCannotAuthorizeWrites() {
    // given
    let current = InstallationBinding(udid: UUID(), token: UUID(), digest: "abc")
    let clone = InstallationBinding(udid: UUID(), token: current.token, digest: current.digest)
    let receipt = Receipt(binding: current)

    // then
    #expect(throws: Problem.self) { try receipt.checked(clone) }
  }
}
