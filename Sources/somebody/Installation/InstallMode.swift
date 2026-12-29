enum DeviceSource {
  case fresh
  case clone
}

enum InstallMode: Equatable {
  /// Create the profile's own iPhone, or recheck it if it exists.
  case primary
  /// Create one more iPhone and leave the primary alone.
  case copy(DeviceSource)
  /// Replace a primary that no longer exists.
  case recreate
}

extension InstallMode {
  var isCopy: Bool {
    if case .copy = self {
      return true
    }
    return false
  }

  var usesClone: Bool {
    self == .copy(.clone)
  }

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
