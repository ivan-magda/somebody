import Foundation

/// The output of a running process, kept in temporary files.
///
/// Files keep a verbose bootstatus or a large device inventory
/// from blocking on the capacity of a pipe.
struct CapturedOutput {
  let standardOutput: FileHandle
  let standardError: FileHandle

  private let folder: URL

  init() throws {
    folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(
      at: folder,
      withIntermediateDirectories: false,
      attributes: [.posixPermissions: 0o700]
    )
    do {
      standardOutput = try Self.makeFile(named: "stdout", in: folder)
      standardError = try Self.makeFile(named: "stderr", in: folder)
    } catch {
      try? FileManager.default.removeItem(at: folder)
      throw error
    }
  }

  func remove() {
    try? standardOutput.close()
    try? standardError.close()
    try? FileManager.default.removeItem(at: folder)
  }

  /// Return everything written so far, without the surrounding whitespace.
  static func text(of file: FileHandle) throws -> String {
    try file.seek(toOffset: 0)
    let data = try file.readToEnd() ?? Data()
    // Diagnostics can contain broken UTF-8. Replace those bytes and keep the rest.
    // swiftlint:disable:next optional_data_string_conversion
    return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private static func makeFile(named name: String, in folder: URL) throws -> FileHandle {
    let url = folder.appendingPathComponent(name)
    try Data().write(to: url)
    return try FileHandle(forUpdating: url)
  }
}
