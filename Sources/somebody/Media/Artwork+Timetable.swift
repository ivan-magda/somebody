import CoreGraphics

extension Artwork {
  /// A square ticket keeps both the route and the complete departure time
  /// visible in the three-column Photos grid.
  func timetable(_ canvas: CGContext) {
    let paper = 0xFCF9EE
    let navy = 0x102F53
    let blue = 0x1262D0
    canvas.fillRect(x: 0, y: 0, width: 1200, height: 1200, color: navy)
    canvas.fillRect(x: 48, y: 48, width: 1104, height: 1104, color: paper)
    drawTimetableHeader(on: canvas, color: blue, paper: paper)

    canvas.drawText(media.title, at: CGPoint(x: 108, y: 772), width: 984, size: 90, color: navy)

    canvas.fillRect(x: 130, y: 676, width: 940, height: 8, color: blue)
    canvas.fillCircle(x: 132, y: 680, radius: 20, color: blue)
    canvas.fillCircle(x: 1068, y: 680, radius: 20, color: blue)

    canvas.drawText(media.value, at: CGPoint(x: 94, y: 358), width: 1012, size: 326, color: blue)
    canvas.drawText(media.detail, at: CGPoint(x: 108, y: 242), width: 411, size: 52, color: navy)
    canvas.drawText(
      media.place?.name,
      at: CGPoint(x: 540, y: 242),
      width: 552,
      size: 39,
      color: navy,
      font: "HelveticaNeue",
      alignedRight: true
    )

    for x in stride(from: CGFloat(68), to: 1132, by: 34) {
      canvas.fillRect(x: x, y: 168, width: 19, height: 3, color: navy)
    }
    canvas.fillCircle(x: 48, y: 169, radius: 28, color: navy)
    canvas.fillCircle(x: 1152, y: 169, radius: 28, color: navy)
    canvas.drawText(
      isRussian
        ? "Справочная информация  •  Не является билетом" : "For information only  •  Not a ticket",
      at: CGPoint(x: 108, y: 95),
      width: 984,
      size: 34,
      color: navy,
      font: "HelveticaNeue"
    )
  }

  private func drawTimetableHeader(on canvas: CGContext, color: Int, paper: Int) {
    canvas.fillRect(x: 48, y: 958, width: 1104, height: 194, color: color)
    canvas.fillCircle(x: 150, y: 1056, radius: 42, color: paper)
    canvas.fillCircle(x: 150, y: 1056, radius: 33, color: color)
    canvas.fillRect(x: 146, y: 1052, width: 8, height: 30, color: paper)
    canvas.fillRect(x: 146, y: 1052, width: 26, height: 8, color: paper)

    canvas.drawText(
      isRussian ? "Расписание" : "Timetable",
      at: CGPoint(x: 218, y: 1036),
      width: 440,
      size: 61,
      color: paper
    )
    canvas.drawText(
      media.displayDate ?? date,
      at: CGPoint(x: 696, y: 1036),
      width: 396,
      size: 59,
      color: paper,
      font: "Menlo",
      alignedRight: true
    )
  }
}
