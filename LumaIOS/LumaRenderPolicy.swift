import Foundation

enum FilterIntensityMapping {
    static func effectiveIntensity(for value: Float) -> Float {
        let clamped = max(0, min(1, value))
        return Float(pow(Double(clamped), 0.42))
    }
}

enum PhotoExportEncoding {
    static let fileExtension = "jpg"
    static let uniformTypeIdentifier = "public.jpeg"
    static let compressionQuality = 0.98

    static func shouldUseDirectCoreImageEncoding(needsOverlayRendering: Bool) -> Bool {
        !needsOverlayRendering
    }
}

enum CameraCapturePolicy {
    static func shouldUsePreviewFallback(
        hasActivePhotoConnection: Bool,
        hasPreviewFrame: Bool
    ) -> Bool {
        !hasActivePhotoConnection && hasPreviewFrame
    }
}

enum CameraFlashPolicy {
    static func isFlashButtonEnabled(canToggleTorch: Bool) -> Bool {
        canToggleTorch
    }
}

enum ProPurchasePolicy {
    enum LifetimePriceSource: Equatable {
        case storeKitDisplayPrice
    }

    static let lifetimeProductID = "com.kyriehan.luma.pro.lifetime"
    static let lifetimePriceSource = LifetimePriceSource.storeKitDisplayPrice

    static func isLifetimeProductID(_ productID: String) -> Bool {
        productID == lifetimeProductID
    }

    static func purchaseTitle(displayPrice: String, isChinese: Bool) -> String {
        isChinese ? "永久解锁 \(displayPrice)" : "Unlock Forever \(displayPrice)"
    }
}

enum ProPurchaseModalLayout {
    static let horizontalInset: Double = 22
    static let centerYOffsetRatio: Double = -0.08

    static func normalizedCenterY() -> Double {
        0.5 + centerYOffsetRatio
    }
}

struct FilterIntensityMemory {
    let defaultValue: Int
    let range: ClosedRange<Int>

    private var values: [String: Int] = [:]

    init(defaultValue: Int, range: ClosedRange<Int>) {
        self.defaultValue = min(max(defaultValue, range.lowerBound), range.upperBound)
        self.range = range
    }

    func value(for filterID: String) -> Int {
        values[filterID] ?? defaultValue
    }

    mutating func setValue(_ value: Int, for filterID: String) {
        values[filterID] = min(max(value, range.lowerBound), range.upperBound)
    }
}

enum StatusToastLayout {
    static let horizontalInsetRatio = 0.08
    static let maximumWidthRatio = 0.84
    static let centerYOffsetRatio = -0.04
    static let minimumTouchControlGapRatio = 0.12

    static func normalizedCenterY() -> Double {
        0.5 + centerYOffsetRatio
    }
}

enum FilterBadgeAccessState: Equatable {
    case proUser
    case free
    case trial(remaining: Int)
    case locked
}

enum FilterBadgeVisualStyle: Equatable {
    case pill
    case plainText
}

struct FilterBadgeInsets: Equatable {
    let top: Double
    let left: Double
    let bottom: Double
    let right: Double
}

enum FilterBadgeLayout {
    static let horizontalSpacing: Double = 2

    static func style(for state: FilterBadgeAccessState) -> FilterBadgeVisualStyle {
        switch state {
        case .proUser, .free, .trial, .locked:
            .plainText
        }
    }

    static func contentInsets(for state: FilterBadgeAccessState) -> FilterBadgeInsets {
        switch style(for: state) {
        case .pill:
            FilterBadgeInsets(top: 4, left: 9, bottom: 4, right: 9)
        case .plainText:
            // Keep a little trailing room so Chinese glyphs do not clip against the label bounds.
            FilterBadgeInsets(top: 0, left: 2, bottom: 0, right: 4)
        }
    }

    static func verticalOffset(for state: FilterBadgeAccessState) -> Double {
        switch state {
        case .proUser, .free, .trial, .locked:
            -2
        }
    }
}
