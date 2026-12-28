import AVFoundation
import Testing

@testable import somebody

@Test(arguments: ["cat.mov", "bears.mov", "train.mov"])
func bundledVideosHaveExportableColors(_ name: String) async throws {
  // given
  var catalog = Resources.Catalog()
  let asset = AVURLAsset(url: try catalog.asset(named: name, field: "asset"))
  let tracks = try await asset.loadTracks(withMediaType: .video)
  let track = try #require(tracks.first)
  let descriptions = try await track.load(.formatDescriptions)
  let format = try #require(descriptions.first)

  // when
  // VideoCompress forwards this property to AVAssetWriter. Nonstandard
  // matrices can play in Photos but trigger an exception on export.
  let matrix = CMFormatDescriptionGetExtension(
    format,
    extensionKey: kCMFormatDescriptionExtension_YCbCrMatrix
  )

  // then
  #expect(matrix as? String == AVVideoYCbCrMatrix_ITU_R_709_2)
}
