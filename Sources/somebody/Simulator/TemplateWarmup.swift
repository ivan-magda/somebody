/// First boot can start another wave of downloads well after bootstatus finishes.
enum TemplateWarmup {
  static func wait(dataPath: String, timeout: Duration = .seconds(300)) async throws {
    let paths = [
      dataPath + "/private/var/MobileAsset",
      dataPath + "/Library/Caches/com.apple.nsurlsessiond/Downloads",
    ]
    let start = ContinuousClock.now
    let deadline = start + timeout
    var nextUpdate = start
    var activity = Activity()

    while ContinuousClock.now < deadline {
      let elapsed = start.duration(to: .now)
      if ContinuousClock.now >= nextUpdate {
        Console.updateStatus(
          "Preparing template · waiting for iOS downloads (\(Int(elapsed.seconds))s)…"
        )
        nextUpdate = .now + Console.updateInterval
      }

      let usage = try? await Tool.run("/usr/bin/du", ["-sk"] + paths, timeout: 5)
      try Task.checkCancellation()
      if activity.isReady(after: start.duration(to: .now), usage: usage) {
        return
      }

      try await Task.sleep(until: min(deadline, .now + .seconds(5)))
    }

    throw Problem(
      "Could not confirm that template downloads settled. "
        + "Retry --clone to continue preparing this template or use --new."
    )
  }
}

// MARK: - Download activity

extension TemplateWarmup {
  struct Activity {
    private var baseline: (size: Int, elapsed: Duration)?

    /// These directories are a heuristic. Missing observations break the quiet period.
    mutating func isReady(after elapsed: Duration, usage: String?) -> Bool {
      let sizes = usage?.split(separator: "\n").compactMap { line in
        Int(line.prefix(while: \.isNumber))
      }
      guard let sizes, sizes.count == 2, sizes[0] > 0, sizes[1] == 0 else {
        baseline = nil
        return false
      }

      // Allow 1 MiB of metadata churn over the whole quiet period.
      let assets = sizes[0]
      guard let baseline, abs(assets - baseline.size) <= 1024 else {
        self.baseline = (assets, elapsed)
        return false
      }

      return elapsed >= .seconds(120) && elapsed - baseline.elapsed >= .seconds(60)
    }
  }
}
