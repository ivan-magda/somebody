import Foundation
import Testing
@testable import somebody

struct ToolTests {
    @Test func separateStandardOutputAndDiagnostics() async throws {
        let output = try await Tool.run("/bin/sh", ["-c", "echo warning >&2; echo result"])
        #expect(output == "result")
    }

    @Test func largeOutputDoesNotBlock() async throws {
        let input = URL(fileURLWithPath: #filePath)
        let files = Array(repeating: input.path, count: 128)
        let output = try await Tool.run("/bin/cat", files, timeout: 10)
        #expect(output.utf8.count > 65_536)
    }

    @Test func stopsAStalledCommand() async throws {
        let error = try await #require(throws: Problem.self) {
            try await Tool.run("/bin/sleep", ["30"], timeout: 1)
        }
        #expect(error.message.contains("timed out"))
    }
}
