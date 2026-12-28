import Foundation

extension Task {
  /// Keep the CLI alive while the operation handles cancellation and cleans up.
  func interruptibleResult() async -> Result<Success, Failure> {
    let signalSources = [SIGINT, SIGTERM].map { number in
      signal(number, SIG_IGN)
      let source = DispatchSource.makeSignalSource(signal: number, queue: .global())
      source.setEventHandler { self.cancel() }
      source.resume()
      return source
    }
    defer {
      for source in signalSources { source.cancel() }
    }
    return await result
  }
}
