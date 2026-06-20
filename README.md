# Luma iOS

`LumaIOS` is the native iOS implementation of Luma. It does not use `WKWebView`, Capacitor, Vercel, or any hosted web bundle.

The app runs fully on device:

```txt
AVFoundation camera
  -> Core Image beauty pipeline
  -> Core Image filter preset
  -> native preview
  -> shutter saves to Photos
```

## Run In Xcode

1. Open `LumaIOS.xcodeproj`.
2. Select the `Luma` target.
3. In `Signing & Capabilities`, choose your Apple Developer Team.
4. Connect a real iPhone and select it as the run destination.
5. Press `Cmd + R`.

The simulator can open the UI, but camera and torch behavior should be tested on a real iPhone.

## Current Architecture

- `ViewController.swift`: similar to a React page/component. It owns screen state, buttons, layout constraints, click handlers, preview image updates, album picker, shutter, ratio selection, swipe-to-filter, filter selection, and flash button.
- `CameraController.swift`: similar to a camera hook/service. It wraps `AVCaptureSession`, camera permission, live frame output, camera flip, and torch control.
- `FilterPreset.swift`: similar to `presets.ts`. It contains the 10 selected traffic-friendly filters and maps config values to Core Image effects.
- `ImageEnhancementPipeline.swift`: beauty and clarity pipeline. It applies smoothing, whitening, face slimming, and sharpening from config before the selected filter is applied.
- `NativeAppConfig.swift`: app-level code config. Beauty strength and Pro/free policy live here.
- `EntitlementStore.swift`: Pro gate. This is the place to connect future StoreKit/App Store in-app purchase state.
- `TickSliderView.swift`: custom native integer slider with haptic feedback, similar to a custom React control.
- `Info.plist`: permission text, similar to an app manifest for iOS.
- `Assets.xcassets`: native app icon and color assets.

## Config Entrances

Beauty config:

```swift
// LumaIOS/LumaIOS/NativeAppConfig.swift
static let beauty = BeautyConfig(
    smoothing: 0.08,
    whitening: 0.14,
    faceSlimming: 0.10,
    sharpness: 0.58
)
```

Pro/free filter config:

```swift
// LumaIOS/LumaIOS/NativeAppConfig.swift
static let pro = ProConfig(
    debugUnlockAllFilters: true,
    freeFilterCount: 3
)
```

Pro access logic:

```swift
// LumaIOS/LumaIOS/EntitlementStore.swift
func canUse(_ preset: FilterPreset) -> Bool
```

Filter catalog:

```swift
// LumaIOS/LumaIOS/FilterPreset.swift
enum FilterCatalog {
    static let all: [FilterPreset] = [...]
}
```

Filter intensity:

```swift
// TickSliderView.swift
let minimumValue = -10 // -1.0
let maximumValue = 20 // 2.0
```

Flash/torch:

```swift
// CameraController.swift
func toggleTorch()
```

## React To Native Mental Model

- `UIViewController` is the page/screen owner.
- `UIView`, `UIButton`, `UILabel`, `UIImageView`, `UIStackView` are native equivalents of DOM/components.
- `private var selectedRatio` and `selectedFilterIndex` are like React state.
- `@objc private func capturePhoto()` is like an `onClick` handler.
- Auto Layout constraints are like CSS layout rules.
- Delegate methods such as `cameraController(_:didOutput:)` are like callbacks from a hook/service.
- `DispatchQueue.main.async` means "update UI on the main thread"; native UI must be updated there.
- `CIImage` and Core Image filters are the native image-processing layer.

## Deployment

No web deployment is needed.

For TestFlight/App Store:

1. Keep a stable Bundle Identifier, for example `com.kyriehan.luma`.
2. Use a paid Apple Developer account in `Signing & Capabilities`.
3. Replace the placeholder App Icon in `Assets.xcassets`.
4. Test camera, flash, album import, photo saving, and all ratios on a real iPhone.
5. In Xcode, choose `Product > Archive`.
6. Upload the archive to App Store Connect.

The deployment target is set to iOS 15.0.
