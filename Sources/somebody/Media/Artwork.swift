import CoreGraphics
import CoreText
import Foundation

private func rgb(_ hex: Int, alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
        blue: CGFloat(hex & 255) / 255, alpha: alpha
    )
}

private extension CGContext {
    func label(
        _ value: String?, x: CGFloat, y: CGFloat, width: CGFloat, size: CGFloat, ink: Int,
        font: String = "HelveticaNeue-Bold", right: Bool = false
    ) {
        guard let value, !value.isEmpty else { return }
        let attributes: [CFString: Any] = [
            kCTFontAttributeName: CTFontCreateWithName(font as CFString, size, nil),
            kCTForegroundColorAttributeName: rgb(ink),
        ]
        let line = CTLineCreateWithAttributedString(
            CFAttributedStringCreate(nil, value as CFString, attributes as CFDictionary)
        )
        let length = CTLineGetTypographicBounds(line, nil, nil, nil)
        guard length > 0 else { return }
        let scale = min(1, width / length)
        saveGState()
        translateBy(x: right ? x + width - length * scale : x, y: y)
        scaleBy(x: scale, y: scale)
        textPosition = .zero
        CTLineDraw(line, self)
        restoreGState()
    }

    func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ ink: Int) {
        setFillColor(rgb(ink))
        fill(CGRect(x: x, y: y, width: width, height: height))
    }

    func circle(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ ink: Int) {
        setFillColor(rgb(ink))
        fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }
}

extension Artwork {
    private var sky: Int {
        let colors = [
            0x2361B3, 0x9A427F, 0x008370, 0x8D4EC0, 0xC84A30, 0x306E42,
            0xAC4868, 0x007892, 0xAC5717, 0x5545AA, 0x9C3E46, 0x006957,
        ]
        return colors[month - 1]
    }

    /// A date stamp above a moving sun and four bands of contour lines.
    /// The phase depends on the logical record so nearby images still differ.
    func landscape(_ c: CGContext, progress: CGFloat) {
        let w = CGFloat(c.width)
        let h = CGFloat(c.height)
        let light = 0xFFF7DF
        let night = 0x111C39
        let phase = CGFloat(variant) * 0.37
        let t = progress * 2 * .pi
        c.box(0, 0, w, h, sky)
        let sunX = w * (0.74 + 0.08 * cos(phase + t))
        let sunY = h * (0.425 + 0.07 * sin(phase + t))
        c.circle(sunX, sunY, h * 0.16, 0xFFD471)
        for band in 0..<4 {
            let level = CGFloat(band)
            let shift = phase + level + t * (level + 1)
            let ridge = CGMutablePath()
            ridge.move(to: CGPoint(x: 0, y: -h))
            for x in stride(from: CGFloat.zero, through: w, by: 24) {
                let angle = x / w * .pi
                let crest = 0.05 * sin(3 * angle + shift) + 0.024 * cos(5 * angle - t + level)
                let y = h * (0.43 - 0.105 * level + crest)
                ridge.addLine(to: CGPoint(x: x, y: y))
            }
            ridge.addLine(to: CGPoint(x: w, y: -h))
            ridge.closeSubpath()
            c.addPath(ridge)
            c.setFillColor(rgb(night, alpha: 0.28 + 0.19 * level))
            c.fillPath()
            c.saveGState()
            c.setLineWidth(1.6)
            c.setStrokeColor(rgb(light, alpha: 0.36))
            for _ in 0..<24 {
                c.translateBy(x: 0, y: -10)
                c.addPath(ridge)
                c.strokePath()
            }
            c.restoreGState()
        }
        // Keep the entire date inside the square crop used for library thumbnails.
        let edge = (w - h * 0.92) / 2
        c.label(date, x: edge, y: h * 0.77, width: w - edge * 2, size: 0.175 * h, ink: light)
        c.label(String(time.prefix(5)), x: edge, y: h * 0.67, width: h * 0.22, size: h * 0.065, ink: light, font: "Menlo")
        c.label(media.place?.name, x: edge + h * 0.24, y: h * 0.675, width: h * 0.68, size: h * 0.05, ink: light)
        c.label(media.title, x: edge, y: h * 0.085, width: w - edge * 2, size: h * 0.063, ink: light)
    }

    /// A square ticket keeps both the route and the complete departure time
    /// visible in the three-column Photos grid.
    func timetable(_ canvas: CGContext) {
        let paper = 0xFCF9EE
        let navy = 0x102F53
        let blue = 0x1262D0
        canvas.box(0, 0, 1200, 1200, navy)
        canvas.box(48, 48, 1104, 1104, paper)
        canvas.box(48, 958, 1104, 194, blue)
        canvas.circle(150, 1056, 42, paper)
        canvas.circle(150, 1056, 33, blue)
        canvas.box(146, 1052, 8, 30, paper)
        canvas.box(146, 1052, 26, 8, paper)
        canvas.label(russian ? "Расписание" : "Timetable", x: 218, y: 1036, width: 440, size: 61, ink: paper)
        canvas.label(media.displayDate ?? date, x: 696, y: 1036, width: 396, size: 59,
                     ink: paper, font: "Menlo", right: true)
        canvas.label(media.title, x: 108, y: 772, width: 984, size: 90, ink: navy)
        canvas.box(130, 676, 940, 8, blue)
        canvas.circle(132, 680, 20, blue)
        canvas.circle(1068, 680, 20, blue)
        canvas.label(media.value, x: 94, y: 358, width: 1012, size: 326, ink: blue)
        canvas.label(media.detail, x: 108, y: 242, width: 411, size: 52, ink: navy)
        canvas.label(media.place?.name, x: 540, y: 242, width: 552, size: 39,
                     ink: navy, font: "HelveticaNeue", right: true)
        for point in stride(from: 68, to: 1132, by: 34) { canvas.box(CGFloat(point), 168, 19, 3, navy) }
        canvas.circle(48, 169, 28, navy)
        canvas.circle(1152, 169, 28, navy)
        canvas.label(
            russian ? "Справочная информация  •  Не является билетом" : "For information only  •  Not a ticket",
            x: 108, y: 95, width: 984, size: 34, ink: navy, font: "HelveticaNeue"
        )
    }

