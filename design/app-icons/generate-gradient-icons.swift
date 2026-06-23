import AppKit
import CoreGraphics
import Foundation

let outputDir = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? FileManager.default.currentDirectoryPath)
let size = CGSize(width: 1024, height: 1024)

func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
    CGRect(x: x, y: y, width: w, height: h)
}

struct C {
    static let deepTeal = NSColor(calibratedRed: 0.07, green: 0.32, blue: 0.35, alpha: 1)
    static let slate = NSColor(calibratedRed: 0.42, green: 0.49, blue: 0.58, alpha: 1)
    static let blue = NSColor(calibratedRed: 0.08, green: 0.20, blue: 0.48, alpha: 1)
    static let violet = NSColor(calibratedRed: 0.42, green: 0.15, blue: 0.56, alpha: 1)
    static let plum = NSColor(calibratedRed: 0.48, green: 0.14, blue: 0.42, alpha: 1)
    static let cyan = NSColor(calibratedRed: 0.52, green: 0.98, blue: 0.95, alpha: 1)
    static let white = NSColor(calibratedWhite: 0.94, alpha: 1)
    static let glass = NSColor(calibratedWhite: 1, alpha: 0.19)
    static let darkGlass = NSColor(calibratedWhite: 0, alpha: 0.16)
}

func gradient(_ cg: CGContext, _ area: CGRect, _ colors: [NSColor], _ start: CGPoint, _ end: CGPoint) {
    let cgColors = colors.map(\.cgColor) as CFArray
    let locations = colors.indices.map { CGFloat($0) / CGFloat(max(1, colors.count - 1)) }
    guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cgColors, locations: locations) else { return }
    cg.saveGState()
    cg.clip(to: area)
    cg.drawLinearGradient(gradient, start: start, end: end, options: [])
    cg.restoreGState()
}

func baseGradient(_ cg: CGContext, variant: Int) {
    let bounds = rect(0, 0, 1024, 1024)
    let palettes: [[NSColor]] = [
        [C.deepTeal, C.slate, C.blue, C.violet, C.plum],
        [NSColor(calibratedRed: 0.05, green: 0.28, blue: 0.33, alpha: 1), NSColor(calibratedRed: 0.34, green: 0.47, blue: 0.58, alpha: 1), NSColor(calibratedRed: 0.11, green: 0.22, blue: 0.50, alpha: 1), NSColor(calibratedRed: 0.54, green: 0.22, blue: 0.62, alpha: 1)],
        [NSColor(calibratedRed: 0.09, green: 0.34, blue: 0.38, alpha: 1), NSColor(calibratedRed: 0.52, green: 0.55, blue: 0.62, alpha: 1), NSColor(calibratedRed: 0.18, green: 0.27, blue: 0.62, alpha: 1), NSColor(calibratedRed: 0.40, green: 0.12, blue: 0.50, alpha: 1)]
    ]
    gradient(cg, bounds, palettes[variant % palettes.count], CGPoint(x: 0, y: 0), CGPoint(x: 1024, y: 1024))

    cg.setFillColor(NSColor(calibratedWhite: 1, alpha: 0.08).cgColor)
    cg.fillEllipse(in: rect(450, 66, 450, 360))
    cg.setFillColor(NSColor(calibratedRed: 0.20, green: 0.85, blue: 0.86, alpha: 0.10).cgColor)
    cg.fillEllipse(in: rect(60, 80, 420, 520))
    cg.setFillColor(NSColor(calibratedRed: 0.75, green: 0.26, blue: 0.62, alpha: 0.11).cgColor)
    cg.fillEllipse(in: rect(500, 540, 530, 460))
}

func roundedStroke(_ cg: CGContext, _ r: CGRect, radius: CGFloat, color: NSColor, width: CGFloat) {
    cg.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil))
    cg.setStrokeColor(color.cgColor)
    cg.setLineWidth(width)
    cg.strokePath()
}

func fillRounded(_ cg: CGContext, _ r: CGRect, radius: CGFloat, color: NSColor) {
    cg.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil))
    cg.setFillColor(color.cgColor)
    cg.fillPath()
}

