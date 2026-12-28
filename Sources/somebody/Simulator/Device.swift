import Foundation

struct Device: Codable, Equatable {
  let udid: UUID
  var name: String
  let runtime: String
  let iOS: String

  var id: String { udid.uuidString }
  var label: String { "\(name) (\(id))" }
}
