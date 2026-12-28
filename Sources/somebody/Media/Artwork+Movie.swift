import AVFoundation
import Foundation

/// A three-second clip of the moving landscape.
private enum MovieFormat {
  static let width = 1920
  static let height = 1080
  static let framesPerSecond: Int32 = 24
  static let frameCount = Int(framesPerSecond) * 3

  static var outputSettings: [String: Any] {
    [
      AVVideoCodecKey: AVVideoCodecType.h264,
      AVVideoWidthKey: width,
      AVVideoHeightKey: height,
      AVVideoColorPropertiesKey: [
        AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
        AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
      ],
      AVVideoCompressionPropertiesKey: [
        AVVideoAverageBitRateKey: 8_000_000,
        AVVideoMaxKeyFrameIntervalKey: framesPerSecond,
      ],
    ]
  }

  static func time(ofFrame frame: Int) -> CMTime {
    CMTime(value: CMTimeValue(frame), timescale: framesPerSecond)
  }
}

extension Artwork {
  func writeMovie(to url: URL) async throws {
    let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: MovieFormat.outputSettings)
    guard writer.canAdd(input) else { throw Problem("Cannot encode H.264 video.") }
    writer.metadata = movieMetadata

    let receiver = writer.inputPixelBufferReceiver(
      for: input,
      pixelBufferAttributes: CVPixelBufferCreationAttributes(
        pixelFormatType: .init(rawValue: kCVPixelFormatType_32BGRA),
        size: .init(width: MovieFormat.width, height: MovieFormat.height),
        compatibility: .cgBitmapContext
      )
    )
    try writer.start()
    defer {
      if writer.status == .writing {
        writer.cancelWriting()
      }
    }
    writer.startSession(atSourceTime: .zero)
    guard let pool = receiver.pixelBufferPool else { throw Problem("Missing video buffer pool.") }

    for frame in 0..<MovieFormat.frameCount {
      try Task.checkCancellation()
      var buffer = try pool.makeMutablePixelBuffer()
      try draw(frame: frame, into: &buffer)
      try await receiver.append(
        CVReadOnlyPixelBuffer(buffer),
        with: MovieFormat.time(ofFrame: frame)
      )
    }

    receiver.finish()
    writer.endSession(atSourceTime: MovieFormat.time(ofFrame: MovieFormat.frameCount))
    await writer.finishWriting()
    guard writer.status == .completed else {
      throw writer.error ?? Problem("Could not finish video.")
    }
  }

  private func draw(frame: Int, into buffer: inout CVMutablePixelBuffer) throws {
    try buffer.accessUnsafeMutableRawPlaneBytes { planes in
      guard let plane = planes.first, let pixels = plane.bytes.baseAddress else {
        throw Problem("Missing video frame data.")
      }

      let context = try canvas(
        width: MovieFormat.width,
        height: MovieFormat.height,
        data: pixels,
        stride: plane.properties.bytesPerRow
      )
      landscape(context, progress: CGFloat(frame) / CGFloat(MovieFormat.frameCount))
    }
  }

  private var movieMetadata: [AVMetadataItem] {
    let compactOffset = utcOffset.replacingOccurrences(of: ":", with: "")
    var items = [
      metadataItem(.quickTimeMetadataCreationDate, value: "\(date)T\(time)\(compactOffset)")
    ]
    if let latitude = media.place?.latitude, let longitude = media.place?.longitude {
      let coordinates = String(format: "%+010.6f%+011.6f/", latitude, longitude)
      items.append(metadataItem(.quickTimeMetadataLocationISO6709, value: coordinates))
    }
    return items
  }

  private func metadataItem(
    _ identifier: AVMetadataIdentifier,
    value: String
  ) -> AVMetadataItem {
    let item = AVMutableMetadataItem()
    item.identifier = identifier
    item.dataType = kCMMetadataBaseDataType_UTF8 as String
    item.value = value as NSString
    return item
  }
}
