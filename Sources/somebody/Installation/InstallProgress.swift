import Synchronization

/// The boot task and media renderer run in parallel and share one terminal line.
final class InstallProgress: Sendable {
  private let start = ContinuousClock.now
  private let state = Mutex(Status())

  struct Status {
    var phase = ""
    var media: String?
    var prompt: String?

    func line(elapsed: Int) -> String {
      let detail = media.map { " · \($0)" } ?? ""
      return "\(elapsed)s · \(phase)\(detail)"
    }

    mutating func observe(_ snapshot: Snapshot) {
      prompt = snapshot.isWaitingForPermission ? snapshot.message : nil
      if prompt != nil {
        phase = "Checking iOS access…"
        return
      }

      let confirmed = snapshot.stores.values.reduce(0) { $0 + $1.confirmed }
      let expected = snapshot.stores.values.reduce(0) { $0 + $1.expected }
      let active = snapshot.stores.values.contains { report in
        [.checking, .writing, .verifying].contains(report.status)
      }
      let step = active ? snapshot.message : "Checking records"
      phase = "\(step) · \(confirmed)/\(expected) verified"
    }
  }

  func show(_ phase: String) {
    state.withLock { status in
      status.phase = phase
      status.prompt = nil
      display(status)
    }
  }

  func media(prepared: Int, total: Int) {
    state.withLock { status in
      status.media = prepared < total ? "\(prepared)/\(total) media files prepared" : nil
    }
  }

  func waitForMedia() {
    state.withLock { status in
      guard status.media != nil else { return }
      status.phase = "Preparing media…"
      display(status)
    }
  }

  func observe(_ snapshot: Snapshot) {
    state.withLock { status in
      status.observe(snapshot)
      display(status)
    }
  }

  /// An automatic Photos attempt can outlive the prompt that started it.
  func updatePrompt(_ prompt: String, phase: String, instruction: String? = nil) -> Bool {
    state.withLock { status in
      guard status.prompt == prompt else { return false }

      status.phase = phase
      if let instruction {
        Console.log(instruction)
      }
      display(status)
      return true
    }
  }

  func refresh() async {
    while !Task.isCancelled {
      do {
        try await Task.sleep(for: Console.updateInterval)
      } catch {
        return
      }
      state.withLock { status in
        display(status)
      }
    }
  }
}

// MARK: - Output

extension InstallProgress {
  private func display(_ status: Status) {
    guard !status.phase.isEmpty else { return }
    let elapsed = Int(start.duration(to: .now).seconds)
    Console.updateStatus(status.line(elapsed: elapsed))
  }
}
