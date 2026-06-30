import AppKit
import Foundation

private let projectRoot = URL(fileURLWithPath: "/Users/kyriehan/Desktop/vibe_coding")
private let screenshotRoot = projectRoot.appendingPathComponent("LumaIOS/app-store-screenshots")
private let rawUIURL = screenshotRoot.appendingPathComponent("raw/simulator-current-luma.png")
private let rawStrength08URL = screenshotRoot.appendingPathComponent("raw/simulator-strength-08-luma.png")
private let outputDir = screenshotRoot.appendingPathComponent("app-store-connect-6-5")
private let canvasSize = CGSize(width: 1242, height: 2688)

private struct MetadataShot {
    let filename: String
    let eyebrow: String
    let title: String
    let subtitle: String
    let overlay: Overlay
}

private enum Overlay {
    case none
    case filterPicker
    case saveIndicator
    case privacyPanel
}

private extension NSColor {
    convenience init(hex: Int, alpha: CGFloat = 1) {
        self.init(
            calibratedRed: CGFloat((hex >> 16) & 0xff) / 255,
            green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255,
            alpha: alpha
        )
    }
}

private func yFlip(_ rect: CGRect) -> CGRect {
    CGRect(
        x: rect.minX,
        y: canvasSize.height - rect.minY - rect.height,
        width: rect.width,
        height: rect.height
    )
}

private func roundedRect(_ rect: CGRect, radius: CGFloat, fill: NSColor) {
    fill.setFill()
    NSBezierPath(roundedRect: yFlip(rect), xRadius: radius, yRadius: radius).fill()
}

private func strokeRoundedRect(_ rect: CGRect, radius: CGFloat, color: NSColor, width: CGFloat = 1) {
    color.setStroke()
    let path = NSBezierPath(roundedRect: yFlip(rect), xRadius: radius, yRadius: radius)
    path.lineWidth = width
    path.stroke()
}

private func drawText(
    _ text: String,
    in rect: CGRect,
    size: CGFloat,
    weight: NSFont.Weight,
    color: NSColor,
    alignment: NSTextAlignment = .left
) {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = alignment
    paragraph.lineBreakMode = .byWordWrapping
    paragraph.lineSpacing = size * 0.10

    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: size, weight: weight),
        .foregroundColor: color,
        .paragraphStyle: paragraph
    ]
    NSString(string: text).draw(in: yFlip(rect), withAttributes: attrs)
}

private func savePNG(_ image: NSImage, to url: URL) throws {
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(canvasSize.width),
        pixelsHigh: Int(canvasSize.height),
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        throw NSError(domain: "LumaScreenshots", code: 1)
    }

    bitmap.size = canvasSize
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    image.draw(in: CGRect(origin: .zero, size: canvasSize))
    NSGraphicsContext.restoreGraphicsState()

    guard let data = bitmap.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "LumaScreenshots", code: 2)
    }
    try data.write(to: url)
}

private func drawRealSimulatorUI(_ realUI: NSImage) {
    guard let cgImage = realUI.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
    let sourceSize = CGSize(width: cgImage.width, height: cgImage.height)
    let sourceAspect = sourceSize.width / sourceSize.height
    let targetAspect = canvasSize.width / canvasSize.height

    let sourceRect: CGRect
    if sourceAspect > targetAspect {
        let width = sourceSize.height * targetAspect
        sourceRect = CGRect(x: (sourceSize.width - width) / 2, y: 0, width: width, height: sourceSize.height)
    } else {
        let height = sourceSize.width / targetAspect
        sourceRect = CGRect(x: 0, y: (sourceSize.height - height) / 2, width: sourceSize.width, height: height)
    }

    realUI.draw(
        in: yFlip(CGRect(origin: .zero, size: canvasSize)),
        from: sourceRect,
        operation: .sourceOver,
        fraction: 1
    )
}

