import Foundation

/// An error whose message is ready to show to the user.
struct Problem: LocalizedError, Equatable {
  let message: String

  init(_ message: String) {
    self.message = message
  }

  init(_ field: String, _ reason: String) {
    self.init("\(field): \(reason)")
  }

  var errorDescription: String? { message }
}
