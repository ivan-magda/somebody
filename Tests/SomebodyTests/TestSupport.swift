import Foundation
import Testing

@testable import somebody

// On macOS, immediately reacquiring a file lock can fail during a concurrent
// process launch. Keep those operations apart without serializing other suites.
@Suite(.serialized)
struct ProcessTests {
  struct FileLockTests {}
  struct HandoffTests {}
  struct RegistryTests {}
  struct ToolTests {}
}

let singleContactPlan = Plan(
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

/// One of the example profiles that ship with the agent skill.
func referenceProfile(_ name: String) -> URL {
  URL(filePath: #filePath)
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .appending(path: "skills/somebody/references/\(name).json")
}

/// A path that nothing else uses. The caller creates and removes it.
func temporaryURL() -> URL {
  FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
}

func instant(_ text: String) throws -> Date {
  try Date(text, strategy: .iso8601)
}
