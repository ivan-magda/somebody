import Foundation

extension Planner {
  func checkID(_ id: String, _ field: String) throws {
    guard id.wholeMatch(of: /[a-z][a-z0-9-]{0,47}/) != nil else {
      throw Problem(field, "use 1–48 lowercase letters, digits or hyphens starting with a letter")
    }
  }

  func checkText(_ text: String?, _ field: String, limit: Int = 200) throws {
    guard let text else { return }

    let isBlank = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    let hasControlCharacters = text.unicodeScalars.contains {
      $0.properties.generalCategory == .control
    }
    guard !isBlank, !hasControlCharacters, text.unicodeScalars.count <= limit else {
      throw Problem(field, "expected 1–\(limit) printable characters")
    }
  }

  func checkRange(_ value: Int, _ range: ClosedRange<Int>, _ field: String) throws {
    guard range.contains(value) else {
      throw Problem(field, "expected \(range.lowerBound)…\(range.upperBound), got \(value)")
    }
  }

  func checkReference(_ id: String?, in knownIDs: Set<String>, _ field: String) throws {
    if let id, !knownIDs.contains(id) {
      throw Problem(field, "unknown ID '\(id)'")
    }
  }

  func checkPlace(_ place: Place?, _ field: String) throws {
    guard let place else { return }
    try checkText(place.name, field + ".name")

    switch (place.latitude, place.longitude) {
    case (nil, nil):
      return
    case (let latitude?, let longitude?)
    where (-90...90).contains(latitude) && (-180...180).contains(longitude):
      return
    default:
      throw Problem(field, "provide both latitude (−90…90) and longitude (−180…180), or neither")
    }
  }
}
