import AVFoundation
import CoreLocation
import Photos
import Synchronization

enum PhotosStore {
    /// The caller persists an empty pending entry *before* this nonthrowing
    /// Photos block. Even a failed placeholder checkpoint must not allow replay.
    static func write(
        _ plan: Plan, in folder: URL, beforeCommit: @escaping @Sendable (Saved) throws -> Void
    ) async throws -> Saved {
        let checkpoint = Mutex<Saved>(Saved())
        let zone = TimeZone(identifier: plan.timeZone)
        try await PHPhotoLibrary.shared().performChanges {
            var saved = Saved()
            for spec in plan.media {
                let request = PHAssetCreationRequest.forAsset()
                let options = PHAssetResourceCreationOptions()
                // This URL belongs to the disposable handoff, never the catalog.
                options.shouldMoveFile = true
                options.originalFilename = spec.filename
                request.addResource(
                    with: spec.isVideo ? .video : .photo,
                    fileURL: folder.appendingPathComponent(spec.filename), options: options
                )
                request.creationDate = spec.capturedAt
                request.isFavorite = spec.favorite
                if #available(iOS 27.3, *) { request.timeZone = zone }
                if let lat = spec.place?.latitude, let lon = spec.place?.longitude {
                    request.location = CLLocation(
                        coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon),
                        altitude: 0, horizontalAccuracy: 5, verticalAccuracy: -1, timestamp: spec.capturedAt
                    )
                }
                saved.ids[spec.id] = request.placeholderForCreatedAsset?.localIdentifier
            }
            checkpoint.withLock { $0 = saved }
            // If this optional checkpoint fails, the caller still persists IDs
            // on completion. A crash in between leaves the empty pending entry.
            try? beforeCommit(saved)
        }
        return checkpoint.withLock { $0 }
    }

    static func verify(_ media: [Media], saved: Saved) async throws -> [String: [String]] {
        guard !saved.ids.isEmpty else { return [:] }
        let results = PHAsset.fetchAssets(withLocalIdentifiers: Array(saved.ids.values), options: nil)
        var assets: [String: PHAsset] = [:]
        for index in 0..<results.count {
            let asset = results.object(at: index)
            assets[asset.localIdentifier] = asset
        }
        var differences: [String: [String]] = [:]
        for item in media {
            let id = item.id
            guard let key = saved.ids[id], let asset = assets[key] else {
                differences[id] = ["missing or unavailable"]
                continue
            }
            if asset.mediaType != (item.isVideo ? .video : .image) {
                differences[id] = ["media type changed"]
                continue
            }
            var issues = changes(to: asset, from: item)
            if item.isVideo {
                do {
                    try await decode(asset)
                } catch {
                    issues.append("video playback: \(error.localizedDescription)")
                }
            }
            if !issues.isEmpty { differences[id] = issues }
        }
        return differences
    }

    private static func changes(to asset: PHAsset, from item: Media) -> [String] {
        var issues: [String] = []
        if asset.hasAdjustments { issues.append("content edited") }
        if asset.pixelWidth == 0 || asset.pixelHeight == 0 { issues.append("invalid dimensions") }
        if asset.creationDate != item.capturedAt { issues.append("capturedAt changed") }
        if asset.isFavorite != item.favorite { issues.append("favorite changed") }
        if !matches(asset.location, item.place) { issues.append("location changed") }
        return issues
    }

    private static func matches(_ location: CLLocation?, _ expected: Place?) -> Bool {
        guard let latitude = expected?.latitude, let longitude = expected?.longitude else {
            return location == nil
        }
        guard let point = location?.coordinate else { return false }
        // Allow coordinate quantization up to about one metre, never a missing location.
        return abs(point.latitude - latitude) < 0.00001 && abs(point.longitude - longitude) < 0.00001
    }

    private static func decode(_ asset: PHAsset) async throws {
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = false
        options.deliveryMode = .highQualityFormat
        let localURL: URL = try await withCheckedThrowingContinuation { continuation in
            PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { movie, _, info in
                if let url = (movie as? AVURLAsset)?.url, url.isFileURL {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(throwing: info?[PHImageErrorKey] as? Error ?? Problem("no local movie"))
                }
            }
        }
        let movie = AVURLAsset(url: localURL)
        guard asset.duration > 0, try await movie.load(.isPlayable),
              let track = try await movie.loadTracks(withMediaType: .video).first else {
            throw Problem("missing or unplayable video track")
        }
        let reader = try AVAssetReader(asset: movie)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw Problem("cannot decode video") }
        let provider = reader.outputProvider(for: output)
        try reader.start()
        var frames = 0
        while try await provider.next() != nil { frames += 1 }
        guard reader.status == .completed, frames > 1 else {
            throw reader.error ?? Problem("incomplete movie")
        }
    }
}
