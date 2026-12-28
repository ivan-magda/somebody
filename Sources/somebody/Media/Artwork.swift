import CoreGraphics
import Foundation

/// Everything a template needs to draw one media record.
/// The same record always gives the same pixels.
struct Artwork {
  let media: Media

  /// The local capture time in the profile zone.
  let date: String
  let time: String
  let utcOffset: String
  let month: Int

  let isRussian: Bool

  /// Picks colors and shapes, so that nearby records look different.
  let variant: Int

  var hoursAndMinutes: String { String(time.prefix("HH:mm".count)) }

  init(_ media: Media, plan: Plan) throws {
    self.media = media
    isRussian = plan.locale.hasPrefix("ru")
    variant = Self.variant(for: media.id, seed: plan.seed)

    let clock = try ProfileClock(plan.timeZone)
    let localTime = clock.local(media.capturedAt)
    date = String(localTime.prefix("YYYY-MM-DD".count))
    time = String(localTime.suffix("HH:mm:ss".count))
    month = clock.calendar.component(.month, from: media.capturedAt)
    utcOffset = Self.formattedOffset(
      seconds: clock.calendar.timeZone.secondsFromGMT(for: media.capturedAt)
    )
  }

  /// Use the same bitmap memory layout for JPEGs and AVFoundation's BGRA buffers.
  func canvas(
    width: Int,
    height: Int,
    data: UnsafeMutableRawPointer? = nil,
    stride: Int = 0
  ) throws -> CGContext {
    let bitmapInfo =
      CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
    guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(
        data: data,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: stride,
        space: colorSpace,
        bitmapInfo: bitmapInfo
      )
    else {
      throw Problem("Could not allocate \(width) × \(height) bitmap.")
    }
    return context
  }

  /// Swift's hashValue is salted per process. Variation must survive a replay.
  private static func variant(for id: String, seed: Int) -> Int {
    let hash = id.utf8.reduce(UInt64(truncatingIfNeeded: seed)) { hash, byte in
      (hash ^ UInt64(byte)) &* 1_099_511_628_211
    }
    return Int(hash % 997)
  }

  private static func formattedOffset(seconds: Int) -> String {
    let sign = seconds < 0 ? "-" : "+"
    let minutes = abs(seconds) / 60
    return sign + String(format: "%02d:%02d", minutes / 60, minutes % 60)
  }
}
