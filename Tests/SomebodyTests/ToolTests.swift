import Foundation
import Testing

@testable import somebody

extension ProcessTests.ToolTests {
  @Test func capturesLargeStandardOutputWithoutDiagnostics() async throws {
    // given
    // Write more than a pipe can hold before the process exits.
    let byteCount = 512 * 1024
    let script = #"echo warning >&2; printf '%0*d\n' "$1" 0"#
    let arguments = ["-c", script, "test", String(byteCount)]

    // when
    let output = try await Tool.run("/bin/sh", arguments, timeout: 10)

    // then
    // Report truncation without printing the entire payload on failure.
    try #require(output.utf8.count == byteCount)
    #expect(output == String(repeating: "0", count: byteCount))
  }

  @Test func stopsAStalledCommand() async throws {
    // when
    let error = try await #require(throws: Problem.self) {
      try await Tool.run("/bin/sleep", ["30"], timeout: 1)
    }

    // then
    #expect(error.message.contains("timed out"))
  }

  @Test func discardedOutputKeepsRepairedAndTruncatedDiagnostics() async throws {
    // given
    // Octal 377 emits a single invalid UTF-8 byte between two valid words.
    let script = #"echo ignored; printf '  Ошибка \377 here %s\n' "$1" >&2; exit 9"#
    let detail = String(repeating: "Я", count: 1_501)
    let arguments = ["-c", script, "test", detail]

    // when
    let error = try await #require(throws: Problem.self) {
      try await Tool.run("/bin/sh", arguments, captureOutput: false)
    }

    // then
    let diagnostic = "Ошибка � here " + detail
    #expect(error.message == "-c \(script): " + diagnostic.prefix(1_500))
  }

  @Test func cancellingAfterLaunchInterruptsTheWait() async throws {
    // given
    let marker = temporaryURL()
    defer { try? FileManager.default.removeItem(at: marker) }
    let arguments = ["-c", #"echo ready > "$1"; exec /bin/sleep 30"#, "test", marker.path]
    let command = Task {
      try await Tool.run("/bin/sh", arguments, timeout: 5)
    }
    defer { command.cancel() }

    let deadline = ContinuousClock.now + .seconds(3)
    while !FileManager.default.fileExists(atPath: marker.path), ContinuousClock.now < deadline {
      try await Task.sleep(for: .milliseconds(10))
    }
    try #require(FileManager.default.fileExists(atPath: marker.path))

    // when
    command.cancel()

    // then
    await #expect(throws: CancellationError.self) {
      try await command.value
    }
  }
}
