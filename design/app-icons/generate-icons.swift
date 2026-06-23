import AppKit
import CoreGraphics
import Foundation

let outputDir = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? FileManager.default.currentDirectoryPath)
let size = CGSize(width: 1024, height: 1024)
let scale: CGFloat = 1

struct Palette {
    static let black = NSColor(calibratedRed: 0.004, green: 0.008, blue: 0.009, alpha: 1)
    static let panelTop = NSColor(calibratedRed: 0.12, green: 0.15, blue: 0.15, alpha: 1)
    static let panelMid = NSColor(calibratedRed: 0.052, green: 0.062, blue: 0.064, alpha: 1)
    static let panelBottom = NSColor(calibratedRed: 0.014, green: 0.016, blue: 0.018, alpha: 1)
    static let cyan = NSColor(calibratedRed: 0.44, green: 0.92, blue: 0.90, alpha: 1)
    static let cyanSoft = NSColor(calibratedRed: 0.67, green: 0.96, blue: 0.94, alpha: 1)
    static let silver = NSColor(calibratedRed: 0.83, green: 0.89, blue: 0.88, alpha: 1)
    static let warm = NSColor(calibratedRed: 0.94, green: 0.66, blue: 0.34, alpha: 1)
    static let paper = NSColor(calibratedRed: 0.95, green: 0.93, blue: 0.87, alpha: 1)
}

func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
    CGRect(x: x, y: y, width: w, height: h)
}

func drawLinearGradient(_ cg: CGContext, rect: CGRect, colors: [NSColor], start: CGPoint, end: CGPoint) {
    let cgColors = colors.map { $0.cgColor } as CFArray
    let locations = colors.indices.map { CGFloat($0) / CGFloat(max(1, colors.count - 1)) }
    guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cgColors, locations: locations) else { return }
    cg.saveGState()
    cg.clip(to: rect)
    cg.drawLinearGradient(gradient, start: start, end: end, options: [])
    cg.restoreGState()
}

func drawRoundedGradientPanel(_ cg: CGContext, rect: CGRect, radius: CGFloat, borderAlpha: CGFloat = 0.12) {
    let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    cg.saveGState()
    cg.addPath(path)
    cg.clip()
    drawLinearGradient(
        cg,
        rect: rect,
        colors: [Palette.panelTop, Palette.panelMid, Palette.panelBottom],
        start: CGPoint(x: rect.minX, y: rect.minY),
        end: CGPoint(x: rect.maxX, y: rect.maxY)
    )
    cg.restoreGState()

    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: 28), blur: 42, color: NSColor.black.withAlphaComponent(0.62).cgColor)
    cg.addPath(path)
    cg.setFillColor(NSColor.clear.cgColor)
    cg.fillPath()
    cg.restoreGState()

    cg.addPath(path)
    cg.setStrokeColor(NSColor.white.withAlphaComponent(borderAlpha).cgColor)
    cg.setLineWidth(3)
    cg.strokePath()
}

func drawBackground(_ cg: CGContext, accent: NSColor) {
    let bounds = rect(0, 0, size.width, size.height)
    drawLinearGradient(
        cg,
        rect: bounds,
        colors: [
            NSColor(calibratedRed: 0.005, green: 0.012, blue: 0.013, alpha: 1),
            NSColor(calibratedRed: 0.018, green: 0.026, blue: 0.028, alpha: 1),
            NSColor(calibratedRed: 0.002, green: 0.004, blue: 0.005, alpha: 1)
        ],
        start: CGPoint(x: 0, y: 0),
        end: CGPoint(x: 1024, y: 1024)
    )
    cg.saveGState()
    cg.setFillColor(accent.withAlphaComponent(0.12).cgColor)
    cg.fillEllipse(in: rect(96, 72, 620, 420))
    cg.setFillColor(Palette.warm.withAlphaComponent(0.06).cgColor)
    cg.fillEllipse(in: rect(464, 548, 520, 420))
    cg.restoreGState()
}

