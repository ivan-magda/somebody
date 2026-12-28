import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

extension Artwork {
  func writeJPEG(to url: URL, width: Int, height: Int, draw: (CGContext) -> Void) throws {
    let context = try canvas(width: width, height: height)
    draw(context)

    guard let image = context.makeImage(),
      let destination = CGImageDestinationCreateWithURL(
        url as CFURL,
        UTType.jpeg.identifier as CFString,
        1,
        nil
      )
    else {
      throw Problem("Could not create \(url.lastPathComponent).")
    }

    CGImageDestinationAddImage(destination, image, imageProperties as CFDictionary)
    guard CGImageDestinationFinalize(destination) else {
      throw Problem("Could not finish writing \(url.lastPathComponent).")
    }
  }

  private var imageProperties: [CFString: Any] {
    let exifDate = date.replacingOccurrences(of: "-", with: ":")
    var properties: [CFString: Any] = [
      kCGImageDestinationLossyCompressionQuality: 0.82,
      kCGImagePropertyExifDictionary: [
        kCGImagePropertyExifDateTimeOriginal: "\(exifDate) \(time)",
        kCGImagePropertyExifOffsetTimeOriginal: utcOffset,
      ],
    ]

    if let latitude = media.place?.latitude, let longitude = media.place?.longitude {
      properties[kCGImagePropertyGPSDictionary] = [
        kCGImagePropertyGPSLatitude: abs(latitude),
        kCGImagePropertyGPSLatitudeRef: latitude < 0 ? "S" : "N",
        kCGImagePropertyGPSLongitude: abs(longitude),
        kCGImagePropertyGPSLongitudeRef: longitude < 0 ? "W" : "E",
      ]
    }
    return properties
  }
}
