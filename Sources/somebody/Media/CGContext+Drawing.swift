import CoreGraphics
import CoreText

extension CGColor {
  /// An sRGB color written as 0xRRGGBB.
  static func hex(_ value: Int, alpha: CGFloat = 1) -> CGColor {
    CGColor(
      srgbRed: CGFloat(value >> 16) / 255,
      green: CGFloat(value >> 8 & 255) / 255,
      blue: CGFloat(value & 255) / 255,
      alpha: alpha
    )
  }
}

/// Drawing with the origin in the bottom left corner. Colors are 0xRRGGBB.
extension CGContext {
  func fillRect(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat, color: Int) {
    setFillColor(.hex(color))
    fill(CGRect(x: x, y: y, width: width, height: height))
  }

  func fillCircle(x: CGFloat, y: CGFloat, radius: CGFloat, color: Int) {
    let diameter = radius * 2
    setFillColor(.hex(color))
    fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: diameter, height: diameter))
  }

  /// Draw one line of text on a baseline, shrinking it to fit the width.
  func drawText(
    _ text: String?,
    at origin: CGPoint,
    width: CGFloat,
    size: CGFloat,
    color: Int,
    font: String = "HelveticaNeue-Bold",
    alignedRight: Bool = false
  ) {
    guard let text, !text.isEmpty else { return }

    let attributes: [CFString: Any] = [
      kCTFontAttributeName: CTFontCreateWithName(font as CFString, size, nil),
      kCTForegroundColorAttributeName: CGColor.hex(color),
    ]
    let line = CTLineCreateWithAttributedString(
      CFAttributedStringCreate(nil, text as CFString, attributes as CFDictionary)
    )
    let lineWidth = CTLineGetTypographicBounds(line, nil, nil, nil)
    guard lineWidth > 0 else { return }

    let scale = min(1, width / lineWidth)
    let left = alignedRight ? origin.x + width - lineWidth * scale : origin.x
    saveGState()
    translateBy(x: left, y: origin.y)
    scaleBy(x: scale, y: scale)
    textPosition = .zero
    CTLineDraw(line, self)
    restoreGState()
  }
}
