import CoreGraphics

extension Artwork {
  func receipt(_ canvas: CGContext) {
    let paper = 0xFFFEF9
    let ink = 0x18222D
    let blue = 0x1558BC
    canvas.fillRect(x: 0, y: 0, width: 960, height: 1200, color: 0xD3DFEE)
    drawPaper(on: canvas, color: paper, shadow: ink)
    drawCheckMark(on: canvas, color: paper, background: blue)

    canvas.drawText(
      isRussian ? "Квитанция" : "Receipt",
      at: CGPoint(x: 290, y: 962),
      width: 522,
      size: 70,
      color: ink
    )
    canvas.drawText(
      media.place?.name,
      at: CGPoint(x: 144, y: 843),
      width: 670,
      size: 50,
      color: ink
    )
    canvas.drawText(
      "\(date)   \(time)",
      at: CGPoint(x: 146, y: 772),
      width: 665,
      size: 40,
      color: ink,
      font: "Menlo"
    )
    canvas.drawText(media.title, at: CGPoint(x: 144, y: 587), width: 668, size: 54, color: ink)
    canvas.drawText(
      media.detail,
      at: CGPoint(x: 145, y: 508),
      width: 665,
      size: 44,
      color: ink,
      font: "HelveticaNeue"
    )

    drawDashedLine(on: canvas, y: 697, color: ink)
    drawDashedLine(on: canvas, y: 420, color: ink)
    drawTotal(on: canvas, labelColor: blue, color: ink)
  }

  private func drawTotal(on canvas: CGContext, labelColor: Int, color: Int) {
    canvas.drawText(
      isRussian ? "ИТОГО" : "TOTAL",
      at: CGPoint(x: 146, y: 325),
      width: 600,
      size: 36,
      color: labelColor,
      font: "Menlo-Bold"
    )
    canvas.drawText(
      media.value,
      at: CGPoint(x: 140, y: 181),
      width: 665,
      size: 114,
      color: color
    )
  }

  private func drawDashedLine(on canvas: CGContext, y: CGFloat, color: Int) {
    for x in stride(from: CGFloat(146), to: 814, by: 24) {
      canvas.fillRect(x: x, y: y, width: 12, height: 3, color: color)
    }
  }

  private func drawPaper(on canvas: CGContext, color: Int, shadow: Int) {
    canvas.saveGState()
    canvas.setShadow(
      offset: CGSize(width: 0, height: -14),
      blur: 44,
      color: .hex(shadow, alpha: 0.2)
    )
    canvas.fillRect(x: 80, y: 96, width: 800, height: 1008, color: color)
    canvas.restoreGState()

    for x in stride(from: CGFloat(96), through: 864, by: 32) {
      canvas.fillCircle(x: x, y: 96, radius: 12, color: color)
      canvas.fillCircle(x: x, y: 1104, radius: 12, color: color)
    }
  }

  private func drawCheckMark(on canvas: CGContext, color: Int, background: Int) {
    canvas.fillCircle(x: 198, y: 985, radius: 52, color: background)

    canvas.setStrokeColor(.hex(color))
    canvas.setLineWidth(10)
    canvas.setLineCap(.round)
    canvas.setLineJoin(.round)
    canvas.strokeLineSegments(between: [CGPoint(x: 176, y: 983), CGPoint(x: 192, y: 966)])
    canvas.strokeLineSegments(between: [CGPoint(x: 192, y: 966), CGPoint(x: 220, y: 1003)])
  }
}
