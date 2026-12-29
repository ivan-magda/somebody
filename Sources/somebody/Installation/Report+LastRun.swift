import Foundation

extension Report {
  /// Replace any prior success before the helper runs. A killed Mac may never publish a result.
  mutating func saveCheck(_ handoff: Handoff, isCopy: Bool, finished: Bool) {
    let record = LastRun(
      runID: handoff.run,
      profileName: summary.name,
      isCopy: isCopy,
      outcome: finished ? status : nil,
      reports: finished ? stores : [:]
    )

    do {
      try JSON.write(record, to: LastRun.file(in: handoff.documents))
    } catch {
      let warning = "Could not update the last check on this iPhone. Use the result on your Mac."
      if !warnings.contains(warning) {
        warnings.append(warning)
      }
    }
  }
}
