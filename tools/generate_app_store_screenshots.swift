import AppKit
import Foundation

private let projectRoot = URL(fileURLWithPath: "/Users/kyriehan/Desktop/vibe_coding")
private let screenshotRoot = projectRoot.appendingPathComponent("LumaIOS/app-store-screenshots")
private let rawUIURL = screenshotRoot.appendingPathComponent("raw/real-01-launch.png")
private let outputDir = screenshotRoot.appendingPathComponent("final")
private let canvasSize = CGSize(width: 1242, height: 2688)

private struct AppStoreShot {
    let filename: String
    let eyebrow: String
    let title: String
    let subtitle: String
    let mode: Mode
}

private enum Mode {
    case live
    case filters
    case intensity
    case save
    case pro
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
    guard
        let tiff = image.tiffRepresentation,
        let bitmap = NSBitmapImageRep(data: tiff),
        let data = bitmap.representation(using: .png, properties: [:])
    else {
        throw NSError(domain: "LumaScreenshots", code: 1)
    }
    try data.write(to: url)
}

private func drawImageCover(_ image: NSImage, in rect: CGRect, alpha: CGFloat = 1) {
    image.draw(in: yFlip(rect), from: .zero, operation: .sourceOver, fraction: alpha)
}

private func drawRealPhoneUI(_ realUI: NSImage) {
    // The simulator screenshot is 1290x2796. Crop evenly to the 6.5-inch App Store size.
    let source = CGRect(x: 24, y: 54, width: 1242, height: 2688)
    realUI.draw(
        in: yFlip(CGRect(x: 0, y: 0, width: canvasSize.width, height: canvasSize.height)),
        from: source,
        operation: .sourceOver,
        fraction: 1
    )
}

private func dimBackground() {
    roundedRect(CGRect(x: 0, y: 0, width: canvasSize.width, height: canvasSize.height), radius: 0, fill: NSColor.black.withAlphaComponent(0.18))
}

private func drawHeader(_ shot: AppStoreShot) {
    roundedRect(CGRect(x: 0, y: 0, width: canvasSize.width, height: 360), radius: 0, fill: NSColor.black.withAlphaComponent(0.74))
    drawText(shot.eyebrow, in: CGRect(x: 62, y: 78, width: 760, height: 34), size: 22, weight: .bold, color: NSColor(hex: 0x9dfff5))
    drawText(shot.title, in: CGRect(x: 62, y: 124, width: 1090, height: 128), size: 58, weight: .heavy, color: NSColor(hex: 0xf2fffd))
    drawText(shot.subtitle, in: CGRect(x: 64, y: 258, width: 1020, height: 70), size: 27, weight: .semibold, color: NSColor.white.withAlphaComponent(0.82))
}

private func drawFilterPickerOverlay() {
    let panel = CGRect(x: 96, y: 1020, width: 1050, height: 690)
    roundedRect(panel, radius: 52, fill: NSColor(hex: 0x121717, alpha: 0.94))
    strokeRoundedRect(panel, radius: 52, color: NSColor.white.withAlphaComponent(0.09), width: 1.5)

    let filters = [
        ("Sunfade 200", "10 LEFT", false),
        ("Amber Gate", "BUY PRO", true),
        ("Cherry Pop", "BUY PRO", true),
        ("Blue Motel", "FREE", false),
        ("Metro Flash", "BUY PRO", true),
        ("Silver Mist", "BUY PRO", true)
    ]

    for (index, filter) in filters.enumerated() {
        let col = index % 2
        let row = index / 2
        let card = CGRect(x: panel.minX + 54 + CGFloat(col) * 494, y: panel.minY + 92 + CGFloat(row) * 168, width: 440, height: 126)
        roundedRect(card, radius: 28, fill: filter.2 ? NSColor(hex: 0x201514, alpha: 0.94) : NSColor(hex: 0x132423, alpha: 0.94))
        strokeRoundedRect(card, radius: 28, color: NSColor.white.withAlphaComponent(0.06))
        drawText(filter.0, in: CGRect(x: card.minX + 26, y: card.minY + 24, width: card.width - 52, height: 38), size: 28, weight: .heavy, color: NSColor.white.withAlphaComponent(0.90))
        drawText(filter.1, in: CGRect(x: card.minX + 28, y: card.minY + 76, width: card.width - 56, height: 28), size: 18, weight: .bold, color: filter.2 ? NSColor(hex: 0xff8f78) : NSColor(hex: 0x9dfff5))
    }
}

private func drawSaveOverlay() {
    let toast = CGRect(x: 302, y: 1068, width: 638, height: 132)
    roundedRect(toast, radius: 40, fill: NSColor.black.withAlphaComponent(0.70))
    strokeRoundedRect(toast, radius: 40, color: NSColor.white.withAlphaComponent(0.12))
    drawText("Saved to Photos", in: CGRect(x: toast.minX + 58, y: toast.minY + 42, width: toast.width - 116, height: 44), size: 34, weight: .heavy, color: NSColor.white, alignment: .center)
}