func drawLens(_ cg: CGContext, center: CGPoint, radius: CGFloat, accent: NSColor, iris: Bool = true) {
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: 18), blur: 28, color: NSColor.black.withAlphaComponent(0.68).cgColor)
    cg.setFillColor(NSColor(calibratedRed: 0.018, green: 0.021, blue: 0.024, alpha: 1).cgColor)
    cg.fillEllipse(in: rect(center.x - radius, center.y - radius, radius * 2, radius * 2))
    cg.restoreGState()

    for i in 0..<4 {
        let inset = CGFloat(i) * radius * 0.13
        let alpha = 0.22 - CGFloat(i) * 0.035
        cg.setStrokeColor(NSColor.white.withAlphaComponent(alpha).cgColor)
        cg.setLineWidth(i == 0 ? 7 : 3)
        cg.strokeEllipse(in: rect(center.x - radius + inset, center.y - radius + inset, (radius - inset) * 2, (radius - inset) * 2))
    }

    let glassRect = rect(center.x - radius * 0.54, center.y - radius * 0.54, radius * 1.08, radius * 1.08)
    drawLinearGradient(cg, rect: glassRect, colors: [
        accent.withAlphaComponent(0.68),
        NSColor(calibratedRed: 0.05, green: 0.07, blue: 0.085, alpha: 1),
        NSColor(calibratedRed: 0.015, green: 0.018, blue: 0.023, alpha: 1)
    ], start: CGPoint(x: glassRect.minX, y: glassRect.minY), end: CGPoint(x: glassRect.maxX, y: glassRect.maxY))
    cg.setStrokeColor(accent.withAlphaComponent(0.68).cgColor)
    cg.setLineWidth(4)
    cg.strokeEllipse(in: glassRect)

    if iris {
        cg.setStrokeColor(NSColor.white.withAlphaComponent(0.16).cgColor)
        cg.setLineWidth(3)
        for angle in stride(from: 0.0, to: Double.pi * 2, by: Double.pi / 4) {
            let p1 = CGPoint(x: center.x + cos(angle) * radius * 0.18, y: center.y + sin(angle) * radius * 0.18)
            let p2 = CGPoint(x: center.x + cos(angle) * radius * 0.48, y: center.y + sin(angle) * radius * 0.48)
            cg.move(to: p1)
            cg.addLine(to: p2)
        }
        cg.strokePath()
    }

    cg.setFillColor(NSColor.white.withAlphaComponent(0.22).cgColor)
    cg.fillEllipse(in: rect(center.x - radius * 0.16, center.y - radius * 0.36, radius * 0.22, radius * 0.22))
}

func drawShutter(_ cg: CGContext, center: CGPoint, radius: CGFloat) {
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: 18), blur: 24, color: NSColor.black.withAlphaComponent(0.58).cgColor)
    cg.setFillColor(NSColor(calibratedRed: 0.88, green: 0.90, blue: 0.86, alpha: 1).cgColor)
    cg.fillEllipse(in: rect(center.x - radius, center.y - radius, radius * 2, radius * 2))
    cg.restoreGState()
    cg.setStrokeColor(NSColor.black.withAlphaComponent(0.32).cgColor)
    cg.setLineWidth(8)
    cg.strokeEllipse(in: rect(center.x - radius + 9, center.y - radius + 9, (radius - 9) * 2, (radius - 9) * 2))
    cg.setFillColor(NSColor.black.withAlphaComponent(0.10).cgColor)
    cg.fillEllipse(in: rect(center.x - radius * 0.38, center.y - radius * 0.38, radius * 0.76, radius * 0.76))
    cg.setStrokeColor(NSColor.white.withAlphaComponent(0.48).cgColor)
    cg.setLineWidth(4)
    cg.strokeEllipse(in: rect(center.x - radius * 0.84, center.y - radius * 0.84, radius * 1.68, radius * 1.68))
}

func drawWordmark(_ cg: CGContext, _ text: String, rect: CGRect, color: NSColor, size: CGFloat) {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: size, weight: .heavy),
        .foregroundColor: color,
        .kern: 5,
        .paragraphStyle: paragraph
    ]
    NSString(string: text).draw(in: rect, withAttributes: attrs)
}

func fillPath(_ cg: CGContext, _ path: CGPath) {
    cg.addPath(path)
    cg.fillPath()
}

