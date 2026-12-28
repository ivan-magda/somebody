import Foundation

/// The only place that maps a built-in command name to its generator.
enum BuiltInProfile: String, CaseIterable, Sendable {
  case vanya

  func generate(on date: Date) throws -> Profile {
    switch self {
    case .vanya:
      try Vanya.profile(on: date)
    }
  }
}

enum ProfileSource: Equatable, Sendable {
  case builtIn(BuiltInProfile)
  case file(URL)

  init(_ argument: String) {
    if let profile = BuiltInProfile(rawValue: argument) {
      self = .builtIn(profile)
    } else {
      self = .file(URL(fileURLWithPath: argument).standardizedFileURL)
    }
  }

  var fileURL: URL? {
    guard case .file(let url) = self else {
      return nil
    }
    return url
  }

  var builtIn: BuiltInProfile? {
    guard case .builtIn(let profile) = self else {
      return nil
    }
    return profile
  }
}