    func receipt(_ c: CGContext) {
        let paper = 0xFFFEF9
        let ink = 0x18222D
        let blue = 0x1558BC
        c.box(0, 0, 960, 1200, 0xD3DFEE)
        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: -14), blur: 44, color: rgb(ink, alpha: 0.2))
        c.box(80, 96, 800, 1008, paper)
        c.restoreGState()
        for x in stride(from: 96, through: 864, by: 32) {
            c.circle(CGFloat(x), 96, 12, paper)
            c.circle(CGFloat(x), 1104, 12, paper)
        }
        c.circle(198, 985, 52, blue)
        c.setStrokeColor(rgb(paper))
        c.setLineWidth(10)
        c.setLineCap(.round)
        c.setLineJoin(.round)
        c.strokeLineSegments(between: [CGPoint(x: 176, y: 983), CGPoint(x: 192, y: 966)])
        c.strokeLineSegments(between: [CGPoint(x: 192, y: 966), CGPoint(x: 220, y: 1003)])
        c.label(russian ? "Квитанция" : "Receipt", x: 290, y: 962, width: 522, size: 70, ink: ink)
        c.label(media.place?.name, x: 144, y: 843, width: 670, size: 50, ink: ink)
        c.label("\(date)   \(time)", x: 146, y: 772, width: 665, size: 40, ink: ink, font: "Menlo")
        c.label(media.title, x: 144, y: 587, width: 668, size: 54, ink: ink)
        c.label(media.detail, x: 145, y: 508, width: 665, size: 44, ink: ink, font: "HelveticaNeue")
        for x in stride(from: 146, to: 814, by: 24) {
            for y in [697, 420] { c.box(CGFloat(x), CGFloat(y), 12, 3, ink) }
        }
        c.label(russian ? "ИТОГО" : "TOTAL", x: 146, y: 325, width: 600, size: 36, ink: blue, font: "Menlo-Bold")
        c.label(media.value, x: 140, y: 181, width: 665, size: 114, ink: ink)
    }

    func poster(_ c: CGContext) {
        let colors = [
            (0xFF7041, 0x151E3E, 0xFFE199), (0xDAE780, 0x173F37, 0xEC6A3D),
            (0x291341, 0xFFB08F, 0xEF5369), (0x1C4592, 0xFCF6DA, 0xFC723F),
            (0xFAE9B8, 0x962655, 0xFA853F), (0x1E3436, 0xFCE7A2, 0x72B6AC),
        ]
        let (background, ink, accent) = colors[variant % colors.count]
        c.box(0, 0, 1120, 1400, background)
        c.label(media.displayDate ?? date, x: 68, y: 1273, width: 470, size: 60, ink: ink)
        c.label(media.value ?? String(time.prefix(5)), x: 554, y: 1273, width: 498, size: 60, ink: ink, right: true)
        c.box(70, 1220, 980, 5, ink)
        c.saveGState()
        c.translateBy(x: 560, y: 815)
        switch (variant / 12) % 4 {
        case 0:
            c.circle(0, 0, 352, ink)
            for radius in stride(from: 316, through: 150, by: -18) {
                c.circle(0, 0, CGFloat(radius), background)
                c.circle(0, 0, CGFloat(radius - 4), ink)
            }
            c.circle(0, 0, 114, accent)
            c.circle(0, 0, 26, background)
        case 1:
            c.rotate(by: .pi / 9)
            for i in 0..<6 {
                let x = CGFloat(i) * 126 - 366
                let y = i.isMultiple(of: 2) ? -205.0 : -282.0
                c.box(x, y, 101, 485, i < 3 ? ink : accent)
                c.circle(x + 50, y + 430, 16, background)
            }
        case 2:
            for i in 0..<3 {
                let x = CGFloat(i - 1) * 274
                c.circle(x, 100, 205, i == 1 ? accent : ink)
                c.circle(x, -100, 205, i == 1 ? ink : accent)
            }
        default:
            let petals = 7 + variant % 13
            for index in 0..<petals {
                c.rotate(by: 2 * .pi / CGFloat(petals))
                c.setFillColor(rgb(index.isMultiple(of: 2) ? accent : ink))
                let petal = CGRect(x: -460 / CGFloat(petals), y: 54, width: 920 / CGFloat(petals), height: 302)
                if (variant / 7).isMultiple(of: 2) { c.fillEllipse(in: petal) } else { c.fill(petal) }
            }
        }
        c.restoreGState()
        c.label(media.title, x: 61, y: 305, width: 994, size: 130, ink: ink)
        c.label(media.detail, x: 68, y: 189, width: 980, size: 60, ink: ink, font: "HelveticaNeue")
        c.box(70, 139, 980, 5, ink)
        c.label(media.place?.name, x: 69, y: 56, width: 980, size: 48, ink: ink)
    }
}
