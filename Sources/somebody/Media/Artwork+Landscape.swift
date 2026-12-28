import CoreGraphics

extension Artwork {
  /// A date stamp above a moving sun and four bands of contour lines.
  /// The phase depends on the logical record so nearby images still differ.
  func landscape(_ canvas: CGContext, progress: CGFloat) {
    let width = CGFloat(canvas.width)
    let height = CGFloat(canvas.height)
    let light = 0xFFF7DF
    let night = 0x111C39
    let phase = CGFloat(variant) * 0.37
    let rotation = progress * 2 * .pi

    canvas.fillRect(x: 0, y: 0, width: width, height: height, color: skyColor)
    canvas.fillCircle(
      x: width * (0.74 + 0.08 * cos(phase + rotation)),
      y: height * (0.425 + 0.07 * sin(phase + rotation)),
      radius: height * 0.16,
      color: 0xFFD471
    )

    for band in 0..<4 {
      let level = CGFloat(band)
      let ridge = ridge(level: level, phase: phase, rotation: rotation, in: canvas)
      canvas.addPath(ridge)
      canvas.setFillColor(.hex(night, alpha: 0.28 + 0.19 * level))
      canvas.fillPath()
      drawContourLines(below: ridge, on: canvas, color: light)
    }
    drawCaption(on: canvas, color: light)
  }

  /// The outline of one band of hills, closed below the canvas.
  private func ridge(
    level: CGFloat,
    phase: CGFloat,
    rotation: CGFloat,
    in canvas: CGContext
  ) -> CGPath {
    let width = CGFloat(canvas.width)
    let height = CGFloat(canvas.height)
    let shift = phase + level + rotation * (level + 1)

    let path = CGMutablePath()
    path.move(to: CGPoint(x: 0, y: -height))
    for x in stride(from: CGFloat.zero, through: width, by: 24) {
      let angle = x / width * .pi
      let crest = 0.05 * sin(3 * angle + shift) + 0.024 * cos(5 * angle - rotation + level)
      let y = height * (0.43 - 0.105 * level + crest)
      path.addLine(to: CGPoint(x: x, y: y))
    }
    path.addLine(to: CGPoint(x: width, y: -height))
    path.closeSubpath()
    return path
  }

  private func drawContourLines(below ridge: CGPath, on canvas: CGContext, color: Int) {
    canvas.saveGState()
    canvas.setLineWidth(1.6)
    canvas.setStrokeColor(.hex(color, alpha: 0.36))
    for _ in 0..<24 {
      canvas.translateBy(x: 0, y: -10)
      canvas.addPath(ridge)
      canvas.strokePath()
    }
    canvas.restoreGState()
  }

  private func drawCaption(on canvas: CGContext, color: Int) {
    let width = CGFloat(canvas.width)
    let height = CGFloat(canvas.height)

    // Keep the entire date inside the square crop used for library thumbnails.
    let margin = (width - height * 0.92) / 2

    canvas.drawText(
      date,
      at: CGPoint(x: margin, y: height * 0.77),
      width: width - margin * 2,
      size: height * 0.175,
      color: color
    )

    canvas.drawText(
      hoursAndMinutes,
      at: CGPoint(x: margin, y: height * 0.67),
      width: height * 0.22,
      size: height * 0.065,
      color: color,
      font: "Menlo"
    )

    canvas.drawText(
      media.place?.name,
      at: CGPoint(x: margin + height * 0.24, y: height * 0.675),
      width: height * 0.68,
      size: height * 0.05,
      color: color
    )

    canvas.drawText(
      media.title,
      at: CGPoint(x: margin, y: height * 0.085),
      width: width - margin * 2,
      size: height * 0.063,
      color: color
    )
  }

  private var skyColor: Int {
    let colors = [
      0x2361B3, 0x9A427F, 0x008370, 0x8D4EC0, 0xC84A30, 0x306E42,
      0xAC4868, 0x007892, 0xAC5717, 0x5545AA, 0x9C3E46, 0x006957,
    ]
    return colors[month - 1]
  }
}
