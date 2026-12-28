import CoreGraphics

private struct PosterPalette {
  let background: Int
  let ink: Int
  let accent: Int
}

extension Artwork {
  func poster(_ canvas: CGContext) {
    let palette = Self.posterPalettes[variant % Self.posterPalettes.count]
    let ink = palette.ink
    canvas.fillRect(x: 0, y: 0, width: 1120, height: 1400, color: palette.background)

    canvas.drawText(
      media.displayDate ?? date,
      at: CGPoint(x: 68, y: 1273),
      width: 470,
      size: 60,
      color: ink
    )
    canvas.drawText(
      media.value ?? hoursAndMinutes,
      at: CGPoint(x: 554, y: 1273),
      width: 498,
      size: 60,
      color: ink,
      alignedRight: true
    )
    canvas.fillRect(x: 70, y: 1220, width: 980, height: 5, color: ink)

    canvas.saveGState()
    canvas.translateBy(x: 560, y: 815)
    drawEmblem(on: canvas, palette: palette)
    canvas.restoreGState()

    canvas.drawText(media.title, at: CGPoint(x: 61, y: 305), width: 994, size: 130, color: ink)
    canvas.drawText(
      media.detail,
      at: CGPoint(x: 68, y: 189),
      width: 980,
      size: 60,
      color: ink,
      font: "HelveticaNeue"
    )
    canvas.fillRect(x: 70, y: 139, width: 980, height: 5, color: ink)
    canvas.drawText(media.place?.name, at: CGPoint(x: 69, y: 56), width: 980, size: 48, color: ink)
  }
}

// MARK: - Emblems

extension Artwork {
  /// Draw around the origin, which the caller has moved to the emblem's center.
  private func drawEmblem(on canvas: CGContext, palette: PosterPalette) {
    switch (variant / 12) % 4 {
    case 0:
      drawVinylRecord(on: canvas, palette: palette)
    case 1:
      drawSlantedColumns(on: canvas, palette: palette)
    case 2:
      drawOverlappingCircles(on: canvas, palette: palette)
    default:
      drawFlower(on: canvas, palette: palette)
    }
  }

  private func drawVinylRecord(on canvas: CGContext, palette: PosterPalette) {
    canvas.fillCircle(x: 0, y: 0, radius: 352, color: palette.ink)
    for radius in stride(from: CGFloat(316), through: 150, by: -18) {
      canvas.fillCircle(x: 0, y: 0, radius: radius, color: palette.background)
      canvas.fillCircle(x: 0, y: 0, radius: radius - 4, color: palette.ink)
    }
    canvas.fillCircle(x: 0, y: 0, radius: 114, color: palette.accent)
    canvas.fillCircle(x: 0, y: 0, radius: 26, color: palette.background)
  }

  private func drawSlantedColumns(on canvas: CGContext, palette: PosterPalette) {
    canvas.rotate(by: .pi / 9)
    for index in 0..<6 {
      let left = CGFloat(index) * 126 - 366
      let bottom: CGFloat = index.isMultiple(of: 2) ? -205 : -282
      let color = index < 3 ? palette.ink : palette.accent
      canvas.fillRect(x: left, y: bottom, width: 101, height: 485, color: color)
      canvas.fillCircle(x: left + 50, y: bottom + 430, radius: 16, color: palette.background)
    }
  }

  private func drawOverlappingCircles(on canvas: CGContext, palette: PosterPalette) {
    for column in -1...1 {
      let x = CGFloat(column) * 274
      let isMiddle = column == 0
      let topColor = isMiddle ? palette.accent : palette.ink
      let bottomColor = isMiddle ? palette.ink : palette.accent
      canvas.fillCircle(x: x, y: 100, radius: 205, color: topColor)
      canvas.fillCircle(x: x, y: -100, radius: 205, color: bottomColor)
    }
  }

  private func drawFlower(on canvas: CGContext, palette: PosterPalette) {
    let petalCount = 7 + variant % 13
    let petalWidth = 920 / CGFloat(petalCount)
    let petal = CGRect(x: -petalWidth / 2, y: 54, width: petalWidth, height: 302)
    let hasRoundPetals = (variant / 7).isMultiple(of: 2)

    for index in 0..<petalCount {
      canvas.rotate(by: 2 * .pi / CGFloat(petalCount))
      canvas.setFillColor(.hex(index.isMultiple(of: 2) ? palette.accent : palette.ink))
      if hasRoundPetals {
        canvas.fillEllipse(in: petal)
      } else {
        canvas.fill(petal)
      }
    }
  }

  private static let posterPalettes = [
    PosterPalette(background: 0xFF7041, ink: 0x151E3E, accent: 0xFFE199),
    PosterPalette(background: 0xDAE780, ink: 0x173F37, accent: 0xEC6A3D),
    PosterPalette(background: 0x291341, ink: 0xFFB08F, accent: 0xEF5369),
    PosterPalette(background: 0x1C4592, ink: 0xFCF6DA, accent: 0xFC723F),
    PosterPalette(background: 0xFAE9B8, ink: 0x962655, accent: 0xFA853F),
    PosterPalette(background: 0x1E3436, ink: 0xFCE7A2, accent: 0x72B6AC),
  ]
}
