import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum MediaRenderer {
    static func render(_ media: Media, in plan: Plan, to url: URL) async throws {
        let artwork = try Artwork(media, plan: plan)
        switch media.template {
        case .bundled:
            throw Problem("Bundled media must be copied from the catalog.")
        case .clip:
            try await artwork.writeMovie(to: url)
        case .date:
            try artwork.writeJPEG(to: url, width: 1200, height: 960) {
                artwork.landscape($0, progress: 0)
            }
        case .poster:
            try artwork.writeJPEG(to: url, width: 1120, height: 1400, draw: artwork.poster)
        case .receipt:
            try artwork.writeJPEG(to: url, width: 960, height: 1200, draw: artwork.receipt)
        case .timetable:
            try artwork.writeJPEG(to: url, width: 1200, height: 1200, draw: artwork.timetable)
        }
    }
}

struct Artwork {
    let media: Media
    let date: String
    let time: String
    let offset: String
    let month: Int
    let russian: Bool
    let variant: Int

    init(_ media: Media, plan: Plan) throws {
        let clock = try ProfileClock(plan.timeZone)
        self.media = media
        russian = plan.locale.hasPrefix("ru")
        month = clock.calendar.component(.month, from: media.capturedAt)
        let local = clock.local(media.capturedAt)
        date = String(local.prefix(10))
        time = String(local.suffix(8))
        let seconds = clock.calendar.timeZone.secondsFromGMT(for: media.capturedAt)
        offset = (seconds < 0 ? "-" : "+") + String(format: "%02d:%02d", abs(seconds) / 3600, abs(seconds) % 3600 / 60)

        // Swift's hashValue is salted per process. Variation must survive a replay.
        let seed = media.id.utf8.reduce(UInt64(truncatingIfNeeded: plan.seed)) {
            ($0 ^ UInt64($1)) &* 1_099_511_628_211
        }
        variant = Int(seed % 997)
    }

    /// Use the same bitmap memory layout for JPEGs and AVFoundation's BGRA buffers.
    func canvas(width: Int, height: Int, data: UnsafeMutableRawPointer? = nil, stride: Int = 0) throws -> CGContext {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: stride,
                space: space, bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
            )
        else { throw Problem("Could not allocate \(width) × \(height) bitmap.") }
        return context
    }

    func writeJPEG(to url: URL, width: Int, height: Int, draw: (CGContext) -> Void) throws {
        let context = try canvas(width: width, height: height)
        draw(context)
        guard let image = context.makeImage(),
            let file = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw Problem("Could not create \(url.lastPathComponent).") }
        let local = date.replacingOccurrences(of: "-", with: ":") + " " + time
        var metadata: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.82,
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: local,
                kCGImagePropertyExifOffsetTimeOriginal: offset,
            ],
        ]
        if let lat = media.place?.latitude, let lon = media.place?.longitude {
            metadata[kCGImagePropertyGPSDictionary] = [
                kCGImagePropertyGPSLatitude: abs(lat),
                kCGImagePropertyGPSLatitudeRef: lat < 0 ? "S" : "N",
                kCGImagePropertyGPSLongitude: abs(lon),
                kCGImagePropertyGPSLongitudeRef: lon < 0 ? "W" : "E",
            ]
        }
        CGImageDestinationAddImage(file, image, metadata as CFDictionary)
        guard CGImageDestinationFinalize(file) else {
            throw Problem("Could not finish writing \(url.lastPathComponent).")
        }
    }
}
