import Darwin
import Foundation

/// A tool can write more than a pipe holds, or leave a descendant with the
/// stream open. Use a private file that disappears when its handles close.
struct CapturedOutput {
  let writer: FileHandle
  private let reader: FileHandle

  init() throws {
    let files = FileManager.default
    let url = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let descriptor = open(url.path, O_CREAT | O_EXCL | O_WRONLY | O_CLOEXEC, 0o600)
    guard descriptor >= 0 else {
      throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }

    writer = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    defer { try? files.removeItem(at: url) }
    reader = try FileHandle(forReadingFrom: url)
  }

  /// Snapshot the bytes already written without moving the writer's offset.
  func text() throws -> String {
    let length = try reader.seekToEnd()
    try reader.seek(toOffset: 0)
    let data = try reader.read(upToCount: Int(length)) ?? Data()

    let text = String(validating: data, as: UTF8.self) ?? data.withUnsafeBytes(Self.repairedText)
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
  }
}

// MARK: - Diagnostics

extension CapturedOutput {
  /// A malformed byte in a tool's diagnostic must not hide the rest of the message.
  private static func repairedText(_ data: UnsafeRawBufferPointer) -> String {
    var bytes = data.makeIterator()
    var decoder = UTF8()
    var text = ""
    text.reserveCapacity(data.count)

    while true {
      switch decoder.decode(&bytes) {
      case .scalarValue(let scalar):
        text.unicodeScalars.append(scalar)
      case .error:
        text.unicodeScalars.append("\u{FFFD}")
      case .emptyInput:
        return text
      }
    }
  }
}
