import Foundation

extension MediaRenderer {
  /// Write every media file of a plan and return their total size.
  static func stage(_ plan: Plan, in folder: URL) async throws -> Int {
    var totalBytes = 0
    var catalog = Resources.Catalog()
    var originals: [String: URL] = [:]
    for (index, item) in plan.media.enumerated() {
      try Task.checkCancellation()
      if shouldReportProgress(before: item, at: index) {
        Console.updateStatus("Preparing media · \(plan.media.count - index) remaining")
      }

      let url = folder.appendingPathComponent(item.filename)
      if let asset = item.asset {
        // The catalog checks an original once. Its next copies come from the first one.
        let original =
          try originals[asset] ?? catalog.asset(named: asset, field: item.id + ".asset")
        try FileManager.default.copyItem(at: original, to: url)
        originals[asset] = url
      } else {
        try await render(item, in: plan, to: url)
      }

      guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 0 else {
        throw Problem(item.id, "missing or empty media file")
      }
      totalBytes += size
      guard totalBytes <= Planner.maxMediaBytes else {
        throw Problem(item.id, "rendered media exceeds 512 MiB")
      }
    }
    return totalBytes
  }

  /// Rendering a clip takes much longer than an image or a copy.
  private static func shouldReportProgress(before item: Media, at index: Int) -> Bool {
    let isRenderedClip = item.isVideo && item.asset == nil
    return index.isMultiple(of: isRenderedClip ? 5 : 100)
  }
}
