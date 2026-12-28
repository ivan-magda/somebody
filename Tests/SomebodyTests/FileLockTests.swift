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

extension FileLockTests {
  @Test func releasingLastOwnerUnlocksFile() throws {
    // given
    let url = temporaryURL()
    defer { try? FileManager.default.removeItem(at: url) }
    var owner: FileLock? = try FileLock(at: url)
    try #require(owner != nil && FileLock.isHeld(at: url))

    // when
    owner = nil

    // then
    #expect(!FileLock.isHeld(at: url))
    #expect(throws: Never.self) { try FileLock(at: url) }
  }
}
