import Foundation

enum InstallMode {
  /// Create the profile's own iPhone, or recheck it if it exists.
  case primary
  /// Create one more iPhone and leave the primary alone.
  case copy
  /// Replace a primary that no longer exists.
  case recreate
}

extension InstallMode {
  func replacesMissingPrimary(for source: ProfileSource) -> Bool {
    switch self {
    case .primary:
      return source.builtIn != nil
    case .copy:
      return false
    case .recreate:
      return true
    }
  }
}
