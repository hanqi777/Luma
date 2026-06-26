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

    static func shouldAllowShutterPress(
        hasPhotoLibraryPermission: Bool,
        canUseSelectedFilter: Bool
    ) -> Bool {
        hasPhotoLibraryPermission && canUseSelectedFilter
    }
}

enum CameraSaveIndicatorLayout {
    static let lineWidth: Double = 1.8

    static func diameter(forViewWidth viewWidth: Double, viewHeight: Double) -> Double {
        let base = min(viewWidth, viewHeight) * 0.072
        return min(max(base, 24), 28)
    }
}

enum CameraFlashPolicy {
    static func isFlashButtonEnabled(canToggleTorch: Bool) -> Bool {
        canToggleTorch
    }
}

struct CameraFocusPoint: Equatable {
    let x: Double
    let y: Double
}

enum CameraFocusPolicy {
    static func normalizedCameraPoint(
        tapX: Double,
        tapY: Double,
        viewWidth: Double,
        viewHeight: Double,
        isMirrored: Bool
    ) -> CameraFocusPoint {
        guard viewWidth > 0, viewHeight > 0 else {
            return CameraFocusPoint(x: 0.5, y: 0.5)
        }

        let rawX = min(max(tapX / viewWidth, 0), 1)
        let rawY = min(max(tapY / viewHeight, 0), 1)
        return CameraFocusPoint(x: isMirrored ? 1 - rawX : rawX, y: rawY)
    }
}

enum CameraExposurePolicy {
    static let pointsPerBiasStep: Double = 40

    static func bias(
        startBias: Double,
        verticalTranslation: Double,
        minimumBias: Double,
        maximumBias: Double
    ) -> Double {
        let lowerBound = min(minimumBias, maximumBias)
        let upperBound = max(minimumBias, maximumBias)
        let adjustedBias = startBias - verticalTranslation / pointsPerBiasStep
        return min(max(adjustedBias, lowerBound), upperBound)
    }
}

enum CameraExposureControlPolicy {
    static func shouldAdjustExposure(
        isFocusControlsVisible: Bool,
        isPickedStillImage: Bool
    ) -> Bool {
        isFocusControlsVisible && !isPickedStillImage
    }

    static func shouldBeginExposurePan(
        velocityX: Double,
        velocityY: Double,
        isFocusControlsVisible: Bool,
        isPickedStillImage: Bool
    ) -> Bool {
        guard shouldAdjustExposure(
            isFocusControlsVisible: isFocusControlsVisible,
            isPickedStillImage: isPickedStillImage
        ) else {
            return false
        }

        return abs(velocityY) > abs(velocityX)
    }
}

enum CameraExposureControlLayout {
    static let trackWidth: Double = 1.5

    static func trackHeight(forViewWidth viewWidth: Double, viewHeight: Double) -> Double {
        clamped(min(viewWidth, viewHeight) * 0.34, lower: 82, upper: 104)
    }

    private static func clamped(_ value: Double, lower: Double, upper: Double) -> Double {
        min(max(value, lower), upper)
    }
}

struct CameraFocusControlPlacement: Equatable {
    let focusCenter: CameraFocusPoint
    let exposureCenter: CameraFocusPoint
}

enum CameraFocusControlLayout {
    static func focusSize(forViewWidth viewWidth: Double, viewHeight: Double) -> Double {
        clamped(min(viewWidth, viewHeight) * 0.20, lower: 52, upper: 64)
    }

    static func exposureSize(forViewWidth viewWidth: Double, viewHeight: Double) -> Double {
        clamped(min(viewWidth, viewHeight) * 0.095, lower: 24, upper: 30)
    }

    static func exposureSpacing(forViewWidth viewWidth: Double, viewHeight: Double) -> Double {
        clamped(min(viewWidth, viewHeight) * 0.03, lower: 7, upper: 10)
    }

    static let edgeInset: Double = 8

    static func placement(
        tapX: Double,
        tapY: Double,
        viewWidth: Double,
        viewHeight: Double
    ) -> CameraFocusControlPlacement {
        guard viewWidth > 0, viewHeight > 0 else {
            return CameraFocusControlPlacement(
                focusCenter: CameraFocusPoint(x: 0, y: 0),
                exposureCenter: CameraFocusPoint(x: 0, y: 0)
            )
        }

        let focusSize = focusSize(forViewWidth: viewWidth, viewHeight: viewHeight)
        let exposureSize = exposureSize(forViewWidth: viewWidth, viewHeight: viewHeight)
        let exposureSpacing = exposureSpacing(forViewWidth: viewWidth, viewHeight: viewHeight)
        let trackHeight = CameraExposureControlLayout.trackHeight(forViewWidth: viewWidth, viewHeight: viewHeight)
        let focusHalf = focusSize / 2
        let exposureHalf = exposureSize / 2
        let trackHalf = trackHeight / 2
        let focusX = clamped(tapX, lower: focusHalf, upper: viewWidth - focusHalf)
        let focusY = clamped(tapY, lower: focusHalf, upper: viewHeight - focusHalf)
        let exposureVerticalHalf = max(exposureHalf, trackHalf)
        let exposureY = clamped(focusY, lower: exposureVerticalHalf + edgeInset, upper: viewHeight - exposureVerticalHalf - edgeInset)
        let rightExposureX = focusX + focusHalf + exposureHalf + exposureSpacing
        let leftExposureX = focusX - focusHalf - exposureHalf - exposureSpacing
        let exposureX: Double

        if rightExposureX + exposureHalf + edgeInset <= viewWidth {
            exposureX = rightExposureX
        } else if leftExposureX - exposureHalf - edgeInset >= 0 {
            exposureX = leftExposureX
        } else {
            exposureX = clamped(rightExposureX, lower: exposureHalf + edgeInset, upper: viewWidth - exposureHalf - edgeInset)
        }

        return CameraFocusControlPlacement(
            focusCenter: CameraFocusPoint(x: focusX, y: focusY),
            exposureCenter: CameraFocusPoint(x: exposureX, y: exposureY)
        )
    }

    static func isFullyVisible(
        placement: CameraFocusControlPlacement,
        viewWidth: Double,
        viewHeight: Double
    ) -> Bool {
        let focusHalf = focusSize(forViewWidth: viewWidth, viewHeight: viewHeight) / 2
        let exposureHalf = exposureSize(forViewWidth: viewWidth, viewHeight: viewHeight) / 2
        let trackHalf = CameraExposureControlLayout.trackHeight(forViewWidth: viewWidth, viewHeight: viewHeight) / 2
        return placement.focusCenter.x - focusHalf >= 0
            && placement.focusCenter.x + focusHalf <= viewWidth
            && placement.focusCenter.y - focusHalf >= 0
            && placement.focusCenter.y + focusHalf <= viewHeight
            && placement.exposureCenter.x - exposureHalf >= 0
            && placement.exposureCenter.x + exposureHalf <= viewWidth
            && placement.exposureCenter.y - trackHalf >= 0
            && placement.exposureCenter.y + trackHalf <= viewHeight
    }

    private static func clamped(_ value: Double, lower: Double, upper: Double) -> Double {
        guard lower <= upper else {
            return (lower + upper) / 2
        }
        return min(max(value, lower), upper)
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
