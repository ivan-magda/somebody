import AVFoundation
import CoreLocation
import Photos
import Synchronization

enum PhotosStore {
  /// The caller persists an empty pending entry *before* this nonthrowing
  /// Photos block. Even a failed placeholder checkpoint must not allow replay.
  static func write(
    _ plan: Plan,
    in folder: URL,
    beforeCommit: @escaping @Sendable (SavedRecords) throws -> Void
  ) async throws -> SavedRecords {
    let savedRecords = Mutex(SavedRecords())
    let zone = TimeZone(identifier: plan.timeZone)

    try await PHPhotoLibrary.shared().performChanges {
      var saved = SavedRecords()
      for item in plan.media {
        let request = makeRequest(for: item, in: folder, zone: zone)
        saved.ids[item.id] = request.placeholderForCreatedAsset?.localIdentifier
      }
      savedRecords.withLock { $0 = saved }
      // If this optional checkpoint fails, the caller still persists IDs
      // on completion. A crash in between leaves the empty pending entry.
      try? beforeCommit(saved)
    }
    return savedRecords.withLock { $0 }
  }

  /// Return the differences for every record that does not match the profile.
  static func verify(_ media: [Media], saved: SavedRecords) async throws -> [String: [String]] {
    guard !saved.ids.isEmpty else { return [:] }

    let assets = fetchAssets(withIdentifiers: Array(saved.ids.values))
    var differences: [String: [String]] = [:]
    for item in media {
      guard let identifier = saved.ids[item.id], let asset = assets[identifier] else {
        differences[item.id] = ["missing or unavailable"]
        continue
      }

      let changes = await changes(to: asset, from: item)
      if !changes.isEmpty {
        differences[item.id] = changes
      }
    }
    return differences
  }
}

// MARK: - Records

extension PhotosStore {
  private static func makeRequest(
    for item: Media,
    in folder: URL,
    zone: TimeZone?
  ) -> PHAssetCreationRequest {
    let request = PHAssetCreationRequest.forAsset()
    let options = PHAssetResourceCreationOptions()
    options.originalFilename = item.filename
    // This file belongs to the disposable handoff, never the catalog.
    options.shouldMoveFile = true
    request.addResource(
      with: item.isVideo ? .video : .photo,
      fileURL: folder.appendingPathComponent(item.filename),
      options: options
    )

    request.creationDate = item.capturedAt
    request.isFavorite = item.favorite
    if #available(iOS 27.3, *) {
      request.timeZone = zone
    }
    if let latitude = item.place?.latitude, let longitude = item.place?.longitude {
      request.location = CLLocation(
        coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
        altitude: 0,
        horizontalAccuracy: 5,
        verticalAccuracy: -1,
        timestamp: item.capturedAt
      )
    }
    return request
  }

  private static func fetchAssets(withIdentifiers identifiers: [String]) -> [String: PHAsset] {
    let results = PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: nil)
    var assets: [String: PHAsset] = [:]
    for index in 0..<results.count {
      let asset = results.object(at: index)
      assets[asset.localIdentifier] = asset
    }
    return assets
  }
}

// MARK: - Verification

extension PhotosStore {
  private static func changes(to asset: PHAsset, from item: Media) async -> [String] {
    guard asset.mediaType == (item.isVideo ? .video : .image) else {
      return ["media type changed"]
    }

    var changes: [String] = []
    if asset.hasAdjustments {
      changes.append("content edited")
    }
    if asset.pixelWidth == 0 || asset.pixelHeight == 0 {
      changes.append("invalid dimensions")
    }
    changes += changedFields([
      "capturedAt": asset.creationDate == item.capturedAt,
      "favorite": asset.isFavorite == item.favorite,
      "location": isSameLocation(asset.location, item.place),
    ])
    .map { "\($0) changed" }

    if item.isVideo {
      do {
        try await checkPlayback(of: asset)
      } catch {
        changes.append("video playback: \(error.localizedDescription)")
      }
    }
    return changes
  }

  private static func isSameLocation(_ location: CLLocation?, _ place: Place?) -> Bool {
    guard let latitude = place?.latitude, let longitude = place?.longitude else {
      return location == nil
    }
    guard let coordinate = location?.coordinate else { return false }

    // Allow coordinate quantization up to about one metre, never a missing location.
    let tolerance = 0.00001
    return abs(coordinate.latitude - latitude) < tolerance
      && abs(coordinate.longitude - longitude) < tolerance
  }

  /// Decode every frame. A damaged movie can still look like a valid asset.
  private static func checkPlayback(of asset: PHAsset) async throws {
    let movie = AVURLAsset(url: try await localMovie(of: asset))
    guard asset.duration > 0, try await movie.load(.isPlayable),
      let track = try await movie.loadTracks(withMediaType: .video).first
    else {
      throw Problem("missing or unplayable video track")
    }

    let reader = try AVAssetReader(asset: movie)
    let output = AVAssetReaderTrackOutput(
      track: track,
      outputSettings: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
      ]
    )
    output.alwaysCopiesSampleData = false
    guard reader.canAdd(output) else { throw Problem("cannot decode video") }
    let provider = reader.outputProvider(for: output)
    try reader.start()

    var frameCount = 0
    while try await provider.next() != nil {
      frameCount += 1
    }
    guard reader.status == .completed, frameCount > 1 else {
      throw reader.error ?? Problem("incomplete movie")
    }
  }

  private static func localMovie(of asset: PHAsset) async throws -> URL {
    let options = PHVideoRequestOptions()
    options.isNetworkAccessAllowed = false
    options.deliveryMode = .highQualityFormat

    return try await withCheckedThrowingContinuation { continuation in
      PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { movie, _, info in
        if let url = (movie as? AVURLAsset)?.url, url.isFileURL {
          continuation.resume(returning: url)
        } else {
          let error = info?[PHImageErrorKey] as? Error
          continuation.resume(throwing: error ?? Problem("no local movie"))
        }
      }
    }
  }
}
