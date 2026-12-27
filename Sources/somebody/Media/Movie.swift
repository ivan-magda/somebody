import AVFoundation
import Foundation

extension Artwork {
    private var movieMetadata: [AVMetadataItem] {
        func field(_ identifier: AVMetadataIdentifier, _ text: String) -> AVMetadataItem {
            let item = AVMutableMetadataItem()
            item.identifier = identifier
            item.dataType = kCMMetadataBaseDataType_UTF8 as String
            item.value = text as NSString
            return item
        }

        let timestamp = date + "T" + time + offset.replacingOccurrences(of: ":", with: "")
        var items = [field(.quickTimeMetadataCreationDate, timestamp)]
        if let lat = media.place?.latitude, let lon = media.place?.longitude {
            let point = String(format: "%+010.6f%+011.6f/", lat, lon)
            items.append(field(.quickTimeMetadataLocationISO6709, point))
        }
        return items
    }

    func writeMovie(to url: URL) async throws {
        let width = 1920
        let height = 1080
        let fps: Int32 = 24
        let frames = Int(fps) * 3
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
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
                    AVVideoMaxKeyFrameIntervalKey: fps,
                ],
            ]
        )
        guard writer.canAdd(input) else { throw Problem("Cannot encode H.264 video.") }
        writer.metadata = movieMetadata
        let receiver = writer.inputPixelBufferReceiver(
            for: input,
            pixelBufferAttributes: CVPixelBufferCreationAttributes(
                pixelFormatType: .init(rawValue: kCVPixelFormatType_32BGRA),
                size: .init(width: width, height: height), compatibility: .cgBitmapContext
            )
        )
        try writer.start()
        defer { if writer.status == .writing { writer.cancelWriting() } }
        writer.startSession(atSourceTime: .zero)
        guard let pool = receiver.pixelBufferPool else { throw Problem("Missing video buffer pool.") }

        for frame in 0..<frames {
            try Task.checkCancellation()
            var buffer = try pool.makeMutablePixelBuffer()
            try buffer.accessUnsafeMutableRawPlaneBytes { planes in
                guard let plane = planes.first, let pixels = plane.bytes.baseAddress else {
                    throw Problem("Missing video frame data.")
                }
                let context = try canvas(
                    width: width, height: height, data: pixels, stride: plane.properties.bytesPerRow
                )
                landscape(context, progress: CGFloat(frame) / CGFloat(frames))
            }
            let time = CMTime(value: CMTimeValue(frame), timescale: fps)
            try await receiver.append(CVReadOnlyPixelBuffer(buffer), with: time)
        }
        receiver.finish()
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(frames), timescale: fps))
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? Problem("Could not finish video.") }
    }
}
