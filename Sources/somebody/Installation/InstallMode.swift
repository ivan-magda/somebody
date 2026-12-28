import Foundation

enum InstallMode {
  /// Create the profile's own iPhone, or recheck it if it exists.
  case primary
  /// Create one more iPhone and leave the primary alone.
  case copy
  /// Replace a primary that no longer exists.
  case recreate
}
