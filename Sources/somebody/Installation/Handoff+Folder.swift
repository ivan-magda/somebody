import Foundation

extension Handoff {
  /// Normal completion uses defer. On a hard kill the next run reclaims
  /// abandoned inputs only in this verified helper container.
  func prepareFolder(movingFrom staging: URL? = nil) throws {
    let helperLock = try FileLock(at: lock)
    defer { helperLock.unlock() }

    let files = FileManager.default
    for name in try files.contentsOfDirectory(atPath: documents.path) where isRunFolder(name) {
      try files.removeItem(at: documents.appendingPathComponent(name))
    }

    if let staging {
      try files.moveItem(at: staging, to: folder)
    } else {
      try files.createDirectory(at: folder, withIntermediateDirectories: false)
    }
  }

  private func isRunFolder(_ name: String) -> Bool {
    name.hasPrefix(Self.folderPrefix)
      && UUID(uuidString: String(name.dropFirst(Self.folderPrefix.count))) != nil
  }
}