func icon01(_ cg: CGContext) {
    drawBackground(cg, accent: Palette.cyan)
    drawRoundedGradientPanel(cg, rect: rect(170, 132, 684, 760), radius: 112)
    drawRoundedGradientPanel(cg, rect: rect(244, 214, 536, 456), radius: 78, borderAlpha: 0.17)
    drawLens(cg, center: CGPoint(x: 512, y: 442), radius: 170, accent: Palette.cyan)
    drawShutter(cg, center: CGPoint(x: 512, y: 762), radius: 82)
}

func icon02(_ cg: CGContext) {
    drawBackground(cg, accent: Palette.cyanSoft)
    drawRoundedGradientPanel(cg, rect: rect(142, 158, 740, 708), radius: 96)
    drawRoundedGradientPanel(cg, rect: rect(236, 250, 552, 390), radius: 64, borderAlpha: 0.18)
    cg.setStrokeColor(Palette.cyan.withAlphaComponent(0.72).cgColor)
    cg.setLineWidth(8)
    for y in [332, 416, 500] as [CGFloat] {
        cg.move(to: CGPoint(x: 288, y: y))
        cg.addLine(to: CGPoint(x: 736, y: y))
    }
    cg.strokePath()
    drawShutter(cg, center: CGPoint(x: 512, y: 742), radius: 98)
    drawWordmark(cg, "LUMA", rect: rect(256, 112, 512, 78), color: Palette.silver.withAlphaComponent(0.88), size: 54)
}

func icon03(_ cg: CGContext) {
    drawBackground(cg, accent: Palette.warm)
    drawRoundedGradientPanel(cg, rect: rect(180, 160, 664, 704), radius: 118)
    let photo = rect(278, 240, 468, 510)
    cg.setFillColor(Palette.paper.cgColor)
    fillPath(cg, CGPath(roundedRect: photo.insetBy(dx: -42, dy: -56), cornerWidth: 38, cornerHeight: 38, transform: nil))
    cg.setFillColor(NSColor(calibratedRed: 0.02, green: 0.024, blue: 0.026, alpha: 1).cgColor)
    fillPath(cg, CGPath(roundedRect: photo, cornerWidth: 34, cornerHeight: 34, transform: nil))
    drawLens(cg, center: CGPoint(x: 512, y: 492), radius: 132, accent: Palette.warm, iris: false)
    drawWordmark(cg, "L", rect: rect(360, 728, 304, 100), color: Palette.warm.withAlphaComponent(0.86), size: 82)
}

func icon04(_ cg: CGContext) {
    drawBackground(cg, accent: Palette.cyan)
    drawRoundedGradientPanel(cg, rect: rect(150, 150, 724, 724), radius: 136)
    for i in 0..<6 {
        let y = CGFloat(266 + i * 78)
        let w = CGFloat(460 - abs(2.5 - CGFloat(i)) * 34)
        cg.setFillColor(i == 2 ? Palette.cyan.withAlphaComponent(0.86).cgColor : NSColor.white.withAlphaComponent(0.18).cgColor)
        fillPath(cg, CGPath(roundedRect: rect(512 - w / 2, y, w, 14), cornerWidth: 7, cornerHeight: 7, transform: nil))
    }
    drawLens(cg, center: CGPoint(x: 512, y: 548), radius: 112, accent: Palette.cyanSoft)
    drawWordmark(cg, "FILTER", rect: rect(238, 746, 548, 72), color: Palette.silver.withAlphaComponent(0.66), size: 42)
}

func icon05(_ cg: CGContext) {
    drawBackground(cg, accent: Palette.cyanSoft)
    drawRoundedGradientPanel(cg, rect: rect(146, 140, 732, 744), radius: 110)
    cg.setStrokeColor(NSColor.white.withAlphaComponent(0.18).cgColor)
    cg.setLineWidth(3)
    for x in stride(from: 252, through: 772, by: 86) {
        cg.move(to: CGPoint(x: CGFloat(x), y: 252))
        cg.addLine(to: CGPoint(x: CGFloat(x), y: 664))
    }
    for y in stride(from: 252, through: 664, by: 86) {
        cg.move(to: CGPoint(x: 252, y: CGFloat(y)))
        cg.addLine(to: CGPoint(x: 772, y: CGFloat(y)))
    }
    cg.strokePath()
    drawRoundedGradientPanel(cg, rect: rect(290, 308, 444, 336), radius: 56, borderAlpha: 0.22)
    drawLens(cg, center: CGPoint(x: 512, y: 476), radius: 128, accent: Palette.cyan)
    cg.setFillColor(Palette.cyan.withAlphaComponent(0.82).cgColor)
    cg.fillEllipse(in: rect(474, 724, 76, 76))
}

