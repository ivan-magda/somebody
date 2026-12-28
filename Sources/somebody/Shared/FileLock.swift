import Darwin
import Foundation

/// An advisory lock held for as long as the object lives.
///
/// Keep the inode in place. Another process may already have opened this file.
final class FileLock {
  private let descriptor: Int32

  init(at url: URL) throws {
    let descriptor = open(url.path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, 0o600)
    guard descriptor >= 0 else {
      throw Problem("Cannot open lock: \(String(cString: strerror(errno)))")
    }

    guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
      close(descriptor)
      throw Problem("An installation is already running for this profile. Wait for it to finish.")
    }

    self.descriptor = descriptor
  }

  /// A killed host releases the advisory lock even if its request file remains.
  static func isHeld(at url: URL) -> Bool {
    let descriptor = open(url.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW)
    guard descriptor >= 0 else { return false }
    defer { close(descriptor) }

    return flock(descriptor, LOCK_SH | LOCK_NB) != 0 && errno == EWOULDBLOCK
  }

  deinit {
    close(descriptor)
  }
}
