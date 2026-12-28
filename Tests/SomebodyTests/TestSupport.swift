import Foundation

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