func lens(_ cg: CGContext, center: CGPoint, radius: CGFloat, color: NSColor = C.cyan) {
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: 18), blur: 30, color: NSColor.black.withAlphaComponent(0.28).cgColor)
    cg.setFillColor(NSColor(calibratedWhite: 0, alpha: 0.26).cgColor)
    cg.fillEllipse(in: rect(center.x - radius, center.y - radius, radius * 2, radius * 2))
    cg.restoreGState()

    for i in 0..<4 {
        let inset = CGFloat(i) * radius * 0.13
        cg.setStrokeColor(NSColor.white.withAlphaComponent(0.42 - CGFloat(i) * 0.08).cgColor)
        cg.setLineWidth(i == 0 ? 7 : 3)
        cg.strokeEllipse(in: rect(center.x - radius + inset, center.y - radius + inset, (radius - inset) * 2, (radius - inset) * 2))
    }
    let glass = rect(center.x - radius * 0.54, center.y - radius * 0.54, radius * 1.08, radius * 1.08)
    gradient(cg, glass, [color.withAlphaComponent(0.76), NSColor(calibratedRed: 0.08, green: 0.12, blue: 0.18, alpha: 0.74), NSColor(calibratedWhite: 0, alpha: 0.58)], CGPoint(x: glass.minX, y: glass.minY), CGPoint(x: glass.maxX, y: glass.maxY))
    cg.setStrokeColor(color.withAlphaComponent(0.74).cgColor)
    cg.setLineWidth(4)
    cg.strokeEllipse(in: glass)
    cg.setFillColor(NSColor.white.withAlphaComponent(0.28).cgColor)
    cg.fillEllipse(in: rect(center.x - radius * 0.18, center.y - radius * 0.34, radius * 0.22, radius * 0.22))
}

func shutter(_ cg: CGContext, center: CGPoint, radius: CGFloat) {
    cg.setFillColor(NSColor.white.withAlphaComponent(0.78).cgColor)
    cg.fillEllipse(in: rect(center.x - radius, center.y - radius, radius * 2, radius * 2))
    cg.setFillColor(NSColor.black.withAlphaComponent(0.10).cgColor)
    cg.fillEllipse(in: rect(center.x - radius * 0.40, center.y - radius * 0.40, radius * 0.80, radius * 0.80))
    cg.setStrokeColor(NSColor.white.withAlphaComponent(0.52).cgColor)
    cg.setLineWidth(5)
    cg.strokeEllipse(in: rect(center.x - radius + 10, center.y - radius + 10, (radius - 10) * 2, (radius - 10) * 2))
}

func word(_ cg: CGContext, _ text: String, _ r: CGRect, size: CGFloat, alpha: CGFloat = 0.82) {
    let p = NSMutableParagraphStyle()
    p.alignment = .center
    NSString(string: text).draw(in: r, withAttributes: [
        .font: NSFont.systemFont(ofSize: size, weight: .heavy),
        .foregroundColor: NSColor.white.withAlphaComponent(alpha),
        .kern: 5,
        .paragraphStyle: p
    ])
}

