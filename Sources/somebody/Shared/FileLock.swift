import Darwin
import Foundation

/// Keep the inode in place. Another process may already have opened this file.
final class FileLock {
    private let descriptor: Int32

    init(at url: URL) throws {
        let handle = open(url.path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard handle >= 0 else { throw Problem("Cannot open lock: \(String(cString: strerror(errno)))") }
        guard flock(handle, LOCK_EX | LOCK_NB) == 0 else {
            close(handle)
            throw Problem("An installation is already running for this profile. Wait for it to finish.")
        }
        descriptor = handle
    }

    deinit { close(descriptor) }
}
