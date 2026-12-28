import Foundation
import Testing

@testable import somebody

struct FileLockTests {
  @Test func lockCannotBeTakenUntilReleased() throws {
    // given
    let url = temporaryURL()
    defer { try? FileManager.default.removeItem(at: url) }
    let lock = try FileLock(at: url)

    // then
    #expect(FileLock.isHeld(at: url))
    #expect(throws: Problem.self) { try FileLock(at: url) }

    // when
    lock.unlock()

    // then
    #expect(!FileLock.isHeld(at: url))
    #expect(throws: Never.self) { try FileLock(at: url) }
  }
}