func icon(_ index: Int, _ cg: CGContext) {
    baseGradient(cg, variant: index)
    switch index {
    case 1:
        lens(cg, center: CGPoint(x: 512, y: 512), radius: 192)
    case 2:
        roundedStroke(cg, rect(254, 258, 516, 516), radius: 120, color: C.glass, width: 12)
        lens(cg, center: CGPoint(x: 512, y: 512), radius: 154)
    case 3:
        shutter(cg, center: CGPoint(x: 512, y: 510), radius: 176)
        word(cg, "LUMA", rect(270, 722, 484, 80), size: 54, alpha: 0.58)
    case 4:
        for i in 0..<7 {
            let y = CGFloat(314 + i * 64)
            let w = CGFloat(580 - abs(3 - i) * 44)
            fillRounded(cg, rect(512 - w / 2, y, w, i == 3 ? 18 : 12), radius: 8, color: i == 3 ? C.cyan.withAlphaComponent(0.80) : NSColor.white.withAlphaComponent(0.22))
        }
    case 5:
        fillRounded(cg, rect(230, 230, 564, 564), radius: 118, color: NSColor.black.withAlphaComponent(0.12))
        roundedStroke(cg, rect(230, 230, 564, 564), radius: 118, color: NSColor.white.withAlphaComponent(0.24), width: 6)
        lens(cg, center: CGPoint(x: 512, y: 512), radius: 132)
        shutter(cg, center: CGPoint(x: 512, y: 742), radius: 56)
    case 6:
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 512, y: 222))
        path.addLine(to: CGPoint(x: 764, y: 658))
        path.addLine(to: CGPoint(x: 260, y: 658))
        path.closeSubpath()
        cg.saveGState()
        cg.addPath(path)
        cg.clip()
        gradient(cg, rect(260, 222, 504, 436), [NSColor.white.withAlphaComponent(0.70), C.cyan.withAlphaComponent(0.44), C.plum.withAlphaComponent(0.62)], CGPoint(x: 260, y: 222), CGPoint(x: 764, y: 658))
        cg.restoreGState()
        cg.addPath(path)
        cg.setStrokeColor(NSColor.white.withAlphaComponent(0.32).cgColor)
        cg.setLineWidth(6)
        cg.strokePath()
    case 7:
        fillRounded(cg, rect(250, 212, 524, 600), radius: 84, color: NSColor.white.withAlphaComponent(0.16))
        fillRounded(cg, rect(314, 292, 396, 376), radius: 58, color: NSColor.black.withAlphaComponent(0.18))
        lens(cg, center: CGPoint(x: 512, y: 480), radius: 126, color: NSColor(calibratedRed: 0.96, green: 0.68, blue: 0.38, alpha: 1))
    case 8:
        for x in stride(from: 298, through: 726, by: 86) {
            cg.setStrokeColor(NSColor.white.withAlphaComponent(0.20).cgColor)
            cg.setLineWidth(3)
            cg.move(to: CGPoint(x: CGFloat(x), y: 276))
            cg.addLine(to: CGPoint(x: CGFloat(x), y: 748))
            cg.strokePath()
        }
        for y in stride(from: 276, through: 748, by: 86) {
            cg.setStrokeColor(NSColor.white.withAlphaComponent(0.20).cgColor)
            cg.setLineWidth(3)
            cg.move(to: CGPoint(x: 298, y: CGFloat(y)))
            cg.addLine(to: CGPoint(x: 726, y: CGFloat(y)))
            cg.strokePath()
        }
        lens(cg, center: CGPoint(x: 512, y: 512), radius: 118)
    case 9:
        word(cg, "L", rect(300, 250, 424, 360), size: 300, alpha: 0.74)
        roundedStroke(cg, rect(300, 250, 424, 424), radius: 112, color: NSColor.white.withAlphaComponent(0.25), width: 8)
        fillRounded(cg, rect(338, 702, 348, 18), radius: 9, color: C.cyan.withAlphaComponent(0.80))
    default:
        fillRounded(cg, rect(216, 246, 592, 470), radius: 92, color: NSColor.black.withAlphaComponent(0.14))
        roundedStroke(cg, rect(216, 246, 592, 470), radius: 92, color: NSColor.white.withAlphaComponent(0.28), width: 7)
        for i in 0..<3 {
            fillRounded(cg, rect(320, CGFloat(390 + i * 78), 384, 16), radius: 8, color: i == 1 ? C.cyan.withAlphaComponent(0.86) : NSColor.white.withAlphaComponent(0.30))
        }
        word(cg, "LUMA", rect(300, 726, 424, 78), size: 52, alpha: 0.68)
    }
}

func render(_ draw: (CGContext) -> Void) -> NSImage {
    let image = NSImage(size: size)
    image.lockFocus()
    let cg = NSGraphicsContext.current!.cgContext
    cg.setAllowsAntialiasing(true)
    cg.setShouldAntialias(true)
    cg.interpolationQuality = .high
    draw(cg)
    image.unlockFocus()
    return image
}

func save(_ image: NSImage, _ url: URL) throws {
    guard let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "LumaGradientIcons", code: 1)
    }
    try data.write(to: url, options: .atomic)
}

var images: [NSImage] = []
for i in 1...10 {
    let image = render { icon(i, $0) }
    images.append(image)
    try save(image, outputDir.appendingPathComponent(String(format: "appleicon-inspired-%02d.png", i)))
}

let overview = NSImage(size: CGSize(width: 2048, height: 1536))
overview.lockFocus()
let cg = NSGraphicsContext.current!.cgContext
gradient(cg, rect(0, 0, 2048, 1536), [NSColor(calibratedRed: 0.012, green: 0.014, blue: 0.018, alpha: 1), NSColor(calibratedRed: 0.03, green: 0.026, blue: 0.04, alpha: 1)], .zero, CGPoint(x: 2048, y: 1536))
for (idx, image) in images.enumerated() {
    let col = idx % 5
    let row = idx / 5
    let target = rect(CGFloat(72 + col * 390), CGFloat(118 + row * 640), 300, 300)
    image.draw(in: target)
    word(cg, String(format: "%02d", idx + 1), rect(target.minX, target.maxY + 20, target.width, 52), size: 36, alpha: 0.72)
}
overview.unlockFocus()
try save(overview, outputDir.appendingPathComponent("appleicon-inspired-overview.png"))

print("Generated 10 Apple-icon-inspired Luma icons in \(outputDir.path)")