private func drawProOverlay() {
    roundedRect(CGRect(x: 0, y: 0, width: canvasSize.width, height: canvasSize.height), radius: 0, fill: NSColor.black.withAlphaComponent(0.58))

    let modal = CGRect(x: 110, y: 760, width: 1022, height: 860)
    roundedRect(modal, radius: 54, fill: NSColor(hex: 0x202525, alpha: 0.96))
    strokeRoundedRect(modal, radius: 54, color: NSColor.white.withAlphaComponent(0.12), width: 1.5)

    drawText("×", in: CGRect(x: modal.maxX - 94, y: modal.minY + 54, width: 54, height: 58), size: 64, weight: .light, color: NSColor.white.withAlphaComponent(0.78), alignment: .center)
    drawText("Luma Pro 永久会员", in: CGRect(x: modal.minX + 62, y: modal.minY + 116, width: modal.width - 124, height: 70), size: 50, weight: .heavy, color: NSColor(hex: 0xd7fffa), alignment: .center)
    drawText("一次购买，永久解锁全部高级滤镜。", in: CGRect(x: modal.minX + 92, y: modal.minY + 214, width: modal.width - 184, height: 48), size: 30, weight: .bold, color: NSColor.white.withAlphaComponent(0.78), alignment: .center)

    let benefits = "包含：\n- 全部 Pro 滤镜\n- 不限次数 Pro 滤镜拍摄\n- 高清照片保存\n- 可恢复购买"
    drawText(benefits, in: CGRect(x: modal.minX + 96, y: modal.minY + 336, width: modal.width - 192, height: 260), size: 33, weight: .bold, color: NSColor.white.withAlphaComponent(0.90))

    let button = CGRect(x: modal.minX + 92, y: modal.minY + 624, width: modal.width - 184, height: 110)
    roundedRect(button, radius: 44, fill: NSColor(hex: 0xa8fff6))
    drawText("永久解锁 ¥3.00", in: CGRect(x: button.minX, y: button.minY + 34, width: button.width, height: 44), size: 34, weight: .heavy, color: NSColor(hex: 0x061010), alignment: .center)
    drawText("恢复购买", in: CGRect(x: modal.minX + 92, y: modal.minY + 770, width: modal.width - 184, height: 42), size: 31, weight: .bold, color: NSColor.white.withAlphaComponent(0.76), alignment: .center)
}

private func render(_ shot: AppStoreShot, realUI: NSImage) -> NSImage {
    let image = NSImage(size: canvasSize)
    image.lockFocus()
    NSColor.black.setFill()
    NSRect(origin: .zero, size: canvasSize).fill()

    drawRealPhoneUI(realUI)
    dimBackground()

    switch shot.mode {
    case .filters:
        drawFilterPickerOverlay()
    case .save:
        drawSaveOverlay()
    case .pro:
        drawProOverlay()
    case .live, .intensity:
        break
    }

    drawHeader(shot)
    image.unlockFocus()
    return image
}

try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

guard let realUI = NSImage(contentsOf: rawUIURL) else {
    fatalError("Missing raw simulator screenshot at \(rawUIURL.path)")
}

private let shots = [
    AppStoreShot(
        filename: "01-live-camera-filters.png",
        eyebrow: "LUMA FILTER CAM",
        title: "Live filters while you shoot",
        subtitle: "Preview film-inspired looks before every capture.",
        mode: .live
    ),
    AppStoreShot(
        filename: "02-filter-library.png",
        eyebrow: "FILTER LIBRARY",
        title: "Free and Pro looks in one picker",
        subtitle: "Browse cinematic filters and unlock premium styles when you are ready.",
        mode: .filters
    ),
    AppStoreShot(
        filename: "03-intensity-control.png",
        eyebrow: "FINE CONTROL",
        title: "Tune each filter from 0 to 1",
        subtitle: "Adjust the strength with a precise control that keeps every look usable.",
        mode: .intensity
    ),
    AppStoreShot(
        filename: "04-high-quality-saves.png",
        eyebrow: "LOCAL EXPORT",
        title: "Save polished high-quality photos",
        subtitle: "Capture or import locally, then save the finished image to Photos.",
        mode: .save
    ),
    AppStoreShot(
        filename: "05-luma-pro-lifetime.png",
        eyebrow: "LUMA PRO LIFETIME",
        title: "Unlock Pro filters forever",
        subtitle: "A one-time purchase unlocks premium filters and unlimited Pro captures.",
        mode: .pro
    )
]

for shot in shots {
    try savePNG(render(shot, realUI: realUI), to: outputDir.appendingPathComponent(shot.filename))
}

try savePNG(
    render(
        AppStoreShot(
            filename: "iap-review-screenshot.png",
            eyebrow: "IAP REVIEW",
            title: "Luma Pro Lifetime",
            subtitle: "One-time purchase with Restore Purchases visible for App Review.",
            mode: .pro
        ),
        realUI: realUI
    ),
    to: outputDir.appendingPathComponent("iap-review-screenshot.png")
)

print("Generated final screenshots in \(outputDir.path)")
