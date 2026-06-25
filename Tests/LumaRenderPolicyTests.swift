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
        expect(NativeAppConfig.pro.lifetimeProductID == ProPurchasePolicy.lifetimeProductID, "native config uses the reviewed lifetime product ID")
        expect(ProPurchasePolicy.lifetimeProductID == "com.kyriehan.luma.pro.lifetime", "lifetime product ID matches App Store Connect")
        expect(ProPurchasePolicy.isLifetimeProductID("com.kyriehan.luma.pro.lifetime"), "lifetime entitlement accepts the permanent Pro product")
        expect(!ProPurchasePolicy.isLifetimeProductID("com.kyriehan.luma.pro.monthly"), "lifetime entitlement rejects subscription product IDs")
        expect(!ProPurchasePolicy.isLifetimeProductID("com.kyriehan.luma.pro.coins"), "lifetime entitlement rejects consumable product IDs")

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

        expect(FilterBadgeLayout.style(for: .proUser) == .pill, "pro badge keeps the pill styling")
        expect(FilterBadgeLayout.style(for: .free) == .plainText, "free badge uses plain text styling")
        expect(FilterBadgeLayout.style(for: .trial(remaining: 3)) == .plainText, "trial badge uses plain text styling")
        expect(FilterBadgeLayout.style(for: .locked) == .plainText, "buy pro badge uses plain text styling")
        expect(FilterBadgeLayout.horizontalSpacing == 2, "badge sits tightly beside the filter title")
        expect(FilterBadgeLayout.contentInsets(for: .free).right >= 4, "free badge keeps extra trailing space for Chinese glyphs")
        expect(FilterBadgeLayout.contentInsets(for: .trial(remaining: 2)).right >= 4, "trial badge keeps extra trailing space for Chinese glyphs")
        expect(FilterBadgeLayout.contentInsets(for: .locked).right >= 4, "buy pro badge keeps extra trailing space for Chinese glyphs")
        expect(FilterBadgeLayout.verticalOffset(for: .free) == -2, "free badge sits slightly above the filter title bottom")
        expect(FilterBadgeLayout.verticalOffset(for: .trial(remaining: 2)) == -2, "trial badge sits slightly above the filter title bottom")
        expect(FilterBadgeLayout.verticalOffset(for: .locked) == -2, "buy pro badge sits slightly above the filter title bottom")
        expect(FilterBadgeLayout.verticalOffset(for: .proUser) == 0, "pro pill keeps its original vertical alignment")

        print("LumaRenderPolicyTests passed")
    }
}
