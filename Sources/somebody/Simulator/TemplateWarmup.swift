/// First boot can start another wave of downloads well after bootstatus finishes.
enum TemplateWarmup {
  static func wait(dataPath: String, timeout: Duration = .seconds(300)) async throws {
    let usageArguments = [
      "-sk",
      "\(dataPath)/private/var/MobileAsset",
      "\(dataPath)/Library/Caches/com.apple.nsurlsessiond/Downloads",
    ]

    let start = ContinuousClock.now
    let deadline = start + timeout
    var nextUpdate = start
    var activity = Activity()

    while ContinuousClock.now < deadline {
      if ContinuousClock.now >= nextUpdate {
        let elapsed = Int(start.duration(to: .now).seconds)
        Console.updateStatus(
          "Preparing template · waiting for iOS downloads (\(elapsed)s)…"
        )
        nextUpdate = .now + Console.updateInterval
      }

      let usage = try? await Tool.run("/usr/bin/du", usageArguments, timeout: 5)
      try Task.checkCancellation()

      if activity.isReady(after: start.duration(to: .now), usage: usage) {
        return
      }

      try await Task.sleep(until: min(deadline, .now + .seconds(5)))
    }

    throw Problem(
      """
      Could not confirm that template downloads settled. \
      Retry --clone to continue preparing this template or use --new.
      """
    )
  }
}

// MARK: - Download activity

extension TemplateWarmup {
  struct Activity {
    private static let minimumWarmup = Duration.seconds(120)
    private static let quietPeriod = Duration.seconds(60)
    private static let allowedDriftKiB = 1024

    private var baseline: (assetsKiB: Int, elapsed: Duration)?

    /// A missing sample or an active download breaks the quiet period.
    mutating func isReady(after elapsed: Duration, usage: String?) -> Bool {
      guard let sample = Self.directorySizes(from: usage), sample.downloadsKiB == 0 else {
        baseline = nil
        return false
      }

      // Compare with the start of the quiet period so small changes accumulate.
      guard let baseline,
        abs(sample.assetsKiB - baseline.assetsKiB) <= Self.allowedDriftKiB
      else {
        baseline = (sample.assetsKiB, elapsed)
        return false
      }

      let quietTime = elapsed - baseline.elapsed
      return elapsed >= Self.minimumWarmup && quietTime >= Self.quietPeriod
    }
  }
}

// MARK: - Disk usage

extension TemplateWarmup.Activity {
  private static func directorySizes(
    from output: String?
  ) -> (assetsKiB: Int, downloadsKiB: Int)? {
    let sizes = output?.split(separator: "\n").compactMap { line in
      Int(line.prefix(while: \.isNumber))
    }
    guard let sizes, sizes.count == 2, sizes[0] > 0 else {
      return nil
    }

    return (assetsKiB: sizes[0], downloadsKiB: sizes[1])
  }
}
