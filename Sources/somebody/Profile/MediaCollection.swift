import Foundation

/// Collects expanded media and stops as soon as a profile exceeds its limits.
struct MediaCollection {
  private static let maxVideos = 48
  private static let maxImages = 600
  private static let estimatedVideoBytes = 3_500_000
  private static let estimatedImageBytes = 350_000

  private(set) var records: [Media] = []
  private(set) var estimatedBytes = 0

  private var videoCount = 0
  private var catalog = Resources.Catalog()
  private var assetSizes: [String: Int] = [:]

  mutating func add(_ media: Media, field: String) throws {
    if media.isVideo {
      videoCount += 1
    }
    let imageCount = records.count + 1 - videoCount
    guard videoCount <= Self.maxVideos else {
      throw Problem(field, "limit is 48 videos")
    }
    guard imageCount <= Self.maxImages else {
      throw Problem(field, "limit is 600 images")
    }

    estimatedBytes += try size(of: media, field: field)
    guard estimatedBytes <= Planner.maxMediaBytes else {
      throw Problem(field, "estimated media exceeds 512 MiB")
    }

    records.append(media)
  }

  private mutating func size(of media: Media, field: String) throws -> Int {
    guard let asset = media.asset else {
      return media.isVideo ? Self.estimatedVideoBytes : Self.estimatedImageBytes
    }
    if let knownSize = assetSizes[asset] {
      return knownSize
    }

    let url = try catalog.asset(named: asset, field: field + ".asset")
    let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
    assetSizes[asset] = size
    return size
  }
}
