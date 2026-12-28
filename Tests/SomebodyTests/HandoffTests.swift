import Foundation
import Testing

@testable import somebody

struct HandoffTests {
  private let plan = Plan(
    id: "one",
    name: "One",
    kind: .dataset,
    anchor: "2026-09-08",
    timeZone: "UTC",
    locale: "en",
    seed: 1,
    contacts: [Person(id: "lou", givenName: "Lou")],
    events: [],
    reminders: [],
    media: []
  )

  @Test(arguments: [(nil, 480), ("bad", 480), ("0", 1), ("71", 71), ("3601", 3600)])
  func permissionLimitTravelsWithTheRequest(setting: String?, expectedSeconds: Int) throws {
    // given
    let binding = InstallationBinding(udid: UUID(), token: UUID(), digest: "abc")
    let request = Request(binding: binding, plan: plan, permissionTimeout: setting)

    // when
    let decoded = try JSON.decode(Request.self, from: JSON.encode(request))

    // then
    #expect(decoded.permissionSeconds == expectedSeconds)
  }

  @Test func accessMustReturnDuringTheCurrentRequest() throws {
    // given
    let files = FileManager.default
    let handoff = Handoff(documents: files.temporaryDirectory, run: UUID())
    try files.createDirectory(at: handoff.folder, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: handoff.folder) }
    try Data().write(to: handoff.request)

    // then
    #expect(throws: Problem.self) { try handoff.requireActive(before: nil, store: .photos) }

    // when
    let requestLock = try FileLock(at: handoff.request)
    defer { requestLock.unlock() }

    // then
    #expect(throws: Never.self) { try handoff.requireActive(before: nil, store: .photos) }
    #expect(throws: Never.self) {
      try handoff.requireActive(before: .now + .seconds(10), store: .contacts)
    }
    #expect(throws: Problem.self) { try handoff.requireActive(before: .now, store: .reminders) }

    // when
    try files.removeItem(at: handoff.request)

    // then
    #expect(throws: Problem.self) { try handoff.requireActive(before: nil, store: .photos) }
  }

  @Test func cleanupIsScopedToAbandonedStagingDirectories() throws {
    // given
    let files = FileManager.default
    let home = temporaryURL()
    try files.createDirectory(at: home, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: home) }
    let first = Handoff(documents: home, run: UUID())
    let second = Handoff(documents: home, run: UUID())
    let unrelated = home.appendingPathComponent(UUID().uuidString)
    try Data("untouched".utf8).write(to: unrelated)
    try Data("receipt".utf8).write(to: first.receipt)

    // when
    try first.prepareFolder()
    try Data("movie".utf8).write(to: first.folder.appendingPathComponent("left.mov"))
    try second.prepareFolder()

    // then
    #expect(!files.fileExists(atPath: first.folder.path))
    #expect(files.fileExists(atPath: second.folder.path))
    #expect(try Data(contentsOf: first.receipt) == Data("receipt".utf8))
    #expect(try Data(contentsOf: unrelated) == Data("untouched".utf8))
  }

  @Test func stagedMediaMovesIntoOnlyTheNewRequest() throws {
    // given
    let files = FileManager.default
    let home = temporaryURL()
    let staging = home.appending(path: "prepared")
    try files.createDirectory(at: staging, withIntermediateDirectories: true)
    defer { try? files.removeItem(at: home) }
    let photo = Data("fixture".utf8)
    try photo.write(to: staging.appending(path: "photo.jpg"))
    let handoff = Handoff(documents: home, run: UUID())

    // when
    try handoff.prepareFolder(movingFrom: staging)

    // then
    #expect(!files.fileExists(atPath: staging.path))
    #expect(try Data(contentsOf: handoff.folder.appending(path: "photo.jpg")) == photo)
  }
}
