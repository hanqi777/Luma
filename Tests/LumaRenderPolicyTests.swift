import Foundation

@discardableResult
private func expect(_ condition: @autoclosure () -> Bool, _ message: String) -> Bool {
    if !condition() {
        print("FAIL: \(message)")
        exit(1)
    }
    return true
}

private func oldEffectiveIntensity(_ value: Float) -> Float {
    Float(pow(Double(max(0, min(1, value))), 0.82))
}

private final class MemoryDefaultsTrialUsageStore: TrialUsageStore {
    var usage: [String: Int]

    init(usage: [String: Int] = [:]) {
        self.usage = usage
    }

    func loadTrialUsage() -> [String: Int] {
        usage
    }

    func saveTrialUsage(_ usage: [String: Int]) {
        self.usage = usage
    }
}

@main
private enum LumaRenderPolicyTests {
    static func main() {
        let low = FilterIntensityMapping.effectiveIntensity(for: 0.1)
        let middle = FilterIntensityMapping.effectiveIntensity(for: 0.5)
        let high = FilterIntensityMapping.effectiveIntensity(for: 0.9)

        expect(FilterIntensityMapping.effectiveIntensity(for: -0.3) == 0, "intensity clamps below 0")
        expect(FilterIntensityMapping.effectiveIntensity(for: 1.7) == 1, "intensity clamps above 1")
        expect(low > oldEffectiveIntensity(0.1), "low intensity is stronger than the previous curve")
        expect(middle > oldEffectiveIntensity(0.5), "middle intensity is stronger than the previous curve")
        expect(high > oldEffectiveIntensity(0.9), "high intensity is stronger than the previous curve")
        expect(low >= 0.28, "low intensity is visibly stronger")
        expect(middle >= 0.72, "middle intensity has obvious filter character")
        expect(middle < 0.82, "middle intensity stays controlled")

        expect(PhotoExportEncoding.fileExtension == "jpg", "export uses JPEG extension")
        expect(PhotoExportEncoding.uniformTypeIdentifier == "public.jpeg", "export uses JPEG UTI")
        expect(PhotoExportEncoding.compressionQuality >= 0.97, "export keeps very high JPEG quality")
        expect(PhotoExportEncoding.compressionQuality <= 0.99, "export avoids slow near-lossless compression")
        expect(PhotoExportEncoding.shouldUseDirectCoreImageEncoding(needsOverlayRendering: false), "standard photos use the direct Core Image encoder")
        expect(!PhotoExportEncoding.shouldUseDirectCoreImageEncoding(needsOverlayRendering: true), "framed photos keep the overlay renderer")
        expect(CameraCapturePolicy.shouldUsePreviewFallback(
            hasActivePhotoConnection: false,
            hasPreviewFrame: true
        ), "simulator capture can fall back to the current preview frame")
        expect(!CameraCapturePolicy.shouldUsePreviewFallback(
            hasActivePhotoConnection: true,
            hasPreviewFrame: true
        ), "active photo connections use real still capture")
        expect(!CameraCapturePolicy.shouldUsePreviewFallback(
            hasActivePhotoConnection: false,
            hasPreviewFrame: false
        ), "fallback requires a preview frame")
        expect(CameraCapturePolicy.shouldAllowShutterPress(
            hasPhotoLibraryPermission: true,
            canUseSelectedFilter: true
        ), "shutter remains available while previous photos save in the background")
        expect(!CameraCapturePolicy.shouldAllowShutterPress(
            hasPhotoLibraryPermission: false,
            canUseSelectedFilter: true
        ), "shutter requires photo library permission before capture")
        expect(!CameraCapturePolicy.shouldAllowShutterPress(
            hasPhotoLibraryPermission: true,
            canUseSelectedFilter: false
        ), "shutter requires entitlement for the selected filter")
        expect(CameraSaveIndicatorLayout.diameter(forViewWidth: 390, viewHeight: 844) == 28, "save indicator stays compact on standard phones")
        expect(CameraSaveIndicatorLayout.diameter(forViewWidth: 320, viewHeight: 568) == 24, "save indicator shrinks on compact phones")
        expect(CameraSaveIndicatorLayout.lineWidth <= 2, "save indicator uses a thin native-style stroke")
        expect(CameraFlashPolicy.isFlashButtonEnabled(canToggleTorch: true), "rear camera torch enables the flash button")
        expect(!CameraFlashPolicy.isFlashButtonEnabled(canToggleTorch: false), "front camera without torch disables the flash button")
        expect(CameraFocusPolicy.normalizedCameraPoint(
            tapX: 100,
            tapY: 50,
            viewWidth: 200,
            viewHeight: 100,
            isMirrored: false
        ) == CameraFocusPoint(x: 0.5, y: 0.5), "center tap focuses the center of the camera image")
        expect(CameraFocusPolicy.normalizedCameraPoint(
            tapX: 50,
            tapY: 50,
            viewWidth: 200,
            viewHeight: 100,
            isMirrored: true
        ) == CameraFocusPoint(x: 0.75, y: 0.5), "mirrored front camera taps flip the horizontal focus point")
        expect(CameraFocusPolicy.normalizedCameraPoint(
            tapX: -10,
            tapY: 120,
            viewWidth: 100,
            viewHeight: 100,
            isMirrored: false
        ) == CameraFocusPoint(x: 0, y: 1), "out of bounds taps clamp to the camera image")
        expect(CameraFocusPolicy.normalizedCameraPoint(
            tapX: 20,
            tapY: 30,
            viewWidth: 0,
            viewHeight: 100,
            isMirrored: false
        ) == CameraFocusPoint(x: 0.5, y: 0.5), "invalid view sizes focus the camera center")
        expect(CameraExposurePolicy.bias(
            startBias: 0,
            verticalTranslation: -40,
            minimumBias: -2,
            maximumBias: 2
        ) == 1, "dragging exposure upward increases brightness")
        expect(CameraExposurePolicy.bias(
            startBias: 0,
            verticalTranslation: 40,
            minimumBias: -2,
            maximumBias: 2
        ) == -1, "dragging exposure downward decreases brightness")
        expect(CameraExposurePolicy.bias(
            startBias: 1.5,
            verticalTranslation: -120,
            minimumBias: -2,
            maximumBias: 2
        ) == 2, "exposure brightness clamps to the device maximum")
        expect(CameraExposurePolicy.bias(
            startBias: -1.5,
            verticalTranslation: 120,
            minimumBias: -2,
            maximumBias: 2
        ) == -2, "exposure brightness clamps to the device minimum")
        expect(CameraExposureControlPolicy.shouldAdjustExposure(
            isFocusControlsVisible: true,
            isPickedStillImage: false
        ), "exposure swipes work while the focus controls are visible")
        expect(!CameraExposureControlPolicy.shouldAdjustExposure(
            isFocusControlsVisible: false,
            isPickedStillImage: false
        ), "exposure swipes stay inactive when the focus controls are hidden")
        expect(!CameraExposureControlPolicy.shouldAdjustExposure(
            isFocusControlsVisible: true,
            isPickedStillImage: true
        ), "exposure swipes stay inactive for picked still images")
        expect(CameraExposureControlPolicy.shouldBeginExposurePan(
            velocityX: 20,
            velocityY: 90,
            isFocusControlsVisible: true,
            isPickedStillImage: false
        ), "vertical swipes begin exposure adjustment")
        expect(!CameraExposureControlPolicy.shouldBeginExposurePan(
            velocityX: 90,
            velocityY: 20,
            isFocusControlsVisible: true,
            isPickedStillImage: false
        ), "horizontal swipes stay available for filter switching")
        expect(!CameraExposureControlPolicy.shouldBeginExposurePan(
            velocityX: 20,
            velocityY: 90,
            isFocusControlsVisible: false,
            isPickedStillImage: false
        ), "exposure pan does not start when focus controls are hidden")
        expect(CameraExposureControlLayout.trackWidth <= 2, "exposure track is a thin native-style vertical line")
        expect(CameraFocusControlLayout.focusSize(forViewWidth: 320, viewHeight: 320) == 64, "standard square viewfinder uses a smaller focus reticle")
        expect(CameraFocusControlLayout.focusSize(forViewWidth: 180, viewHeight: 320) == 52, "narrow viewfinders shrink the focus reticle")
        expect(CameraFocusControlLayout.exposureSize(forViewWidth: 320, viewHeight: 320) == 30, "standard viewfinder uses a smaller exposure sun")
        expect(CameraFocusControlLayout.exposureSize(forViewWidth: 180, viewHeight: 320) == 24, "narrow viewfinders shrink the exposure sun")
        expect(CameraExposureControlLayout.trackHeight(forViewWidth: 320, viewHeight: 320) == 104, "standard viewfinder uses a shorter exposure track")
        expect(CameraExposureControlLayout.trackHeight(forViewWidth: 180, viewHeight: 320) == 82, "narrow viewfinders shrink the exposure track")
        let ratioViewSizes = [
            CameraFocusPoint(x: 320, y: 180),
            CameraFocusPoint(x: 320, y: 320),
            CameraFocusPoint(x: 320, y: 240),
            CameraFocusPoint(x: 180, y: 320)
        ]
        for viewSize in ratioViewSizes {
            for tapPoint in [
                CameraFocusPoint(x: 0, y: 0),
                CameraFocusPoint(x: viewSize.x, y: 0),
                CameraFocusPoint(x: 0, y: viewSize.y),
                CameraFocusPoint(x: viewSize.x, y: viewSize.y)
            ] {
                let placement = CameraFocusControlLayout.placement(
                    tapX: tapPoint.x,
                    tapY: tapPoint.y,
                    viewWidth: viewSize.x,
                    viewHeight: viewSize.y
                )
                expect(
                    CameraFocusControlLayout.isFullyVisible(placement: placement, viewWidth: viewSize.x, viewHeight: viewSize.y),
                    "focus and exposure controls stay visible at every edge for \(viewSize.x)x\(viewSize.y)"
                )
            }
        }
        expect(NativeAppConfig.pro.lifetimeProductID == ProPurchasePolicy.lifetimeProductID, "native config uses the reviewed lifetime product ID")
        expect(ProPurchasePolicy.lifetimeProductID == "com.kyriehan.luma.pro.lifetime", "lifetime product ID matches App Store Connect")
        expect(ProPurchasePolicy.isLifetimeProductID("com.kyriehan.luma.pro.lifetime"), "lifetime entitlement accepts the permanent Pro product")
        expect(!ProPurchasePolicy.isLifetimeProductID("com.kyriehan.luma.pro.monthly"), "lifetime entitlement rejects subscription product IDs")
        expect(!ProPurchasePolicy.isLifetimeProductID("com.kyriehan.luma.pro.coins"), "lifetime entitlement rejects consumable product IDs")
        expect(ProPurchasePolicy.lifetimePriceSource == .storeKitDisplayPrice, "lifetime price display comes from StoreKit instead of hard-coded regional prices")
        expect(ProPurchasePolicy.purchaseTitle(displayPrice: "¥3.00", isChinese: true) == "永久解锁 ¥3.00", "Chinese purchase title uses the StoreKit display price")
        expect(ProPurchasePolicy.purchaseTitle(displayPrice: "$1.99", isChinese: false) == "Unlock Forever $1.99", "English purchase title uses the StoreKit display price")
        expect(!ProPurchasePolicy.purchaseTitle(displayPrice: "$1.99", isChinese: true).contains("¥3.00"), "Chinese UI does not force the China price for other Apple ID regions")
        expect(ProPurchaseModalLayout.centerYOffsetRatio <= -0.07, "purchase modal sits above the intensity controls")
        expect(ProPurchaseModalLayout.normalizedCenterY() < 0.44, "purchase modal center is visibly higher than screen center")
        expect(ProPurchaseModalLayout.horizontalInset == 22, "purchase modal keeps the existing side margin")

        var memory = FilterIntensityMemory(defaultValue: 5, range: 0...10)
        expect(memory.value(for: "sunfade-200") == 5, "unseen filters use the default intensity")
        memory.setValue(7, for: "sunfade-200")
        expect(memory.value(for: "sunfade-200") == 7, "filters remember their own intensity")
        expect(memory.value(for: "aqua-chrome") == 5, "switching to an unseen filter returns to default")
        memory.setValue(3, for: "aqua-chrome")
        expect(memory.value(for: "aqua-chrome") == 3, "second filter stores its own intensity")
        expect(memory.value(for: "sunfade-200") == 7, "returning to the first filter restores its previous intensity")
        memory.setValue(42, for: "sunfade-200")
        expect(memory.value(for: "sunfade-200") == 10, "stored intensity clamps to the slider range")

        expect(StatusToastLayout.normalizedCenterY() > 0.38, "toast sits in the camera center band")
        expect(StatusToastLayout.normalizedCenterY() < 0.54, "toast stays away from top filter controls")
        expect(StatusToastLayout.horizontalInsetRatio >= 0.06, "toast keeps side padding inside narrow viewfinders")
        expect(StatusToastLayout.maximumWidthRatio <= 0.86, "toast text cannot fill the whole viewfinder width")
        expect(StatusToastLayout.minimumTouchControlGapRatio >= 0.10, "toast stays clear of bottom touch controls")

        expect(FilterBadgeLayout.style(for: .proUser) == .plainText, "pro badge uses plain text styling")
        expect(FilterBadgeLayout.style(for: .free) == .plainText, "free badge uses plain text styling")
        expect(FilterBadgeLayout.style(for: .trial(remaining: 3)) == .plainText, "trial badge uses plain text styling")
        expect(FilterBadgeLayout.style(for: .locked) == .plainText, "buy pro badge uses plain text styling")
        expect(FilterBadgeLayout.horizontalSpacing == 2, "badge sits tightly beside the filter title")
        expect(FilterBadgeLayout.contentInsets(for: .proUser).left <= 2, "pro badge does not keep pill background padding")
        expect(FilterBadgeLayout.contentInsets(for: .free).right >= 4, "free badge keeps extra trailing space for Chinese glyphs")
        expect(FilterBadgeLayout.contentInsets(for: .trial(remaining: 2)).right >= 4, "trial badge keeps extra trailing space for Chinese glyphs")
        expect(FilterBadgeLayout.contentInsets(for: .locked).right >= 4, "buy pro badge keeps extra trailing space for Chinese glyphs")
        expect(FilterBadgeLayout.verticalOffset(for: .free) == -2, "free badge sits slightly above the filter title bottom")
        expect(FilterBadgeLayout.verticalOffset(for: .trial(remaining: 2)) == -2, "trial badge sits slightly above the filter title bottom")
        expect(FilterBadgeLayout.verticalOffset(for: .locked) == -2, "buy pro badge sits slightly above the filter title bottom")
        expect(FilterBadgeLayout.verticalOffset(for: .proUser) == -2, "pro badge aligns with the other plain text badges")

        let filterID = "test-filter"
        let usageStore = MemoryDefaultsTrialUsageStore(usage: [filterID: 9])
        let entitlementStore = EntitlementStore(defaults: .standard, trialUsageStore: usageStore)
        expect(entitlementStore.usedTrialCount(for: filterID) == 9, "trial count loads from persistent storage")
        expect(entitlementStore.remainingTrialCount(for: filterID) == 1, "remaining trials reflect persistent storage")
        expect(entitlementStore.consumeTrialIfNeeded(for: filterID), "trial count can be consumed once more")
        expect(entitlementStore.usedTrialCount(for: filterID) == 10, "trial count persists after consumption")
        expect(!entitlementStore.consumeTrialIfNeeded(for: filterID), "trial count stops at the configured limit")

        let appSuiteName = "com.luma.tests.\(UUID().uuidString)"
        let appDefaults = UserDefaults(suiteName: appSuiteName)!
        appDefaults.set(4, forKey: "com.luma.pro-filter-trial-used-count.\(filterID)")
        let migratedStore = MemoryDefaultsTrialUsageStore()
        let migratedEntitlements = EntitlementStore(defaults: appDefaults, trialUsageStore: migratedStore)
        expect(migratedEntitlements.usedTrialCount(for: filterID) == 4, "legacy trial counts migrate forward")
        expect(appDefaults.object(forKey: "com.luma.pro-filter-trial-used-count.\(filterID)") == nil, "legacy trial key is cleared after migration")
        UserDefaults.standard.removePersistentDomain(forName: appSuiteName)

        print("LumaRenderPolicyTests passed")
    }
}