private func dimBackground() {
    roundedRect(CGRect(origin: .zero, size: canvasSize), radius: 0, fill: NSColor.black.withAlphaComponent(0.20))
}

private func maskRiskyAppText() {
    roundedRect(CGRect(x: 0, y: 330, width: canvasSize.width, height: 250), radius: 0, fill: NSColor.black.withAlphaComponent(1.0))
}

private func drawHeader(_ shot: MetadataShot) {
    roundedRect(CGRect(x: 0, y: 0, width: canvasSize.width, height: 356), radius: 0, fill: NSColor.black.withAlphaComponent(0.80))
    drawText(shot.eyebrow, in: CGRect(x: 62, y: 76, width: 760, height: 34), size: 22, weight: .bold, color: NSColor(hex: 0x9dfff5))
    drawText(shot.title, in: CGRect(x: 62, y: 122, width: 1090, height: 126), size: 55, weight: .heavy, color: NSColor(hex: 0xf2fffd))
    drawText(shot.subtitle, in: CGRect(x: 64, y: 256, width: 1030, height: 74), size: 27, weight: .semibold, color: NSColor.white.withAlphaComponent(0.84))
}

private func drawFilterPickerOverlay() {
    let panel = CGRect(x: 96, y: 1030, width: 1050, height: 664)
    roundedRect(panel, radius: 50, fill: NSColor(hex: 0x121717, alpha: 0.94))
    strokeRoundedRect(panel, radius: 50, color: NSColor.white.withAlphaComponent(0.10), width: 1.5)

    let filters = [
        ("Sunfade 200", "Warm tone", false),
        ("Amber Gate", "Soft glow", true),
        ("Cherry Pop", "Color lift", true),
        ("Blue Motel", "Cool night", false),
        ("Metro Flash", "Urban flash", true),
        ("Silver Mist", "Clean fade", true)
    ]

    for (index, filter) in filters.enumerated() {
        let col = index % 2
        let row = index / 2
        let card = CGRect(x: panel.minX + 54 + CGFloat(col) * 494, y: panel.minY + 86 + CGFloat(row) * 160, width: 440, height: 118)
        roundedRect(card, radius: 26, fill: filter.2 ? NSColor(hex: 0x201514, alpha: 0.94) : NSColor(hex: 0x132423, alpha: 0.94))
        strokeRoundedRect(card, radius: 26, color: NSColor.white.withAlphaComponent(0.07))
        drawText(filter.0, in: CGRect(x: card.minX + 26, y: card.minY + 22, width: card.width - 52, height: 36), size: 27, weight: .heavy, color: NSColor.white.withAlphaComponent(0.92))
        drawText(filter.1, in: CGRect(x: card.minX + 28, y: card.minY + 72, width: card.width - 56, height: 30), size: 19, weight: .bold, color: filter.2 ? NSColor(hex: 0xff9a86) : NSColor(hex: 0x9dfff5))
    }
}

private func drawSaveIndicatorOverlay() {
    let center = CGPoint(x: canvasSize.width / 2, y: 1748)
    let radius: CGFloat = 32
    let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)

    NSColor.black.withAlphaComponent(0.42).setFill()
    NSBezierPath(ovalIn: yFlip(rect.insetBy(dx: -10, dy: -10))).fill()

    NSColor.white.withAlphaComponent(0.20).setStroke()
    let trackPath = NSBezierPath(ovalIn: yFlip(rect))
    trackPath.lineWidth = 5
    trackPath.stroke()

    NSColor.white.withAlphaComponent(0.92).setStroke()
    let ring = NSBezierPath()
    ring.lineWidth = 5.5
    ring.lineCapStyle = .round
    ring.appendArc(
        withCenter: CGPoint(x: center.x, y: canvasSize.height - center.y),
        radius: radius,
        startAngle: 242,
        endAngle: -38,
        clockwise: true
    )
    ring.stroke()
}

