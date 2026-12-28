import Foundation
import Testing

@testable import somebody

struct ToolTests {
  @Test func separateStandardOutputAndDiagnostics() async throws {
    // when
    let output = try await Tool.run("/bin/sh", ["-c", "echo warning >&2; echo result"])

    // then
    #expect(output == "result")
  }

  @Test func largeOutputDoesNotBlock() async throws {
    // given
    let pipeCapacity = 65_536
    let files = Array(repeating: #filePath, count: 128)

    // when
    let output = try await Tool.run("/bin/cat", files, timeout: 10)

    // then
    #expect(output.utf8.count > pipeCapacity)
  }

  @Test func stopsAStalledCommand() async throws {
    // when
    let error = try await #require(throws: Problem.self) {
      try await Tool.run("/bin/sleep", ["30"], timeout: 1)
    }

    // then
    #expect(error.message.contains("timed out"))
  }
}

extension ToolTests {
  @Test func malformedUTF8PreservesSurroundingDiagnostic() throws {
    // given
    let output = try CapturedOutput()
    let bytes = Data("  Ошибка ".utf8) + Data([0xFF]) + Data(" here\n".utf8)
    try output.writer.write(contentsOf: bytes)

    // when
    let message = try output.text()

    // then
    #expect(message == "Ошибка � here")
  }
}

extension ToolTests {
  @Test func ignoringVerboseOutputPreservesDiagnostics() async throws {
    // given
    let script = #"echo ignored; printf '%s' "$1" >&2; exit 9"#
    let message = String(repeating: "Я", count: 1_501)
    let arguments = ["-c", script, "test", message]

    // when
    let error = try await #require(throws: Problem.self) {
      try await Tool.run("/bin/sh", arguments, captureOutput: false)
    }

    // then
    #expect(error.message == "-c \(script): " + message.prefix(1_500))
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