func icon06(_ cg: CGContext) {
    drawBackground(cg, accent: NSColor(calibratedRed: 0.72, green: 0.72, blue: 1, alpha: 1))
    drawRoundedGradientPanel(cg, rect: rect(166, 156, 692, 708), radius: 132)
    let prismPath = CGMutablePath()
    prismPath.move(to: CGPoint(x: 514, y: 228))
    prismPath.addLine(to: CGPoint(x: 742, y: 604))
    prismPath.addLine(to: CGPoint(x: 286, y: 604))
    prismPath.closeSubpath()
    cg.saveGState()
    cg.addPath(prismPath)
    cg.clip()
    drawLinearGradient(cg, rect: rect(286, 228, 456, 376), colors: [
        Palette.cyan.withAlphaComponent(0.78),
        NSColor(calibratedRed: 0.64, green: 0.62, blue: 1, alpha: 0.70),
        Palette.warm.withAlphaComponent(0.62)
    ], start: CGPoint(x: 286, y: 228), end: CGPoint(x: 742, y: 604))
    cg.restoreGState()
    cg.addPath(prismPath)
    cg.setStrokeColor(NSColor.white.withAlphaComponent(0.28).cgColor)
    cg.setLineWidth(5)
    cg.strokePath()
    drawShutter(cg, center: CGPoint(x: 512, y: 734), radius: 88)
}

let icons: [(String, (CGContext) -> Void)] = [
    ("luma-icon-01-monolith-lens.png", icon01),
    ("luma-icon-02-console-shutter.png", icon02),
    ("luma-icon-03-instant-frame.png", icon03),
    ("luma-icon-04-filter-bars.png", icon04),
    ("luma-icon-05-grid-lens.png", icon05),
    ("luma-icon-06-prism-shutter.png", icon06)
]

func renderIcon(_ draw: (CGContext) -> Void) -> NSImage {
    let image = NSImage(size: size)
    image.lockFocus()
    guard let cg = NSGraphicsContext.current?.cgContext else {
        image.unlockFocus()
        return image
    }
    cg.interpolationQuality = .high
    cg.setAllowsAntialiasing(true)
    cg.setShouldAntialias(true)
    draw(cg)
    image.unlockFocus()
    return image
}

func save(_ image: NSImage, to url: URL) throws {
    guard
        let tiff = image.tiffRepresentation,
        let bitmap = NSBitmapImageRep(data: tiff),
        let data = bitmap.representation(using: .png, properties: [:])
    else {
        throw NSError(domain: "LumaIcon", code: 1)
    }
    try data.write(to: url, options: .atomic)
}

var rendered: [(String, NSImage)] = []
for (filename, draw) in icons {
    let image = renderIcon(draw)
    try save(image, to: outputDir.appendingPathComponent(filename))
    rendered.append((filename, image))
}

let overviewSize = CGSize(width: 1536, height: 1024)
let overview = NSImage(size: overviewSize)
overview.lockFocus()
if let cg = NSGraphicsContext.current?.cgContext {
    drawLinearGradient(cg, rect: rect(0, 0, overviewSize.width, overviewSize.height), colors: [
        NSColor(calibratedRed: 0.012, green: 0.016, blue: 0.018, alpha: 1),
        NSColor(calibratedRed: 0.032, green: 0.038, blue: 0.042, alpha: 1)
    ], start: .zero, end: CGPoint(x: overviewSize.width, y: overviewSize.height))
}
for (index, item) in rendered.enumerated() {
    let col = index % 3
    let row = index / 3
    let target = rect(CGFloat(78 + col * 500), CGFloat(76 + row * 456), 360, 360)
    item.1.draw(in: target)
    drawWordmark(NSGraphicsContext.current!.cgContext, String(format: "%02d", index + 1), rect: rect(target.minX, target.maxY + 18, target.width, 48), color: Palette.silver.withAlphaComponent(0.75), size: 34)
}
overview.unlockFocus()
try save(overview, to: outputDir.appendingPathComponent("luma-icons-overview.png"))

print("Generated \(icons.count) icons in \(outputDir.path)")
