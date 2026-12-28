import CoreGraphics
import Foundation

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