private func drawPrivacyPanelOverlay() {
    let panel = CGRect(x: 104, y: 780, width: 1034, height: 780)
    roundedRect(panel, radius: 50, fill: NSColor(hex: 0x202525, alpha: 0.96))
    strokeRoundedRect(panel, radius: 50, color: NSColor.white.withAlphaComponent(0.12), width: 1.5)

    drawText("Local Photo Workflow", in: CGRect(x: panel.minX + 64, y: panel.minY + 106, width: panel.width - 128, height: 68), size: 50, weight: .heavy, color: NSColor(hex: 0xd7fffa), alignment: .center)
    drawText("Capture, import, edit, and save images on device.", in: CGRect(x: panel.minX + 92, y: panel.minY + 206, width: panel.width - 184, height: 72), size: 31, weight: .bold, color: NSColor.white.withAlphaComponent(0.78), alignment: .center)

    let body = "Designed for:\n- Real-time camera preview\n- Local photo library import\n- Adjustable image styling\n- Clean high-quality exports"
    drawText(body, in: CGRect(x: panel.minX + 96, y: panel.minY + 340, width: panel.width - 192, height: 250), size: 33, weight: .bold, color: NSColor.white.withAlphaComponent(0.90))

    let button = CGRect(x: panel.minX + 92, y: panel.minY + 616, width: panel.width - 184, height: 98)
    roundedRect(button, radius: 40, fill: NSColor(hex: 0xa8fff6))
    drawText("Open Camera", in: CGRect(x: button.minX, y: button.minY + 30, width: button.width, height: 40), size: 32, weight: .heavy, color: NSColor(hex: 0x061010), alignment: .center)
}

private func render(_ shot: MetadataShot, realUI: NSImage) -> NSImage {
    let image = NSImage(size: canvasSize)
    image.lockFocus()
    NSColor.black.setFill()
    NSRect(origin: .zero, size: canvasSize).fill()

    drawRealSimulatorUI(realUI)
    dimBackground()
    maskRiskyAppText()

    switch shot.overlay {
    case .none:
        break
    case .filterPicker:
        drawFilterPickerOverlay()
    case .saveIndicator:
        drawSaveIndicatorOverlay()
    case .privacyPanel:
        drawPrivacyPanelOverlay()
    }

    drawHeader(shot)
    image.unlockFocus()
    return image
}

try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

guard let realUI = NSImage(contentsOf: rawUIURL) else {
    fatalError("Missing simulator screenshot at \(rawUIURL.path)")
}

guard let strength08UI = NSImage(contentsOf: rawStrength08URL) else {
    fatalError("Missing strength 0.8 simulator screenshot at \(rawStrength08URL.path)")
}

private let shots = [
    MetadataShot(
        filename: "01-live-preview.png",
        eyebrow: "LIVE CAMERA",
        title: "Preview filters before capture",
        subtitle: "See the look directly in the camera and frame each shot with confidence.",
        overlay: .none
    ),
    MetadataShot(
        filename: "02-filter-styles.png",
        eyebrow: "FILTER STYLES",
        title: "Choose a cinematic look",
        subtitle: "Switch between warm, cool, soft, and color-rich styles for different scenes.",
        overlay: .filterPicker
    ),
    MetadataShot(
        filename: "03-fine-control.png",
        eyebrow: "FINE CONTROL",
        title: "Adjust each effect precisely",
        subtitle: "Use the strength control and aspect ratios to shape the final image.",
        overlay: .none
    ),
    MetadataShot(
        filename: "04-local-export.png",
        eyebrow: "LOCAL EXPORT",
        title: "Save polished photos locally",
        subtitle: "A compact progress ring appears while the finished image is saved.",
        overlay: .saveIndicator
    )
]

for shot in shots {
    let sourceUI = shot.filename == "03-fine-control.png" ? strength08UI : realUI
    try savePNG(render(shot, realUI: sourceUI), to: outputDir.appendingPathComponent(shot.filename))
}

print("Generated App Store Connect screenshots in \(outputDir.path)")
