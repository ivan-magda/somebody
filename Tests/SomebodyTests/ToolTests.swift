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
    defer { output.remove() }
    let bytes = Data("  Ошибка ".utf8) + Data([0xFF]) + Data(" here\n".utf8)
    try output.standardError.write(contentsOf: bytes)

    // when
    let message = try CapturedOutput.text(of: output.standardError)

    // then
    #expect(message == "Ошибка � here")
  }
}
