import Foundation

/// Progress on standard error. Results go to standard output.
///
/// A person at a terminal sees a single live status line.
/// Pipes and agents get plain lines.
enum Console {
  static let isInteractive =
    isatty(STDERR_FILENO) == 1
    && ProcessInfo.processInfo.environment["TERM"] != "dumb"
    && !CommandLine.arguments.contains("--json")

  /// How often to repeat that a slow step is still running.
  static let updateInterval = Duration.seconds(isInteractive ? 1 : 30)

  private static let clearLine = "\r\u{1B}[2K"

  /// Print a line that stays on the screen.
  static func log(_ message: String) {
    write((isInteractive ? clearLine : "") + message + "\n")
  }

  /// Replace the live status line.
  static func updateStatus(_ message: String) {
    guard isInteractive else {
      log(message)
      return
    }
    write(clearLine + message.prefix(max(1, terminalWidth - 1)))
  }

  static func clearStatus() {
    if isInteractive {
      write(clearLine)
    }
  }

  private static var terminalWidth: Int {
    var size = winsize()
    let isKnown = ioctl(STDERR_FILENO, TIOCGWINSZ, &size) == 0 && size.ws_col > 0
    return isKnown ? Int(size.ws_col) : 80
  }

  private static func write(_ text: String) {
    FileHandle.standardError.write(Data(text.utf8))
  }
}
