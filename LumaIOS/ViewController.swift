import AVFoundation
import CoreImage
import ImageIO
import Photos
import StoreKit
import UIKit

private enum PhotoRatio: Int, CaseIterable {
    case nineSixteen
    case sixteenNine
    case threeFour
    case fourThree
    case square

    var title: String {
        switch self {
        case .nineSixteen:
            "9:16"
        case .sixteenNine:
            "16:9"
        case .threeFour:
            "3:4"
        case .fourThree:
            "4:3"
        case .square:
            "1:1"
        }
    }

    var widthOverHeight: CGFloat {
        switch self {
        case .nineSixteen:
            9 / 16
        case .sixteenNine:
            16 / 9
        case .threeFour:
            3 / 4
        case .fourThree:
            4 / 3
        case .square:
            1
        }
    }
}

private enum RenderMode {
    case preview
    case export
}

private struct PhotoSaveRequest {
    let preset: FilterPreset
    let ratio: PhotoRatio
    let intensity: Float
}

private enum AppLanguage {
    case chinese
    case english

    static var systemDefault: AppLanguage {
        guard let preferredLanguage = Locale.preferredLanguages.first?.lowercased() else {
            return .english
        }

        if preferredLanguage.hasPrefix("zh") {
            return .chinese
        }

        return .english
    }
}

final class ViewController: UIViewController, CameraControllerDelegate, UIGestureRecognizerDelegate {
    private let camera = CameraController()
    private let renderColorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    private lazy var ciContext = CIContext(options: [
        .cacheIntermediates: false,
        .workingColorSpace: renderColorSpace,
        .outputColorSpace: renderColorSpace
    ])
    private let entitlementStore = EntitlementStore.shared
    private let lumaAlbumTitle = "Luma"
    private var cachedLumaAlbum: PHAssetCollection?

    private let filters = FilterCatalog.all
    private var selectedFilterIndex = 0
    private var selectedPreset: FilterPreset { filters[selectedFilterIndex] }
    private var selectedRatio: PhotoRatio = .square
    private var currentInputImage: CIImage?
    private var currentOutputImage: CIImage?
    private var pickedStillImage: CIImage?
    private var isRendering = false
    private let photoSaveQueue = DispatchQueue(label: "com.luma.photo-save", qos: .userInitiated)
    private var pendingSaveCount = 0
    private var isPresentingLumaAlbum = false
    private var language: AppLanguage = .systemDefault
    private var pinchStartZoomFactor: CGFloat = 1
    private var exposureStartBias: Float = 0
    private var isExposureControlVisible = false
    private var exposureGestureStartPoint: CGPoint?
    private var exposureIndicatorRestingCenter = CGPoint.zero
    private var focusControlsHideWorkItem: DispatchWorkItem?
    private weak var exposurePanGestureRecognizer: UIPanGestureRecognizer?
    private var statusHideWorkItem: DispatchWorkItem?
    private var filterIntensityMemory = FilterIntensityMemory(defaultValue: 5, range: 0...10)
    private var isRestoringFilterIntensity = false

    private let stageView = EmbossedPanelView(style: .stage)
    private let stageContentView = UIView()
    private let backgroundImageView = UIImageView()
    private let shadowOverlayView = ShadowOverlayView()
    private let screenFlashView = UIView()
    private let filterTitleLabel = UILabel()
    private let filterBadgeLabel = PillLabel()
    private let shotFrameView = ViewfinderFrameView()
    private let previewImageView = UIImageView()
    private let viewfinderGridView = ViewfinderGridView()
    private let saveIndicatorView = SavingProgressRingView()
    private let focusIndicatorView = UIView()
    private let exposureTrackView = UIView()
    private let exposureIndicatorView = UIImageView()
    private let intensityLabel = UILabel()
    private let tickSlider = TickSliderView()
    private let ratioStack = UIStackView()
    private let filterScrollView = UIScrollView()
    private let filterStrip = UIStackView()
    private let controlPanelView = EmbossedPanelView(style: .control)
    private let shutterButton = CameraShutterButton(type: .custom)
    private let albumButton = UIButton(type: .system)
    private let flipButton = UIButton(type: .system)
    private let flashButton = UIButton(type: .system)
    private let languageButton = UIButton(type: .system)
    private let statusLabel = ToastLabel()
    private let savingOverlayView = UIView()
    private let savingCardView = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterialDark))
    private let savingContentStack = UIStackView()
    private let savingSpinner = UIActivityIndicatorView(style: .large)
    private let savingStateIconView = UIImageView()
    private let savingStatusLabel = UILabel()

    private var stageHeightConstraint: NSLayoutConstraint!
    private var stageTopConstraint: NSLayoutConstraint!
    private var filterTitleTopConstraint: NSLayoutConstraint!
    private var filterBadgeLeadingConstraint: NSLayoutConstraint!
    private var filterBadgeBottomConstraint: NSLayoutConstraint!
    private var shotWidthConstraint: NSLayoutConstraint!
    private var shotHeightConstraint: NSLayoutConstraint!
    private var shotCenterYConstraint: NSLayoutConstraint!
    private var saveIndicatorSizeConstraint: NSLayoutConstraint!
    private var saveIndicatorBottomConstraint: NSLayoutConstraint!
    private var controlPanelHeightConstraint: NSLayoutConstraint!
    private var controlPanelBottomConstraint: NSLayoutConstraint!
    private var flashTopConstraint: NSLayoutConstraint!
    private var intensityTopConstraint: NSLayoutConstraint!
    private var tickSliderTopConstraint: NSLayoutConstraint!
    private var tickSliderHeightConstraint: NSLayoutConstraint!
    private var ratioTopConstraint: NSLayoutConstraint!
    private var shutterBottomConstraint: NSLayoutConstraint!
    private var shutterSizeConstraint: NSLayoutConstraint!
    private var albumButtonSizeConstraint: NSLayoutConstraint!
    private var flipButtonSizeConstraint: NSLayoutConstraint!
    private var statusCenterYOffsetConstraint: NSLayoutConstraint!

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        camera.delegate = self
        StoreKitPurchaseManager.shared.start()
        buildInterface()
        updateRatioUI()
        updateFilterUI()
        updateLanguageUI()
        warmCurrentFilterForCapture()
        refreshPurchaseEntitlements()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if !camera.isRunning {
            camera.start()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateStageLayout()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        guard !isPresentingLumaAlbum else { return }
        camera.stop()
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        .lightContent
    }

    private func buildInterface() {
        view.backgroundColor = UIColor(red: 0.0, green: 0.012, blue: 0.012, alpha: 1)

        stageView.backgroundColor = UIColor.clear
        stageView.clipsToBounds = false
        stageView.layer.cornerCurve = .continuous
        stageView.layer.cornerRadius = 34
        stageView.layer.borderWidth = 1
        stageView.layer.borderColor = UIColor(white: 1, alpha: 0.06).cgColor
        stageView.layer.shadowColor = UIColor.black.cgColor
        stageView.layer.shadowOpacity = 0.52
        stageView.layer.shadowRadius = 28
        stageView.layer.shadowOffset = CGSize(width: 0, height: 20)
        stageView.translatesAutoresizingMaskIntoConstraints = false

        stageContentView.clipsToBounds = true
        stageContentView.layer.cornerCurve = .continuous
        stageContentView.translatesAutoresizingMaskIntoConstraints = false

        backgroundImageView.contentMode = .scaleAspectFill
        backgroundImageView.clipsToBounds = true
        backgroundImageView.alpha = 0.12
        backgroundImageView.layer.magnificationFilter = .linear
        backgroundImageView.layer.minificationFilter = .linear
        backgroundImageView.translatesAutoresizingMaskIntoConstraints = false

        shadowOverlayView.isHidden = false
        shadowOverlayView.translatesAutoresizingMaskIntoConstraints = false

        screenFlashView.backgroundColor = .white
        screenFlashView.alpha = 0
        screenFlashView.isUserInteractionEnabled = false
        screenFlashView.translatesAutoresizingMaskIntoConstraints = false

        filterTitleLabel.font = .roundedSystemFont(ofSize: 17, weight: .heavy)
        filterTitleLabel.textColor = UIColor(red: 0.88, green: 1, blue: 0.98, alpha: 1)
        filterTitleLabel.textAlignment = .center
        filterTitleLabel.backgroundColor = UIColor.clear
        filterTitleLabel.layer.masksToBounds = false
        filterTitleLabel.layer.shadowColor = UIColor.black.cgColor
        filterTitleLabel.layer.shadowOpacity = 0.62
        filterTitleLabel.layer.shadowRadius = 6
        filterTitleLabel.layer.shadowOffset = CGSize(width: 0, height: 3)
        filterTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        filterTitleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        filterBadgeLabel.font = .monospacedDigitSystemFont(ofSize: 10, weight: .heavy)
        filterBadgeLabel.textAlignment = .center
        filterBadgeLabel.textColor = UIColor(red: 0.02, green: 0.08, blue: 0.08, alpha: 1)
        filterBadgeLabel.numberOfLines = 1
        filterBadgeLabel.lineBreakMode = .byClipping
        filterBadgeLabel.layer.cornerRadius = 9
        filterBadgeLabel.layer.cornerCurve = .continuous
        filterBadgeLabel.layer.masksToBounds = true
        filterBadgeLabel.layer.borderWidth = 0
        filterBadgeLabel.translatesAutoresizingMaskIntoConstraints = false
        filterBadgeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        shotFrameView.clipsToBounds = true
        shotFrameView.backgroundColor = UIColor(red: 0.04, green: 0.05, blue: 0.05, alpha: 1)
        shotFrameView.layer.cornerCurve = .continuous
        shotFrameView.contentMode = .redraw
        shotFrameView.translatesAutoresizingMaskIntoConstraints = false

        previewImageView.contentMode = .scaleAspectFill
        previewImageView.clipsToBounds = true
        previewImageView.layer.cornerCurve = .continuous
        previewImageView.layer.cornerRadius = 28
        previewImageView.layer.masksToBounds = true
        previewImageView.translatesAutoresizingMaskIntoConstraints = false

        viewfinderGridView.translatesAutoresizingMaskIntoConstraints = false

        saveIndicatorView.alpha = 0
        saveIndicatorView.isHidden = true
        saveIndicatorView.isUserInteractionEnabled = false
        saveIndicatorView.translatesAutoresizingMaskIntoConstraints = false

        focusIndicatorView.bounds = CGRect(x: 0, y: 0, width: 58, height: 58)
        focusIndicatorView.backgroundColor = .clear
        focusIndicatorView.layer.cornerRadius = 12
        focusIndicatorView.layer.cornerCurve = .continuous
        focusIndicatorView.layer.borderWidth = 2
        focusIndicatorView.layer.borderColor = UIColor(red: 0.67, green: 0.96, blue: 0.94, alpha: 1).cgColor
        focusIndicatorView.layer.shadowColor = UIColor(red: 0.67, green: 0.96, blue: 0.94, alpha: 1).cgColor
        focusIndicatorView.layer.shadowOpacity = 0.42
        focusIndicatorView.layer.shadowRadius = 10
        focusIndicatorView.layer.shadowOffset = .zero
        focusIndicatorView.alpha = 0
        focusIndicatorView.isUserInteractionEnabled = false

        exposureTrackView.backgroundColor = UIColor(red: 0.67, green: 0.96, blue: 0.94, alpha: 0.9)
        exposureTrackView.layer.cornerRadius = 1.5
        exposureTrackView.alpha = 0
        exposureTrackView.isUserInteractionEnabled = false

        exposureIndicatorView.image = UIImage(systemName: "sun.max.fill")
        exposureIndicatorView.tintColor = UIColor(red: 0.67, green: 0.96, blue: 0.94, alpha: 1)
        exposureIndicatorView.contentMode = .scaleAspectFit
        exposureIndicatorView.layer.shadowColor = UIColor.black.cgColor
        exposureIndicatorView.layer.shadowOpacity = 0.5
        exposureIndicatorView.layer.shadowRadius = 6
        exposureIndicatorView.layer.shadowOffset = CGSize(width: 0, height: 3)
        exposureIndicatorView.alpha = 0
        exposureIndicatorView.isUserInteractionEnabled = true

        intensityLabel.font = .monospacedDigitSystemFont(ofSize: 25, weight: .heavy)
        intensityLabel.textColor = UIColor(white: 0.96, alpha: 1)
        intensityLabel.textAlignment = .center
        intensityLabel.layer.shadowColor = UIColor.black.cgColor
        intensityLabel.layer.shadowOpacity = 0.48
        intensityLabel.layer.shadowRadius = 10
        intensityLabel.layer.shadowOffset = CGSize(width: 0, height: 4)
        intensityLabel.translatesAutoresizingMaskIntoConstraints = false

        tickSlider.translatesAutoresizingMaskIntoConstraints = false
        tickSlider.addTarget(self, action: #selector(intensityChanged), for: .valueChanged)

        ratioStack.axis = .horizontal
        ratioStack.alignment = .center
        ratioStack.distribution = .equalSpacing
        ratioStack.spacing = 7
        ratioStack.translatesAutoresizingMaskIntoConstraints = false
        PhotoRatio.allCases.forEach { ratioStack.addArrangedSubview(makeRatioButton(for: $0)) }

        filterScrollView.showsHorizontalScrollIndicator = false
        filterScrollView.alwaysBounceHorizontal = true
        filterScrollView.isScrollEnabled = true
        filterScrollView.translatesAutoresizingMaskIntoConstraints = false

        filterStrip.axis = .horizontal
        filterStrip.alignment = .center
        filterStrip.distribution = .fill
        filterStrip.spacing = 0
        filterStrip.translatesAutoresizingMaskIntoConstraints = false
        filters.indices.forEach { filterStrip.addArrangedSubview(makeFilterDot(index: $0)) }

        controlPanelView.backgroundColor = UIColor.clear
        controlPanelView.layer.cornerCurve = .continuous
        controlPanelView.layer.cornerRadius = 36
        controlPanelView.layer.borderWidth = 1
        controlPanelView.layer.borderColor = UIColor(white: 1, alpha: 0.05).cgColor
        controlPanelView.layer.shadowColor = UIColor.black.cgColor
        controlPanelView.layer.shadowOpacity = 0.5
        controlPanelView.layer.shadowRadius = 22
        controlPanelView.layer.shadowOffset = CGSize(width: 0, height: 12)
        controlPanelView.translatesAutoresizingMaskIntoConstraints = false

        shutterButton.backgroundColor = .clear
        shutterButton.layer.cornerRadius = 31
        shutterButton.layer.cornerCurve = .circular
        shutterButton.layer.shadowColor = UIColor.black.cgColor
        shutterButton.layer.shadowOpacity = 0.58
        shutterButton.layer.shadowRadius = 16
        shutterButton.layer.shadowOffset = CGSize(width: 0, height: 10)
        shutterButton.addTarget(self, action: #selector(capturePhoto), for: .touchUpInside)
        shutterButton.translatesAutoresizingMaskIntoConstraints = false

        styleEmbossedButton(albumButton, cornerRadius: 13)
        let albumIcon = UIImage(
            systemName: "photo.on.rectangle",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        )
        albumButton.setImage(albumIcon, for: .normal)
        albumButton.addTarget(self, action: #selector(openAlbum), for: .touchUpInside)
        albumButton.translatesAutoresizingMaskIntoConstraints = false

        styleEmbossedButton(flipButton, cornerRadius: 13)
        let flipIcon = UIImage(
            systemName: "arrow.clockwise",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold)
        )
        flipButton.setImage(flipIcon, for: .normal)
        flipButton.addTarget(self, action: #selector(flipCamera), for: .touchUpInside)
        flipButton.translatesAutoresizingMaskIntoConstraints = false

        styleEmbossedButton(flashButton, cornerRadius: 8)
        let flashIcon = UIImage(
            systemName: "bolt.slash",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 8, weight: .bold)
        )
        flashButton.setImage(flashIcon, for: .normal)
        flashButton.addTarget(self, action: #selector(toggleFlash), for: .touchUpInside)
        flashButton.translatesAutoresizingMaskIntoConstraints = false

        languageButton.titleLabel?.font = .monospacedDigitSystemFont(ofSize: 11, weight: .bold)
        languageButton.setTitleColor(UIColor(white: 1, alpha: 0.76), for: .normal)
        languageButton.backgroundColor = UIColor(red: 0.035, green: 0.04, blue: 0.04, alpha: 0.78)
        languageButton.layer.cornerRadius = 8
        languageButton.layer.cornerCurve = .continuous
        languageButton.layer.borderWidth = 1
        languageButton.layer.borderColor = UIColor(white: 1, alpha: 0.06).cgColor
        languageButton.addTarget(self, action: #selector(toggleLanguage), for: .touchUpInside)
        languageButton.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.font = .roundedSystemFont(ofSize: 14, weight: .heavy)
        statusLabel.textColor = UIColor(white: 1, alpha: 0.94)
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 3
        statusLabel.backgroundColor = UIColor(white: 0.02, alpha: 0.62)
        statusLabel.layer.cornerCurve = .continuous
        statusLabel.layer.cornerRadius = 18
        statusLabel.layer.borderWidth = 1
        statusLabel.layer.borderColor = UIColor(white: 1, alpha: 0.12).cgColor
        statusLabel.layer.shadowColor = UIColor.black.cgColor
        statusLabel.layer.shadowOpacity = 0.36
        statusLabel.layer.shadowRadius = 14
        statusLabel.layer.shadowOffset = CGSize(width: 0, height: 7)
        statusLabel.layer.masksToBounds = true
        statusLabel.isHidden = true
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        savingOverlayView.backgroundColor = UIColor(white: 0, alpha: 0.48)
        savingOverlayView.alpha = 0
        savingOverlayView.isHidden = true
        savingOverlayView.isUserInteractionEnabled = true
        savingOverlayView.translatesAutoresizingMaskIntoConstraints = false

        savingCardView.layer.cornerRadius = 24
        savingCardView.layer.cornerCurve = .continuous
        savingCardView.layer.masksToBounds = true
        savingCardView.layer.borderWidth = 1
        savingCardView.layer.borderColor = UIColor(white: 1, alpha: 0.10).cgColor
        savingCardView.layer.shadowColor = UIColor.black.cgColor
        savingCardView.layer.shadowOpacity = 0.42
        savingCardView.layer.shadowRadius = 28
        savingCardView.layer.shadowOffset = CGSize(width: 0, height: 18)
        savingCardView.translatesAutoresizingMaskIntoConstraints = false

        savingContentStack.axis = .vertical
        savingContentStack.alignment = .center
        savingContentStack.distribution = .fill
        savingContentStack.spacing = 13
        savingContentStack.translatesAutoresizingMaskIntoConstraints = false

        savingSpinner.color = UIColor(red: 0.67, green: 0.96, blue: 0.94, alpha: 1)
        savingSpinner.hidesWhenStopped = true
        savingSpinner.translatesAutoresizingMaskIntoConstraints = false

        savingStateIconView.contentMode = .scaleAspectFit
        savingStateIconView.isHidden = true
        savingStateIconView.translatesAutoresizingMaskIntoConstraints = false

        savingStatusLabel.font = .roundedSystemFont(ofSize: 15, weight: .heavy)
        savingStatusLabel.textColor = .white
        savingStatusLabel.textAlignment = .center
        savingStatusLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        savingStatusLabel.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(filterTitleLabel)
        view.addSubview(filterBadgeLabel)
        view.addSubview(stageView)
        stageView.addSubview(stageContentView)
        stageContentView.addSubview(backgroundImageView)
        stageContentView.addSubview(shadowOverlayView)
        stageView.addSubview(shotFrameView)
        shotFrameView.addSubview(previewImageView)
        shotFrameView.addSubview(viewfinderGridView)
        shotFrameView.addSubview(saveIndicatorView)
        shotFrameView.addSubview(focusIndicatorView)
        shotFrameView.addSubview(exposureTrackView)
        shotFrameView.addSubview(exposureIndicatorView)
        stageView.addSubview(statusLabel)

        let filterSwipeLeft = UISwipeGestureRecognizer(target: self, action: #selector(nextFilter))
        filterSwipeLeft.direction = .left
        let filterSwipeRight = UISwipeGestureRecognizer(target: self, action: #selector(previousFilter))
        filterSwipeRight.direction = .right
        stageView.addGestureRecognizer(filterSwipeLeft)
        stageView.addGestureRecognizer(filterSwipeRight)

        let zoomPinch = UIPinchGestureRecognizer(target: self, action: #selector(handleZoomPinch(_:)))
        shotFrameView.addGestureRecognizer(zoomPinch)
        let focusTap = UITapGestureRecognizer(target: self, action: #selector(handleFocusTap(_:)))
        shotFrameView.addGestureRecognizer(focusTap)
        let exposurePan = UIPanGestureRecognizer(target: self, action: #selector(handleExposurePan(_:)))
        exposurePan.delegate = self
        exposurePanGestureRecognizer = exposurePan
        shotFrameView.addGestureRecognizer(exposurePan)

        view.addSubview(flashButton)
        view.addSubview(filterScrollView)
        filterScrollView.addSubview(filterStrip)
        view.addSubview(controlPanelView)
        controlPanelView.addSubview(intensityLabel)
        controlPanelView.addSubview(tickSlider)
        controlPanelView.addSubview(ratioStack)
        controlPanelView.addSubview(shutterButton)
        controlPanelView.addSubview(albumButton)
        controlPanelView.addSubview(flipButton)
        view.addSubview(screenFlashView)
        view.addSubview(languageButton)
        view.addSubview(savingOverlayView)
        savingOverlayView.addSubview(savingCardView)
        savingCardView.contentView.addSubview(savingContentStack)
        savingContentStack.addArrangedSubview(savingSpinner)
        savingContentStack.addArrangedSubview(savingStateIconView)
        savingContentStack.addArrangedSubview(savingStatusLabel)

        stageHeightConstraint = stageView.heightAnchor.constraint(equalToConstant: 520)
        stageTopConstraint = stageView.topAnchor.constraint(equalTo: view.topAnchor, constant: 84)
        filterTitleTopConstraint = filterTitleLabel.topAnchor.constraint(equalTo: view.topAnchor, constant: 92)
        filterBadgeLeadingConstraint = filterBadgeLabel.leadingAnchor.constraint(
            equalTo: filterTitleLabel.trailingAnchor,
            constant: CGFloat(FilterBadgeLayout.horizontalSpacing)
        )
        filterBadgeBottomConstraint = filterBadgeLabel.bottomAnchor.constraint(equalTo: filterTitleLabel.bottomAnchor)
        shotWidthConstraint = shotFrameView.widthAnchor.constraint(equalToConstant: 320)
        shotHeightConstraint = shotFrameView.heightAnchor.constraint(equalToConstant: 430)
        shotCenterYConstraint = shotFrameView.centerYAnchor.constraint(equalTo: stageView.centerYAnchor)
        saveIndicatorSizeConstraint = saveIndicatorView.widthAnchor.constraint(equalToConstant: 28)
        saveIndicatorBottomConstraint = saveIndicatorView.bottomAnchor.constraint(equalTo: shotFrameView.bottomAnchor, constant: -20)
        controlPanelHeightConstraint = controlPanelView.heightAnchor.constraint(equalToConstant: 260)
        controlPanelBottomConstraint = controlPanelView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -31)
        flashTopConstraint = flashButton.topAnchor.constraint(equalTo: view.topAnchor, constant: 44)
        intensityTopConstraint = intensityLabel.topAnchor.constraint(equalTo: controlPanelView.topAnchor, constant: 23)
        tickSliderTopConstraint = tickSlider.topAnchor.constraint(equalTo: intensityLabel.bottomAnchor, constant: 5)
        tickSliderHeightConstraint = tickSlider.heightAnchor.constraint(equalToConstant: 22)
        ratioTopConstraint = ratioStack.topAnchor.constraint(equalTo: tickSlider.bottomAnchor, constant: 24)
        shutterBottomConstraint = shutterButton.bottomAnchor.constraint(equalTo: controlPanelView.bottomAnchor, constant: -27)
        shutterSizeConstraint = shutterButton.widthAnchor.constraint(equalToConstant: 62)
        albumButtonSizeConstraint = albumButton.widthAnchor.constraint(equalToConstant: 44)
        flipButtonSizeConstraint = flipButton.widthAnchor.constraint(equalToConstant: 44)
        statusCenterYOffsetConstraint = statusLabel.centerYAnchor.constraint(equalTo: stageView.centerYAnchor)

        NSLayoutConstraint.activate([
            flashButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 21),
            flashTopConstraint,
            flashButton.widthAnchor.constraint(equalToConstant: 26),
            flashButton.heightAnchor.constraint(equalToConstant: 26),

            languageButton.leadingAnchor.constraint(equalTo: flashButton.trailingAnchor, constant: 12),
            languageButton.centerYAnchor.constraint(equalTo: flashButton.centerYAnchor),
            languageButton.widthAnchor.constraint(equalToConstant: 54),
            languageButton.heightAnchor.constraint(equalToConstant: 26),

            filterScrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 152),
            filterScrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -21),
            filterScrollView.centerYAnchor.constraint(equalTo: flashButton.centerYAnchor),
            filterScrollView.heightAnchor.constraint(equalToConstant: 5),

            filterStrip.leadingAnchor.constraint(equalTo: filterScrollView.contentLayoutGuide.leadingAnchor),
            filterStrip.trailingAnchor.constraint(equalTo: filterScrollView.contentLayoutGuide.trailingAnchor),
            filterStrip.widthAnchor.constraint(greaterThanOrEqualTo: filterScrollView.frameLayoutGuide.widthAnchor),
            filterStrip.topAnchor.constraint(equalTo: filterScrollView.contentLayoutGuide.topAnchor),
            filterStrip.bottomAnchor.constraint(equalTo: filterScrollView.contentLayoutGuide.bottomAnchor),
            filterStrip.heightAnchor.constraint(equalTo: filterScrollView.frameLayoutGuide.heightAnchor),

            stageView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 19),
            stageView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -19),
            stageTopConstraint,
            stageHeightConstraint,

            stageContentView.leadingAnchor.constraint(equalTo: stageView.leadingAnchor),
            stageContentView.trailingAnchor.constraint(equalTo: stageView.trailingAnchor),
            stageContentView.topAnchor.constraint(equalTo: stageView.topAnchor),
            stageContentView.bottomAnchor.constraint(equalTo: stageView.bottomAnchor),

            controlPanelView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 15),
            controlPanelView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -15),
            controlPanelBottomConstraint,
            controlPanelHeightConstraint,

            intensityTopConstraint,
            intensityLabel.centerXAnchor.constraint(equalTo: controlPanelView.centerXAnchor),

            tickSliderTopConstraint,
            tickSlider.centerXAnchor.constraint(equalTo: controlPanelView.centerXAnchor),
            tickSlider.widthAnchor.constraint(equalTo: controlPanelView.widthAnchor, multiplier: 0.48),
            tickSliderHeightConstraint,

            ratioTopConstraint,
            ratioStack.centerXAnchor.constraint(equalTo: controlPanelView.centerXAnchor),

            backgroundImageView.leadingAnchor.constraint(equalTo: stageContentView.leadingAnchor),
            backgroundImageView.trailingAnchor.constraint(equalTo: stageContentView.trailingAnchor),
            backgroundImageView.topAnchor.constraint(equalTo: stageContentView.topAnchor),
            backgroundImageView.bottomAnchor.constraint(equalTo: stageContentView.bottomAnchor),

            shadowOverlayView.leadingAnchor.constraint(equalTo: stageContentView.leadingAnchor),
            shadowOverlayView.trailingAnchor.constraint(equalTo: stageContentView.trailingAnchor),
            shadowOverlayView.topAnchor.constraint(equalTo: stageContentView.topAnchor),
            shadowOverlayView.bottomAnchor.constraint(equalTo: stageContentView.bottomAnchor),

            shotFrameView.centerXAnchor.constraint(equalTo: stageView.centerXAnchor),
            shotCenterYConstraint,
            shotWidthConstraint,
            shotHeightConstraint,

            previewImageView.leadingAnchor.constraint(equalTo: shotFrameView.leadingAnchor),
            previewImageView.trailingAnchor.constraint(equalTo: shotFrameView.trailingAnchor),
            previewImageView.topAnchor.constraint(equalTo: shotFrameView.topAnchor),
            previewImageView.bottomAnchor.constraint(equalTo: shotFrameView.bottomAnchor),

            viewfinderGridView.leadingAnchor.constraint(equalTo: shotFrameView.leadingAnchor),
            viewfinderGridView.trailingAnchor.constraint(equalTo: shotFrameView.trailingAnchor),
            viewfinderGridView.topAnchor.constraint(equalTo: shotFrameView.topAnchor),
            viewfinderGridView.bottomAnchor.constraint(equalTo: shotFrameView.bottomAnchor),

            saveIndicatorView.centerXAnchor.constraint(equalTo: shotFrameView.centerXAnchor),
            saveIndicatorBottomConstraint,
            saveIndicatorSizeConstraint,
            saveIndicatorView.heightAnchor.constraint(equalTo: saveIndicatorView.widthAnchor),

            statusLabel.centerXAnchor.constraint(equalTo: stageView.centerXAnchor),
            statusCenterYOffsetConstraint,
            statusLabel.widthAnchor.constraint(lessThanOrEqualTo: stageView.widthAnchor, multiplier: CGFloat(StatusToastLayout.maximumWidthRatio)),
            statusLabel.leadingAnchor.constraint(greaterThanOrEqualTo: stageView.leadingAnchor, constant: 16),
            statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: stageView.trailingAnchor, constant: -16),

            shutterButton.centerXAnchor.constraint(equalTo: controlPanelView.centerXAnchor),
            shutterBottomConstraint,
            shutterSizeConstraint,
            shutterButton.heightAnchor.constraint(equalTo: shutterButton.widthAnchor),

            albumButton.centerYAnchor.constraint(equalTo: shutterButton.centerYAnchor),
            albumButton.leadingAnchor.constraint(equalTo: controlPanelView.leadingAnchor, constant: 32),
            albumButtonSizeConstraint,
            albumButton.heightAnchor.constraint(equalTo: albumButton.widthAnchor),

            flipButton.centerYAnchor.constraint(equalTo: shutterButton.centerYAnchor),
            flipButton.trailingAnchor.constraint(equalTo: controlPanelView.trailingAnchor, constant: -32),
            flipButtonSizeConstraint,
            flipButton.heightAnchor.constraint(equalTo: flipButton.widthAnchor),

            screenFlashView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            screenFlashView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            screenFlashView.topAnchor.constraint(equalTo: view.topAnchor),
            screenFlashView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            savingOverlayView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            savingOverlayView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            savingOverlayView.topAnchor.constraint(equalTo: view.topAnchor),
            savingOverlayView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            savingCardView.centerXAnchor.constraint(equalTo: savingOverlayView.centerXAnchor),
            savingCardView.centerYAnchor.constraint(equalTo: savingOverlayView.centerYAnchor, constant: -18),
            savingCardView.widthAnchor.constraint(equalToConstant: 188),
            savingCardView.heightAnchor.constraint(equalToConstant: 132),

            savingContentStack.centerXAnchor.constraint(equalTo: savingCardView.contentView.centerXAnchor),
            savingContentStack.centerYAnchor.constraint(equalTo: savingCardView.contentView.centerYAnchor),
            savingContentStack.leadingAnchor.constraint(greaterThanOrEqualTo: savingCardView.contentView.leadingAnchor, constant: 18),
            savingContentStack.trailingAnchor.constraint(lessThanOrEqualTo: savingCardView.contentView.trailingAnchor, constant: -18),

            savingStateIconView.widthAnchor.constraint(equalToConstant: 38),
            savingStateIconView.heightAnchor.constraint(equalTo: savingStateIconView.widthAnchor),

            filterTitleTopConstraint,
            filterTitleLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            filterTitleLabel.heightAnchor.constraint(equalToConstant: 24),
            filterTitleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),

            filterBadgeLeadingConstraint,
            filterBadgeBottomConstraint,
            filterBadgeLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24)
        ])
    }

    private func updateStageLayout() {
        let screenWidth = view.bounds.width
        let screenHeight = view.bounds.height
        let width = screenWidth - 38
        guard width > 0, screenHeight > 0 else { return }

        let scale = min(screenWidth / 390, screenHeight / 844)
        let safeTop = view.safeAreaInsets.top
        let hasLargeTopCutout = safeTop >= 44
        let regularProgress = min(1, max(0, (screenHeight - 667) / (844 - 667)))
        let panelRatio = 0.31 - 0.05 * regularProgress
        let panelBottom = view.safeAreaInsets.bottom > 0
            ? 8
            : max(14, screenHeight * (92 / 2532))
        let panelHeight = screenHeight * panelRatio
        controlPanelHeightConstraint.constant = panelHeight
        controlPanelBottomConstraint.constant = -panelBottom
        let topControlsTop = safeTop + (hasLargeTopCutout ? 24 : 18)
        flashTopConstraint.constant = max(38, topControlsTop)

        let controlProgress = regularProgress
        let controlValue: (CGFloat, CGFloat) -> CGFloat = { compact, regular in
            compact + (regular - compact) * controlProgress
        }
        let intensityFontSize = controlValue(21, 25)
        intensityLabel.font = .monospacedDigitSystemFont(ofSize: intensityFontSize, weight: .heavy)
        intensityTopConstraint.constant = controlValue(12, 19)
        tickSliderTopConstraint.constant = controlValue(2, 5)
        tickSliderHeightConstraint.constant = controlValue(17, 20)
        ratioTopConstraint.constant = controlValue(10, 18)
        shutterBottomConstraint.constant = -controlValue(12, 22)
        shutterSizeConstraint.constant = controlValue(54, 60)
        albumButtonSizeConstraint.constant = controlValue(38, 42)
        flipButtonSizeConstraint.constant = controlValue(38, 42)

        let panelTop = view.safeAreaLayoutGuide.layoutFrame.maxY - panelBottom - panelHeight
        let topControlsBottom = flashTopConstraint.constant + 26
        let titleTop = topControlsBottom + (hasLargeTopCutout ? 15 : 11)
        let titleHeight: CGFloat = 24
        let titleToStageGap = max(12, 14 * scale)
        let minimumStageTop = titleTop + titleHeight + titleToStageGap
        let stageTop = max(minimumStageTop, screenHeight * (252 / 2532) + safeTop * 0.22)
        stageTopConstraint.constant = stageTop
        let targetStageHeight = screenHeight * (1440 / 2532)
        let availableHeight = panelTop - stageTop - 14 * scale
        let stageHeight = max(320 * scale, min(targetStageHeight, availableHeight))
        stageHeightConstraint.constant = stageHeight

        let horizontalInset = 18 * scale
        let verticalInset = 18 * scale
        let availableShotHeight = max(150 * scale, stageHeight - verticalInset * 2)
        var shotWidth = max(180 * scale, width - horizontalInset * 2)
        var shotHeight = shotWidth / selectedRatio.widthOverHeight

        if shotHeight > availableShotHeight {
            shotHeight = availableShotHeight
            shotWidth = shotHeight * selectedRatio.widthOverHeight
        }

        filterTitleTopConstraint.constant = titleTop
        shotCenterYConstraint.constant = 0
        shotWidthConstraint.constant = shotWidth
        shotHeightConstraint.constant = shotHeight
        let saveIndicatorSize = CameraSaveIndicatorLayout.diameter(
            forViewWidth: Double(screenWidth),
            viewHeight: Double(screenHeight)
        )
        saveIndicatorSizeConstraint.constant = saveIndicatorSize
        saveIndicatorBottomConstraint.constant = -max(14 * scale, shotHeight * 0.052)
        statusCenterYOffsetConstraint.constant = stageHeight * CGFloat(StatusToastLayout.centerYOffsetRatio)
        stageView.layer.cornerRadius = 25 * scale
        stageContentView.layer.cornerRadius = stageView.layer.cornerRadius
        previewImageView.layer.cornerRadius = max(14 * scale, stageView.layer.cornerRadius - 7 * scale)
        shotFrameView.layer.cornerRadius = previewImageView.layer.cornerRadius
        controlPanelView.layer.cornerRadius = 28 * scale
        shutterButton.layer.cornerRadius = shutterSizeConstraint.constant / 2
        [albumButton, flipButton].forEach { button in
            button.layer.cornerRadius = max(11, albumButtonSizeConstraint.constant * 0.30)
        }
        view.layoutIfNeeded()
    }

    private func makeRatioButton(for ratio: PhotoRatio) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(ratio.title, for: .normal)
        button.titleLabel?.font = .roundedSystemFont(ofSize: 12, weight: .heavy)
        button.layer.cornerRadius = 9
        button.layer.cornerCurve = .continuous
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOpacity = 0.34
        button.layer.shadowRadius = 10
        button.layer.shadowOffset = CGSize(width: 0, height: 6)
        button.tag = ratio.rawValue
        button.addTarget(self, action: #selector(selectRatio(_:)), for: .touchUpInside)
        button.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: 50),
            button.heightAnchor.constraint(equalToConstant: 25)
        ])
        return button
    }

    private func makeFilterDot(index: Int) -> UIButton {
        let button = UIButton(type: .custom)
        button.tag = index
        button.backgroundColor = .clear
        button.addTarget(self, action: #selector(selectFilter(_:)), for: .touchUpInside)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: 28).isActive = true

        let mark = UIView()
        mark.tag = 1001
        mark.layer.cornerRadius = 1.7
        mark.backgroundColor = UIColor(white: 1, alpha: 0.24)
        mark.layer.shadowColor = UIColor.black.cgColor
        mark.layer.shadowOpacity = 0.2
        mark.layer.shadowRadius = 4
        mark.layer.shadowOffset = CGSize(width: 0, height: 2)
        mark.translatesAutoresizingMaskIntoConstraints = false
        mark.isUserInteractionEnabled = false
        button.addSubview(mark)

        NSLayoutConstraint.activate([
            mark.centerXAnchor.constraint(equalTo: button.centerXAnchor),
            mark.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            mark.widthAnchor.constraint(equalToConstant: 19),
            mark.heightAnchor.constraint(equalToConstant: 3.4)
        ])
        return button
    }

    private func renderCurrentImage() {
        guard !isRendering else { return }
        let source = pickedStillImage ?? currentInputImage
        guard let source else { return }

        isRendering = true
        let intensity = tickSlider.normalizedValue
        let preset = selectedPreset
        let ratio = selectedRatio

        DispatchQueue.global(qos: .userInteractive).async {
            let output = self.renderFilteredImage(source, preset: preset, ratio: ratio, intensity: intensity, mode: .preview)
            guard let cgImage = self.ciContext.createCGImage(output, from: output.extent) else {
                DispatchQueue.main.async { self.isRendering = false }
                return
            }

            let image = UIImage(cgImage: cgImage)
            DispatchQueue.main.async {
                self.currentOutputImage = output
                self.previewImageView.image = image
                self.backgroundImageView.image = image
                self.isRendering = false
            }
        }
    }

    private func renderFilteredImage(
        _ source: CIImage,
        preset: FilterPreset,
        ratio: PhotoRatio,
        intensity: Float,
        mode: RenderMode
    ) -> CIImage {
        let cropped = crop(source, to: ratio.widthOverHeight).normalizedExtent()
        let filtered = preset.apply(to: cropped, intensity: intensity).normalizedExtent()
        switch mode {
        case .preview:
            return applyPreviewDetail(to: filtered).cropped(to: filtered.extent).normalizedExtent()
        case .export:
            return applyExportDetail(to: filtered).cropped(to: filtered.extent).normalizedExtent()
        }
    }

    private func crop(_ image: CIImage, to targetRatio: CGFloat) -> CIImage {
        let extent = image.extent
        let sourceRatio = extent.width / extent.height
        var crop = extent

        if sourceRatio > targetRatio {
            let width = extent.height * targetRatio
            crop.origin.x += (extent.width - width) / 2
            crop.size.width = width
        } else {
            let height = extent.width / targetRatio
            crop.origin.y += (extent.height - height) / 2
            crop.size.height = height
        }

        let integralCrop = crop.integral.insetBy(dx: 1, dy: 1)
        guard integralCrop.width > 2, integralCrop.height > 2 else { return image.cropped(to: crop) }
        return image.cropped(to: integralCrop)
    }

    private func applyPreviewDetail(to image: CIImage) -> CIImage {
        ImageEnhancementPipeline.applyPreviewQuality(to: image)
    }

    private func applyExportDetail(to image: CIImage) -> CIImage {
        ImageEnhancementPipeline.applyMaximumQuality(to: image)
    }

    private func updateRatioUI() {
        for case let button as UIButton in ratioStack.arrangedSubviews {
            guard let ratio = PhotoRatio(rawValue: button.tag) else { continue }
            let selected = ratio == selectedRatio
            button.backgroundColor = selected
                ? UIColor(red: 0.67, green: 0.96, blue: 0.94, alpha: 1)
                : UIColor(red: 0.02, green: 0.025, blue: 0.025, alpha: 0.88)
            button.setTitleColor(selected ? UIColor(red: 0.02, green: 0.08, blue: 0.08, alpha: 1) : UIColor(white: 1, alpha: 0.62), for: .normal)
            button.layer.borderWidth = selected ? 0 : 1
            button.layer.borderColor = UIColor(white: 1, alpha: 0.06).cgColor
        }
    }

    private func updateFilterUI() {
        updateFilterTitleUI(for: selectedPreset)
        intensityLabel.text = String(format: "%.1f", tickSlider.normalizedValue)

        for case let button as UIButton in filterStrip.arrangedSubviews {
            let selected = button.tag == selectedFilterIndex
            guard let mark = button.viewWithTag(1001) else { continue }
            mark.backgroundColor = selected
                ? UIColor(red: 0.44, green: 0.92, blue: 0.9, alpha: 1)
                : UIColor(white: 1, alpha: 0.25)
            mark.layer.shadowColor = selected ? UIColor(red: 0.44, green: 0.92, blue: 0.9, alpha: 1).cgColor : UIColor.black.cgColor
            mark.layer.shadowOpacity = selected ? 0.52 : 0.2
            mark.layer.shadowRadius = selected ? 10 : 4
        }

        if let selectedDot = filterStrip.arrangedSubviews[safe: selectedFilterIndex] {
            filterScrollView.scrollRectToVisible(selectedDot.frame.insetBy(dx: -30, dy: 0), animated: true)
        }
    }

    private func updateFilterTitleUI(for preset: FilterPreset) {
        let titleColor = UIColor(red: 0.88, green: 1, blue: 0.98, alpha: 1)
        let badgeState: FilterBadgeAccessState
        let badgeText: String
        let badgeColor: UIColor

        if entitlementStore.isProUser {
            badgeState = .proUser
            badgeText = "PRO"
            badgeColor = UIColor(red: 0.67, green: 0.96, blue: 0.94, alpha: 0.72)
        } else if entitlementStore.isFreeFilter(preset) {
            badgeState = .free
            badgeText = localized("免费", "FREE")
            badgeColor = UIColor(red: 0.67, green: 0.96, blue: 0.94, alpha: 0.72)
        } else if entitlementStore.remainingTrialCount(for: preset) > 0 {
            let remaining = entitlementStore.remainingTrialCount(for: preset)
            badgeState = .trial(remaining: remaining)
            badgeText = localized("剩\(remaining)次", "\(remaining) LEFT")
            badgeColor = UIColor(red: 0.92, green: 0.96, blue: 1.0, alpha: 0.62)
        } else {
            badgeState = .locked
            badgeText = localized("购买 PRO", "BUY PRO")
            badgeColor = UIColor(red: 1.0, green: 0.54, blue: 0.42, alpha: 0.78)
        }

        filterTitleLabel.attributedText = nil
        filterTitleLabel.text = preset.title
        filterTitleLabel.textColor = titleColor
        applyFilterBadge(text: badgeText, textColor: badgeColor, state: badgeState)
    }

    private func refreshPurchaseEntitlements() {
        Task { [weak self] in
            await StoreKitPurchaseManager.shared.refreshEntitlements()
            await MainActor.run {
                self?.updateFilterUI()
            }
        }
    }

    private func presentProPurchase() {
        let purchaseController = ProPurchaseViewController(isChinese: language == .chinese)
        purchaseController.onEntitlementChanged = { [weak self] in
            self?.updateFilterUI()
            self?.showStatus(self?.localized("已解锁 Luma Pro", "Luma Pro unlocked") ?? "")
        }
        present(purchaseController, animated: true)
    }

    private func applyFilterBadge(
        text: String,
        textColor: UIColor,
        state: FilterBadgeAccessState
    ) {
        filterBadgeLabel.isHidden = false
        filterBadgeLabel.text = text
        filterBadgeLabel.textColor = textColor

        switch FilterBadgeLayout.style(for: state) {
        case .pill:
            filterBadgeLabel.font = .monospacedDigitSystemFont(ofSize: 10, weight: .heavy)
            filterBadgeLabel.backgroundColor = UIColor(red: 0.08, green: 0.18, blue: 0.17, alpha: 0.72)
            filterBadgeLabel.layer.borderColor = UIColor(red: 0.67, green: 0.96, blue: 0.94, alpha: 0.22).cgColor
            filterBadgeLabel.layer.borderWidth = 1
        case .plainText:
            filterBadgeLabel.font = .roundedSystemFont(ofSize: 11, weight: .heavy)
            filterBadgeLabel.backgroundColor = .clear
            filterBadgeLabel.layer.borderColor = UIColor.clear.cgColor
            filterBadgeLabel.layer.borderWidth = 0
        }

        let insets = FilterBadgeLayout.contentInsets(for: state)
        filterBadgeLabel.contentInsets = UIEdgeInsets(
            top: insets.top,
            left: insets.left,
            bottom: insets.bottom,
            right: insets.right
        )
        filterBadgeLeadingConstraint.constant = CGFloat(FilterBadgeLayout.horizontalSpacing)
        filterBadgeBottomConstraint.constant = CGFloat(FilterBadgeLayout.verticalOffset(for: state))
    }

    private func localized(_ chinese: String, _ english: String) -> String {
        language == .chinese ? chinese : english
    }

    private func showStatus(_ message: String, duration: TimeInterval = 2.0) {
        statusHideWorkItem?.cancel()
        statusLabel.text = message
        statusLabel.isHidden = false

        let workItem = DispatchWorkItem { [weak self] in
            self?.statusLabel.text = ""
            self?.statusLabel.isHidden = true
        }
        statusHideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: workItem)
    }

    private func hideStatus() {
        statusHideWorkItem?.cancel()
        statusHideWorkItem = nil
        statusLabel.text = ""
        statusLabel.isHidden = true
    }

    private func updateLanguageUI() {
        languageButton.setTitle(language == .chinese ? "EN" : "中文", for: .normal)
    }

    @objc private func toggleLanguage() {
        language = language == .chinese ? .english : .chinese
        UISelectionFeedbackGenerator().selectionChanged()
        updateLanguageUI()
        updateFilterUI()
        if statusLabel.isHidden == false, statusLabel.text?.isEmpty == false {
            showStatus(localized("已切换为中文", "Switched to English"))
        }
    }

    @objc private func intensityChanged() {
        if !isRestoringFilterIntensity {
            filterIntensityMemory.setValue(tickSlider.value, for: selectedPreset.id)
        }
        intensityLabel.text = String(format: "%.1f", tickSlider.normalizedValue)
        renderCurrentImage()
    }

    @objc private func selectRatio(_ sender: UIButton) {
        guard let ratio = PhotoRatio(rawValue: sender.tag) else { return }
        selectedRatio = ratio
        UISelectionFeedbackGenerator().selectionChanged()
        updateRatioUI()
        updateStageLayout()
        renderCurrentImage()
    }

    @objc private func selectFilter(_ sender: UIButton) {
        let preset = filters[sender.tag]
        if !entitlementStore.canUse(preset) {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            presentProPurchase()
            return
        }

        applyFilterSelection(index: sender.tag, preset: preset)
    }

    private func applyFilterSelection(index: Int, preset: FilterPreset) {
        guard index != selectedFilterIndex else {
            UISelectionFeedbackGenerator().selectionChanged()
            return
        }

        filterIntensityMemory.setValue(tickSlider.value, for: selectedPreset.id)
        selectedFilterIndex = index
        restoreIntensity(for: preset)
        UISelectionFeedbackGenerator().selectionChanged()
        updateFilterUI()
        UIView.animate(withDuration: 0.18) {
            self.filterStrip.layoutIfNeeded()
        }
        if let selectedDot = filterStrip.arrangedSubviews[safe: index] {
            filterScrollView.scrollRectToVisible(selectedDot.frame.insetBy(dx: -18, dy: 0), animated: true)
        }
        renderCurrentImage()
    }

    private func restoreIntensity(for preset: FilterPreset) {
        isRestoringFilterIntensity = true
        tickSlider.value = filterIntensityMemory.value(for: preset.id)
        isRestoringFilterIntensity = false
        intensityLabel.text = String(format: "%.1f", tickSlider.normalizedValue)
    }

    @objc private func nextFilter() {
        guard !filters.isEmpty else { return }
        let index = (selectedFilterIndex + 1) % filters.count
        applyFilterSelection(index: index, preset: filters[index])
    }

    @objc private func previousFilter() {
        guard !filters.isEmpty else { return }
        let index = (selectedFilterIndex - 1 + filters.count) % filters.count
        applyFilterSelection(index: index, preset: filters[index])
    }

    @objc private func handleZoomPinch(_ recognizer: UIPinchGestureRecognizer) {
        guard pickedStillImage == nil else { return }

        switch recognizer.state {
        case .began:
            pinchStartZoomFactor = camera.currentZoomFactor()
        case .changed:
            camera.setZoomFactor(pinchStartZoomFactor * recognizer.scale)
        default:
            pinchStartZoomFactor = camera.currentZoomFactor()
        }
    }

    @objc private func handleFocusTap(_ recognizer: UITapGestureRecognizer) {
        guard pickedStillImage == nil, recognizer.state == .ended else { return }

        let tapPoint = recognizer.location(in: shotFrameView)
        let focusPoint = CameraFocusPolicy.normalizedCameraPoint(
            tapX: Double(tapPoint.x),
            tapY: Double(tapPoint.y),
            viewWidth: Double(shotFrameView.bounds.width),
            viewHeight: Double(shotFrameView.bounds.height),
            isMirrored: camera.isUsingFrontCamera
        )
        camera.focusAndExpose(at: CGPoint(x: CGFloat(focusPoint.x), y: CGFloat(focusPoint.y)))
        showFocusIndicator(at: tapPoint)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    @objc private func handleExposurePan(_ recognizer: UIPanGestureRecognizer) {
        switch recognizer.state {
        case .began:
            guard CameraExposureControlPolicy.shouldAdjustExposure(
                isFocusControlsVisible: isExposureControlVisible,
                isPickedStillImage: pickedStillImage != nil
            ) else {
                exposureGestureStartPoint = nil
                recognizer.isEnabled = false
                recognizer.isEnabled = true
                return
            }
            focusControlsHideWorkItem?.cancel()
            focusControlsHideWorkItem = nil
            exposureStartBias = camera.currentExposureBias()
            exposureGestureStartPoint = recognizer.location(in: shotFrameView)
            focusIndicatorView.layer.removeAllAnimations()
            exposureTrackView.layer.removeAllAnimations()
            exposureIndicatorView.layer.removeAllAnimations()
            focusIndicatorView.alpha = 1
            exposureTrackView.alpha = 1
            exposureIndicatorView.alpha = 1
        case .changed:
            guard exposureGestureStartPoint != nil else { return }
            let range = camera.exposureBiasRange()
            let translation = recognizer.translation(in: shotFrameView)
            let nextBias = CameraExposurePolicy.bias(
                startBias: Double(exposureStartBias),
                verticalTranslation: Double(translation.y),
                minimumBias: Double(range.lowerBound),
                maximumBias: Double(range.upperBound)
            )
            camera.setExposureBias(Float(nextBias))
            updateExposureIndicator(forTranslationY: translation.y)
        case .ended, .cancelled, .failed:
            exposureGestureStartPoint = nil
            hideFocusControls(after: 0.9)
        default:
            break
        }
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === exposurePanGestureRecognizer,
              let panRecognizer = gestureRecognizer as? UIPanGestureRecognizer
        else {
            return true
        }

        let velocity = panRecognizer.velocity(in: shotFrameView)
        return CameraExposureControlPolicy.shouldBeginExposurePan(
            velocityX: Double(velocity.x),
            velocityY: Double(velocity.y),
            isFocusControlsVisible: isExposureControlVisible,
            isPickedStillImage: pickedStillImage != nil
        )
    }

    private func showFocusIndicator(at point: CGPoint) {
        focusControlsHideWorkItem?.cancel()
        focusControlsHideWorkItem = nil
        focusIndicatorView.layer.removeAllAnimations()
        exposureTrackView.layer.removeAllAnimations()
        exposureIndicatorView.layer.removeAllAnimations()
        positionFocusControls(near: point)
        focusIndicatorView.transform = CGAffineTransform(scaleX: 1.18, y: 1.18)
        exposureTrackView.transform = CGAffineTransform(scaleX: 1, y: 1.06)
        exposureIndicatorView.transform = CGAffineTransform(scaleX: 1.18, y: 1.18)
        focusIndicatorView.alpha = 1
        exposureTrackView.alpha = 1
        exposureIndicatorView.alpha = 1
        isExposureControlVisible = true

        UIView.animate(
            withDuration: 0.16,
            delay: 0,
            options: [.curveEaseOut, .beginFromCurrentState]
        ) {
            self.focusIndicatorView.transform = .identity
            self.exposureTrackView.transform = .identity
            self.exposureIndicatorView.transform = .identity
        } completion: { _ in
            self.hideFocusControls(after: 1.25)
        }
    }

    private func positionFocusControls(near point: CGPoint) {
        let viewWidth = Double(shotFrameView.bounds.width)
        let viewHeight = Double(shotFrameView.bounds.height)
        let focusSize = CGFloat(CameraFocusControlLayout.focusSize(forViewWidth: viewWidth, viewHeight: viewHeight))
        let exposureSize = CGFloat(CameraFocusControlLayout.exposureSize(forViewWidth: viewWidth, viewHeight: viewHeight))
        let trackHeight = CGFloat(CameraExposureControlLayout.trackHeight(forViewWidth: viewWidth, viewHeight: viewHeight))
        focusIndicatorView.bounds = CGRect(x: 0, y: 0, width: focusSize, height: focusSize)
        focusIndicatorView.layer.cornerRadius = max(9, focusSize * 0.17)
        exposureIndicatorView.image = UIImage(
            systemName: "sun.max.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: max(13, exposureSize * 0.53), weight: .semibold)
        )

        let placement = CameraFocusControlLayout.placement(
            tapX: Double(point.x),
            tapY: Double(point.y),
            viewWidth: viewWidth,
            viewHeight: viewHeight
        )
        focusIndicatorView.center = CGPoint(
            x: CGFloat(placement.focusCenter.x),
            y: CGFloat(placement.focusCenter.y)
        )

        let size = CGSize(
            width: exposureSize,
            height: exposureSize
        )
        exposureIndicatorView.bounds = CGRect(origin: .zero, size: size)
        exposureIndicatorView.center = CGPoint(
            x: CGFloat(placement.exposureCenter.x),
            y: CGFloat(placement.exposureCenter.y)
        )
        exposureIndicatorRestingCenter = exposureIndicatorView.center
        exposureTrackView.bounds = CGRect(
            x: 0,
            y: 0,
            width: CGFloat(CameraExposureControlLayout.trackWidth),
            height: trackHeight
        )
        exposureTrackView.center = exposureIndicatorView.center
    }

    private func updateExposureIndicator(forTranslationY translationY: CGFloat) {
        let trackHeight = CGFloat(CameraExposureControlLayout.trackHeight(
            forViewWidth: Double(shotFrameView.bounds.width),
            viewHeight: Double(shotFrameView.bounds.height)
        ))
        let trackTravel = trackHeight / 2 - exposureIndicatorView.bounds.height / 2
        let y = min(max(exposureIndicatorRestingCenter.y + translationY, exposureIndicatorRestingCenter.y - trackTravel), exposureIndicatorRestingCenter.y + trackTravel)
        exposureIndicatorView.center = CGPoint(x: exposureIndicatorRestingCenter.x, y: y)
    }

    private func hideFocusControls(after delay: TimeInterval) {
        focusControlsHideWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            UIView.animate(
                withDuration: 0.35,
                delay: 0,
                options: [.curveEaseIn, .beginFromCurrentState]
            ) {
                self.focusIndicatorView.alpha = 0
                self.exposureTrackView.alpha = 0
                self.exposureIndicatorView.alpha = 0
            } completion: { _ in
                self.isExposureControlVisible = false
                self.exposureGestureStartPoint = nil
            }
        }
        focusControlsHideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
    }

    @objc private func openAlbum() {
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
            DispatchQueue.main.async {
                guard status == .authorized || status == .limited else {
                    self.showStatus(self.localized("请允许访问 Luma 相册", "Please allow access to the Luma album"))
                    return
                }

                self.isPresentingLumaAlbum = true
                let albumController = LumaAlbumViewController(albumTitle: self.lumaAlbumTitle, language: self.language) { [weak self] in
                    self?.isPresentingLumaAlbum = false
                }
                let navigation = UINavigationController(rootViewController: albumController)
                navigation.modalPresentationStyle = .fullScreen
                navigation.navigationBar.tintColor = .white
                navigation.navigationBar.barStyle = .black
                self.present(navigation, animated: true)
            }
        }
    }

    @objc private func capturePhoto() {
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()

        guard entitlementStore.canUse(selectedPreset) else {
            showStatus(localized("免费试用已用完，购买 Pro 可永久使用所有滤镜", "Trial used up. Buy Pro to unlock every filter."))
            presentProPurchase()
            return
        }

        warmCurrentFilterForCapture()
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if status == .authorized || status == .limited {
            beginInstantCapture()
        } else {
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
                DispatchQueue.main.async {
                    if status == .authorized || status == .limited {
                        self.beginInstantCapture()
                    } else {
                        self.showStatus(self.localized("请允许保存到相册", "Please allow photo saving"))
                    }
                }
            }
        }
    }

    private func beginInstantCapture() {
        guard CameraCapturePolicy.shouldAllowShutterPress(
            hasPhotoLibraryPermission: true,
            canUseSelectedFilter: entitlementStore.canUse(selectedPreset)
        ) else {
            showStatus(localized("请允许保存到相册", "Please allow photo saving"))
            return
        }

        _ = entitlementStore.consumeTrialIfNeeded(for: selectedPreset)
        updateFilterUI()
        let request = PhotoSaveRequest(
            preset: selectedPreset,
            ratio: selectedRatio,
            intensity: tickSlider.normalizedValue
        )
        registerPendingSave()
        playInstantShutterFeedback()
        if let pickedStillImage {
            saveHighQualityImage(pickedStillImage, request: request)
        } else {
            camera.capturePhoto(context: request)
        }
    }

    private func saveHighQualityImage(_ source: CIImage, request: PhotoSaveRequest) {
        let albumGroup = DispatchGroup()
        let albumLock = NSLock()
        var preparedAlbum: PHAssetCollection?
        var preparedAlbumError: Error?

        albumGroup.enter()
        ensureLumaAlbum { album, error in
            albumLock.lock()
            preparedAlbum = album
            preparedAlbumError = error
            albumLock.unlock()
            albumGroup.leave()
        }

        photoSaveQueue.async {
            var photoData: Data?
            autoreleasepool {
                let output = self.renderFilteredImage(
                    source,
                    preset: request.preset,
                    ratio: request.ratio,
                    intensity: request.intensity,
                    mode: .export
                )
                let shouldTrimEdges = request.preset.outputStyle == .standard
                photoData = self.optimizedPhotoData(
                    from: output,
                    outputStyle: request.preset.outputStyle,
                    shouldTrimEdges: shouldTrimEdges
                )
            }

            guard let photoData else {
                DispatchQueue.main.async {
                    self.finishSaving(NSError(
                        domain: "Luma.Save",
                        code: -1,
                        userInfo: [NSLocalizedDescriptionKey: self.localized("照片渲染失败", "Photo render failed")]
                    ))
                }
                return
            }

            albumGroup.wait()
            albumLock.lock()
            let album = preparedAlbum
            let albumError = preparedAlbumError
            albumLock.unlock()

            if let albumError {
                DispatchQueue.main.async {
                    self.finishSaving(albumError)
                }
                return
            }

            PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                let options = PHAssetResourceCreationOptions()
                options.uniformTypeIdentifier = PhotoExportEncoding.uniformTypeIdentifier
                request.addResource(with: .photo, data: photoData, options: options)
                if
                    let album,
                    let placeholder = request.placeholderForCreatedAsset,
                    let albumRequest = PHAssetCollectionChangeRequest(for: album)
                {
                    albumRequest.addAssets([placeholder] as NSArray)
                }
            } completionHandler: { _, error in
                DispatchQueue.main.async {
                    self.finishSaving(error)
                }
            }
        }
    }

    private func showSavingOverlay(
        message: String,
        isLoading: Bool,
        symbolName: String? = nil,
        symbolColor: UIColor = UIColor(red: 0.67, green: 0.96, blue: 0.94, alpha: 1)
    ) {
        savingStatusLabel.text = message
        view.bringSubviewToFront(savingOverlayView)
        savingOverlayView.isHidden = false

        if isLoading {
            savingSpinner.isHidden = false
            savingStateIconView.isHidden = true
            savingSpinner.startAnimating()
        } else {
            savingSpinner.stopAnimating()
            savingSpinner.isHidden = true
            savingStateIconView.isHidden = false
            savingStateIconView.image = UIImage(
                systemName: symbolName ?? "checkmark.circle.fill",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 38, weight: .semibold)
            )
            savingStateIconView.tintColor = symbolColor
        }

        UIView.animate(withDuration: 0.16) {
            self.savingOverlayView.alpha = 1
        }
    }

    private func hideSavingOverlay(after delay: TimeInterval = 0) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            UIView.animate(withDuration: 0.18) {
                self.savingOverlayView.alpha = 0
            } completion: { _ in
                self.savingSpinner.stopAnimating()
                self.savingOverlayView.isHidden = true
            }
        }
    }

    private func registerPendingSave() {
        pendingSaveCount += 1
        showSaveIndicator()
    }

    private func playInstantShutterFeedback() {
        screenFlashView.layer.removeAllAnimations()
        screenFlashView.alpha = 0.82
        UIView.animate(
            withDuration: 0.18,
            delay: 0,
            options: [.curveEaseOut, .allowUserInteraction]
        ) {
            self.screenFlashView.alpha = 0
        }

        UIView.animate(
            withDuration: 0.08,
            delay: 0,
            options: [.allowUserInteraction, .curveEaseOut]
        ) {
            self.shutterButton.transform = CGAffineTransform(scaleX: 0.92, y: 0.92)
        } completion: { _ in
            UIView.animate(
                withDuration: 0.12,
                delay: 0,
                options: [.allowUserInteraction, .curveEaseOut]
            ) {
                self.shutterButton.transform = .identity
            }
        }
    }

    private func showSaveIndicator() {
        saveIndicatorView.layer.removeAnimation(forKey: "opacity")
        saveIndicatorView.isHidden = false
        saveIndicatorView.startAnimating()
        UIView.animate(
            withDuration: 0.12,
            delay: 0,
            options: [.curveEaseOut, .allowUserInteraction]
        ) {
            self.saveIndicatorView.alpha = 1
        }
    }

    private func hideSaveIndicator() {
        UIView.animate(
            withDuration: 0.18,
            delay: 0,
            options: [.curveEaseOut, .allowUserInteraction]
        ) {
            self.saveIndicatorView.alpha = 0
        } completion: { _ in
            guard self.pendingSaveCount == 0 else { return }
            self.saveIndicatorView.stopAnimating()
            self.saveIndicatorView.isHidden = true
        }
    }

    private func ensureLumaAlbum(completion: @escaping (PHAssetCollection?, Error?) -> Void) {
        if let cachedLumaAlbum {
            completion(cachedLumaAlbum, nil)
            return
        }

        if let album = Self.fetchAlbum(named: lumaAlbumTitle) {
            cachedLumaAlbum = album
            completion(album, nil)
            return
        }

        PHPhotoLibrary.shared().performChanges {
            PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: self.lumaAlbumTitle)
        } completionHandler: { success, error in
            if let error {
                completion(nil, error)
                return
            }

            let album = success ? Self.fetchAlbum(named: self.lumaAlbumTitle) : nil
            self.cachedLumaAlbum = album
            completion(album, nil)
        }
    }

    fileprivate static func fetchAlbum(named title: String) -> PHAssetCollection? {
        let collections = PHAssetCollection.fetchAssetCollections(
            with: .album,
            subtype: .albumRegular,
            options: nil
        )
        var matchedAlbum: PHAssetCollection?
        collections.enumerateObjects { collection, _, stop in
            if collection.localizedTitle == title {
                matchedAlbum = collection
                stop.pointee = true
            }
        }
        return matchedAlbum
    }

    private func optimizedPhotoData(
        from image: CIImage,
        outputStyle: FilterOutputStyle,
        shouldTrimEdges: Bool
    ) -> Data? {
        let normalized = shouldTrimEdges ? image.croppedForExport().normalizedExtent() : image.normalizedExtent()
        let extent = normalized.extent.integral
        guard extent.width > 8, extent.height > 8 else { return nil }
        let colorSpace = renderColorSpace

        let needsOverlayRendering = outputStyle != .standard
        if PhotoExportEncoding.shouldUseDirectCoreImageEncoding(needsOverlayRendering: needsOverlayRendering) {
            let options: [CIImageRepresentationOption: Any] = [
                CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): PhotoExportEncoding.compressionQuality
            ]
            if let directData = ciContext.jpegRepresentation(
                of: normalized,
                colorSpace: colorSpace,
                options: options
            ) {
                return directData
            }
        }

        guard let cgImage = ciContext.createCGImage(
            normalized,
            from: extent,
            format: .RGBX8,
            colorSpace: colorSpace
        ) else { return nil }

        guard let finalImage = framedImage(from: cgImage, outputStyle: outputStyle) else { return nil }
        let imageData = NSMutableData()
        guard let dataDestination = CGImageDestinationCreateWithData(
            imageData,
            PhotoExportEncoding.uniformTypeIdentifier as CFString,
            1,
            nil
        ) else { return nil }
        let properties: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: PhotoExportEncoding.compressionQuality
        ]
        CGImageDestinationAddImage(dataDestination, finalImage, properties as CFDictionary)
        guard CGImageDestinationFinalize(dataDestination) else { return nil }
        return imageData as Data
    }

    private func framedImage(from cgImage: CGImage, outputStyle: FilterOutputStyle) -> CGImage? {
        switch outputStyle {
        case .standard:
            return cgImage
        case .instantPrint:
            return drawInstantPrintFrame(around: cgImage)
        case .blackFilmFrame:
            return drawBlackFilmFrame(around: cgImage)
        case .slideMount:
            return drawSlideMountFrame(around: cgImage)
        case .cinemaStrip:
            return drawCinemaStripFrame(around: cgImage)
        case .contactSheet:
            return drawContactSheetFrame(around: cgImage)
        case .dateStamp:
            return drawDateStamp(onto: cgImage)
        case .flashDiaryFrame:
            return drawFlashDiaryFrame(onto: cgImage)
        case .glassPlate:
            return drawGlassPlateFrame(onto: cgImage)
        case .urbanScan:
            return drawUrbanScanFrame(onto: cgImage)
        }
    }

    private func makeRenderer(width: Int, height: Int) -> UIGraphicsImageRenderer {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
    }

    private func drawInstantPrintFrame(around cgImage: CGImage) -> CGImage? {
        let photoWidth = cgImage.width
        let photoHeight = cgImage.height
        let base = min(photoWidth, photoHeight)
        let outerBorder = max(58, Int(Double(base) * 0.045))
        let innerBorder = max(30, Int(Double(base) * 0.028))
        let totalBorder = outerBorder + innerBorder
        let canvasWidth = photoWidth + totalBorder * 2
        let canvasHeight = photoHeight + totalBorder * 2
        let renderer = makeRenderer(width: canvasWidth, height: canvasHeight)

        return renderer.image { context in
            let cg = context.cgContext
            cg.interpolationQuality = .none
            let canvas = CGRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight)
            UIColor(red: 0.958, green: 0.952, blue: 0.932, alpha: 1).setFill()
            cg.fill(canvas)

            let cardRect = canvas.insetBy(dx: CGFloat(outerBorder), dy: CGFloat(outerBorder))
            UIColor(red: 0.992, green: 0.988, blue: 0.974, alpha: 1).setFill()
            UIBezierPath(rect: cardRect).fill()

            let photoRect = cardRect.insetBy(dx: CGFloat(innerBorder), dy: CGFloat(innerBorder))
            UIImage(cgImage: cgImage).draw(in: photoRect)

            UIColor(white: 0, alpha: 0.11).setStroke()
            let shadowLine = UIBezierPath(rect: photoRect.insetBy(dx: -1, dy: -1))
            shadowLine.lineWidth = 2
            shadowLine.stroke()

            UIColor(white: 0, alpha: 0.045).setStroke()
            let cardLine = UIBezierPath(rect: cardRect.insetBy(dx: 1, dy: 1))
            cardLine.lineWidth = 1
            cardLine.stroke()
        }.cgImage
    }

    private func drawBlackFilmFrame(around cgImage: CGImage) -> CGImage? {
        let photoWidth = cgImage.width
        let photoHeight = cgImage.height
        let base = min(photoWidth, photoHeight)
        let side = max(130, Int(Double(base) * 0.105))
        let top = max(86, Int(Double(base) * 0.065))
        let bottom = max(110, Int(Double(base) * 0.075))
        let renderer = makeRenderer(width: photoWidth + side * 2, height: photoHeight + top + bottom)

        return renderer.image { context in
            let cg = context.cgContext
            cg.interpolationQuality = .none
            UIColor(white: 0.006, alpha: 1).setFill()
            cg.fill(CGRect(x: 0, y: 0, width: photoWidth + side * 2, height: photoHeight + top + bottom))

            let photoRect = CGRect(x: side, y: top, width: photoWidth, height: photoHeight)
            UIImage(cgImage: cgImage).draw(in: photoRect)

            drawFilmMarks(in: cg, canvas: CGRect(x: 0, y: 0, width: photoWidth + side * 2, height: photoHeight + top + bottom), photoRect: photoRect)
        }.cgImage
    }

    private func drawSlideMountFrame(around cgImage: CGImage) -> CGImage? {
        let photoWidth = cgImage.width
        let photoHeight = cgImage.height
        let base = min(photoWidth, photoHeight)
        let side = max(150, Int(Double(base) * 0.125))
        let top = max(145, Int(Double(base) * 0.115))
        let bottom = max(170, Int(Double(base) * 0.135))
        let renderer = makeRenderer(width: photoWidth + side * 2, height: photoHeight + top + bottom)

        return renderer.image { context in
            let cg = context.cgContext
            cg.interpolationQuality = .none
            let canvas = CGRect(x: 0, y: 0, width: photoWidth + side * 2, height: photoHeight + top + bottom)
            UIColor(red: 0.88, green: 0.84, blue: 0.76, alpha: 1).setFill()
            cg.fill(canvas)
            UIColor(red: 0.16, green: 0.18, blue: 0.18, alpha: 1).setFill()
            let photoRect = CGRect(x: side, y: top, width: photoWidth, height: photoHeight)
            cg.fill(photoRect.insetBy(dx: -18, dy: -18))
            UIImage(cgImage: cgImage).draw(in: photoRect)

            drawSmallText("LUMA COLOR 100", in: CGRect(x: side, y: 34, width: photoWidth, height: 40), color: UIColor(red: 0.24, green: 0.20, blue: 0.14, alpha: 0.82), size: 30, alignment: .center)
            drawSmallText("MOUNT 35", in: CGRect(x: CGFloat(side), y: canvas.maxY - CGFloat(bottom) + 54, width: CGFloat(photoWidth), height: 42), color: UIColor(red: 0.24, green: 0.20, blue: 0.14, alpha: 0.72), size: 30, alignment: .center)
        }.cgImage
    }

    private func drawCinemaStripFrame(around cgImage: CGImage) -> CGImage? {
        let photoWidth = cgImage.width
        let photoHeight = cgImage.height
        let base = min(photoWidth, photoHeight)
        let side = max(118, Int(Double(base) * 0.092))
        let topBottom = max(120, Int(Double(base) * 0.09))
        let renderer = makeRenderer(width: photoWidth + side * 2, height: photoHeight + topBottom * 2)

        return renderer.image { context in
            let cg = context.cgContext
            cg.interpolationQuality = .none
            let canvas = CGRect(x: 0, y: 0, width: photoWidth + side * 2, height: photoHeight + topBottom * 2)
            UIColor(white: 0.004, alpha: 1).setFill()
            cg.fill(canvas)
            let photoRect = CGRect(x: side, y: topBottom, width: photoWidth, height: photoHeight)
            UIImage(cgImage: cgImage).draw(in: photoRect)

            drawSprockets(in: cg, sideRect: CGRect(x: 28, y: topBottom, width: 58, height: photoHeight), count: 9)
            drawSprockets(in: cg, sideRect: CGRect(x: canvas.maxX - 86, y: CGFloat(topBottom), width: 58, height: CGFloat(photoHeight)), count: 9)
            drawSmallText("CINE STILL 24", in: CGRect(x: side, y: 40, width: photoWidth, height: 42), color: UIColor(red: 0.82, green: 0.58, blue: 0.30, alpha: 0.86), size: 28, alignment: .left)
            drawSmallText("FRAME 08", in: CGRect(x: CGFloat(side), y: canvas.maxY - 78, width: CGFloat(photoWidth), height: 42), color: UIColor(red: 0.82, green: 0.58, blue: 0.30, alpha: 0.72), size: 28, alignment: .right)
        }.cgImage
    }

    private func drawContactSheetFrame(around cgImage: CGImage) -> CGImage? {
        let photoWidth = cgImage.width
        let photoHeight = cgImage.height
        let base = min(photoWidth, photoHeight)
        let side = max(105, Int(Double(base) * 0.082))
        let top = max(135, Int(Double(base) * 0.105))
        let bottom = max(185, Int(Double(base) * 0.145))
        let renderer = makeRenderer(width: photoWidth + side * 2, height: photoHeight + top + bottom)

        return renderer.image { context in
            let cg = context.cgContext
            cg.interpolationQuality = .none
            let canvas = CGRect(x: 0, y: 0, width: photoWidth + side * 2, height: photoHeight + top + bottom)
            UIColor(white: 0.012, alpha: 1).setFill()
            cg.fill(canvas)
            let photoRect = CGRect(x: side, y: top, width: photoWidth, height: photoHeight)
            UIImage(cgImage: cgImage).draw(in: photoRect)

            UIColor(red: 1, green: 0.34, blue: 0.16, alpha: 0.74).setStroke()
            let line = UIBezierPath()
            line.lineWidth = 5
            line.move(to: CGPoint(x: photoRect.minX, y: 76))
            line.addLine(to: CGPoint(x: photoRect.maxX, y: 76))
            line.move(to: CGPoint(x: photoRect.minX, y: canvas.maxY - 86))
            line.addLine(to: CGPoint(x: photoRect.maxX, y: canvas.maxY - 86))
            line.stroke()

            drawSmallText("PROOF 400  +1", in: CGRect(x: side, y: 28, width: photoWidth, height: 42), color: UIColor(red: 1, green: 0.38, blue: 0.17, alpha: 0.86), size: 28, alignment: .left)
            drawSmallText("LUMA CONTACT", in: CGRect(x: CGFloat(side), y: canvas.maxY - 68, width: CGFloat(photoWidth), height: 42), color: UIColor(red: 1, green: 0.38, blue: 0.17, alpha: 0.76), size: 28, alignment: .right)
        }.cgImage
    }

    private func drawDateStamp(onto cgImage: CGImage) -> CGImage? {
        let photoWidth = cgImage.width
        let photoHeight = cgImage.height
        let renderer = makeRenderer(width: photoWidth, height: photoHeight)

        return renderer.image { _ in
            UIImage(cgImage: cgImage).draw(in: CGRect(x: 0, y: 0, width: photoWidth, height: photoHeight))

            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy.MM.dd"
            let stamp = formatter.string(from: Date())
            let inset = max(30, Int(Double(min(photoWidth, photoHeight)) * 0.035))
            let size = max(28, CGFloat(min(photoWidth, photoHeight)) * 0.032)
            let stampRect = CGRect(
                x: CGFloat(inset),
                y: CGFloat(photoHeight - inset) - size * 1.4,
                width: CGFloat(photoWidth - inset * 2),
                height: size * 1.4
            )

            drawSmallText(
                stamp,
                in: stampRect,
                color: UIColor(red: 1, green: 0.48, blue: 0.16, alpha: 0.92),
                size: size,
                alignment: .right
            )
        }.cgImage
    }

    private func drawFlashDiaryFrame(onto cgImage: CGImage) -> CGImage? {
        let photoWidth = cgImage.width
        let photoHeight = cgImage.height
        let base = CGFloat(min(photoWidth, photoHeight))
        let cornerEdge = max(18, base * 0.022)
        let hudEdge = max(42, base * 0.048)
        let cornerLength = max(92, base * 0.10)
        let lineWidth = max(3, base * 0.0034)
        let renderer = makeRenderer(width: photoWidth, height: photoHeight)

        return renderer.image { context in
            let cg = context.cgContext
            cg.interpolationQuality = .none
            let canvas = CGRect(x: 0, y: 0, width: photoWidth, height: photoHeight)
            UIImage(cgImage: cgImage).draw(in: canvas)

            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [
                    UIColor(red: 0.92, green: 0.98, blue: 1.00, alpha: 0.78).cgColor,
                    UIColor(red: 0.72, green: 0.88, blue: 1.00, alpha: 0.34).cgColor,
                    UIColor.clear.cgColor
                ] as CFArray,
                locations: [0, 0.42, 1]
            ) {
                cg.drawRadialGradient(
                    gradient,
                    startCenter: CGPoint(x: canvas.minX - canvas.width * 0.02, y: canvas.minY - canvas.height * 0.06),
                    startRadius: 0,
                    endCenter: CGPoint(x: canvas.minX - canvas.width * 0.02, y: canvas.minY - canvas.height * 0.06),
                    endRadius: canvas.width * 0.68,
                    options: [.drawsAfterEndLocation]
                )
            }

            if let vignette = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [
                    UIColor.clear.cgColor,
                    UIColor(white: 0, alpha: 0.12).cgColor,
                    UIColor(white: 0, alpha: 0.36).cgColor
                ] as CFArray,
                locations: [0, 0.68, 1]
            ) {
                cg.drawRadialGradient(
                    vignette,
                    startCenter: CGPoint(x: canvas.midX, y: canvas.midY),
                    startRadius: min(canvas.width, canvas.height) * 0.14,
                    endCenter: CGPoint(x: canvas.midX, y: canvas.midY),
                    endRadius: max(canvas.width, canvas.height) * 0.70,
                    options: [.drawsAfterEndLocation]
                )
            }

            let cornerRect = canvas.insetBy(dx: cornerEdge, dy: cornerEdge)
            let hudRect = canvas.insetBy(dx: hudEdge, dy: hudEdge)
            UIColor(red: 0.82, green: 0.96, blue: 1.00, alpha: 0.78).setStroke()
            let guide = UIBezierPath()
            guide.lineWidth = lineWidth
            guide.lineCapStyle = .round
            drawCornerLines(in: guide, rect: cornerRect, length: cornerLength)
            guide.stroke()

            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy.MM.dd"
            let stamp = formatter.string(from: Date())
            drawSmallText(
                stamp,
                in: CGRect(
                    x: hudRect.minX,
                    y: hudRect.maxY - max(42, base * 0.046),
                    width: hudRect.width,
                    height: max(36, base * 0.040)
                ),
                color: UIColor(red: 1.00, green: 0.52, blue: 0.20, alpha: 0.92),
                size: max(18, base * 0.020),
                alignment: .right
            )

            UIColor(red: 1.00, green: 0.18, blue: 0.14, alpha: 0.90).setFill()
            let recDot = CGRect(
                x: hudRect.minX,
                y: hudRect.minY + max(16, base * 0.018),
                width: max(15, base * 0.018),
                height: max(15, base * 0.018)
            )
            UIBezierPath(ovalIn: recDot).fill()

            drawSmallText(
                "REC  FLASH ON",
                in: CGRect(
                    x: recDot.maxX + max(10, base * 0.012),
                    y: hudRect.minY + max(8, base * 0.010),
                    width: hudRect.width * 0.52,
                    height: max(32, base * 0.036)
                ),
                color: UIColor(red: 0.82, green: 0.96, blue: 1.00, alpha: 0.84),
                size: max(14, base * 0.016),
                alignment: .left
            )

            drawSmallText(
                "CCD 8.0M",
                in: CGRect(
                    x: hudRect.maxX - hudRect.width * 0.34,
                    y: hudRect.minY + max(8, base * 0.010),
                    width: hudRect.width * 0.34,
                    height: max(32, base * 0.036)
                ),
                color: UIColor(red: 0.82, green: 0.96, blue: 1.00, alpha: 0.72),
                size: max(14, base * 0.016),
                alignment: .right
            )

            let batteryRect = CGRect(
                x: hudRect.maxX - max(78, base * 0.084),
                y: hudRect.maxY - max(84, base * 0.092),
                width: max(50, base * 0.056),
                height: max(22, base * 0.025)
            )
            UIColor(red: 0.82, green: 0.96, blue: 1.00, alpha: 0.70).setStroke()
            let battery = UIBezierPath(roundedRect: batteryRect, cornerRadius: max(3, base * 0.003))
            battery.lineWidth = max(2, base * 0.002)
            battery.stroke()
            UIColor(red: 0.82, green: 0.96, blue: 1.00, alpha: 0.50).setFill()
            cg.fill(CGRect(x: batteryRect.maxX + 3, y: batteryRect.midY - batteryRect.height * 0.23, width: max(4, base * 0.004), height: batteryRect.height * 0.46))
        }.cgImage
    }

    private func drawGlassPlateFrame(onto cgImage: CGImage) -> CGImage? {
        let photoWidth = cgImage.width
        let photoHeight = cgImage.height
        let base = CGFloat(min(photoWidth, photoHeight))
        let inset = max(18, base * 0.018)
        let fineInset = max(8, base * 0.008)
        let cornerRadius = max(22, base * 0.026)
        let renderer = makeRenderer(width: photoWidth, height: photoHeight)

        return renderer.image { context in
            let cg = context.cgContext
            cg.interpolationQuality = .none
            let canvas = CGRect(x: 0, y: 0, width: photoWidth, height: photoHeight)
            UIImage(cgImage: cgImage).draw(in: canvas)

            let outerRect = canvas.insetBy(dx: inset, dy: inset)
            let outerPath = UIBezierPath(roundedRect: outerRect, cornerRadius: cornerRadius)
            UIColor(white: 1, alpha: 0.34).setStroke()
            outerPath.lineWidth = max(2, base * 0.0022)
            outerPath.stroke()

            let innerRect = outerRect.insetBy(dx: fineInset, dy: fineInset)
            let innerPath = UIBezierPath(roundedRect: innerRect, cornerRadius: max(12, cornerRadius - fineInset))
            UIColor(red: 0.60, green: 1, blue: 0.96, alpha: 0.34).setStroke()
            innerPath.lineWidth = max(1, base * 0.0012)
            innerPath.stroke()

            let highlight = UIBezierPath()
            highlight.lineWidth = max(2, base * 0.002)
            highlight.move(to: CGPoint(x: outerRect.minX + outerRect.width * 0.14, y: outerRect.minY + outerRect.height * 0.08))
            highlight.addLine(to: CGPoint(x: outerRect.maxX - outerRect.width * 0.18, y: outerRect.minY + outerRect.height * 0.08))
            UIColor(white: 1, alpha: 0.20).setStroke()
            highlight.stroke()
        }.cgImage
    }

    private func drawUrbanScanFrame(onto cgImage: CGImage) -> CGImage? {
        let photoWidth = cgImage.width
        let photoHeight = cgImage.height
        let base = CGFloat(min(photoWidth, photoHeight))
        let border = max(16, base * 0.018)
        let renderer = makeRenderer(width: photoWidth, height: photoHeight)

        return renderer.image { context in
            let cg = context.cgContext
            cg.interpolationQuality = .none
            let canvas = CGRect(x: 0, y: 0, width: CGFloat(photoWidth), height: CGFloat(photoHeight))
            UIImage(cgImage: cgImage).draw(in: canvas)

            UIColor(white: 0, alpha: 0.30).setStroke()
            let borderPath = UIBezierPath(rect: canvas.insetBy(dx: border, dy: border))
            borderPath.lineWidth = max(4, base * 0.004)
            borderPath.stroke()

            UIColor(white: 0, alpha: 0.62).setFill()
            cg.fill(CGRect(x: 0, y: 0, width: canvas.width, height: border))
            cg.fill(CGRect(x: 0, y: canvas.maxY - border, width: canvas.width, height: border))
            cg.fill(CGRect(x: 0, y: 0, width: border, height: canvas.height))
            cg.fill(CGRect(x: canvas.maxX - border, y: 0, width: border, height: canvas.height))

            let tickLength = max(18, base * 0.022)
            let tickWidth = max(2, base * 0.002)
            UIColor(red: 0.74, green: 0.86, blue: 0.82, alpha: 0.72).setStroke()
            let ticks = UIBezierPath()
            ticks.lineWidth = tickWidth
            for i in 0..<6 {
                let progress = CGFloat(i + 1) / 7
                let x = canvas.minX + canvas.width * progress
                ticks.move(to: CGPoint(x: x, y: border * 0.34))
                ticks.addLine(to: CGPoint(x: x, y: border * 0.34 + tickLength))
                ticks.move(to: CGPoint(x: x, y: canvas.maxY - border * 0.34))
                ticks.addLine(to: CGPoint(x: x, y: canvas.maxY - border * 0.34 - tickLength))
            }
            for i in 0..<4 {
                let progress = CGFloat(i + 1) / 5
                let y = canvas.minY + canvas.height * progress
                ticks.move(to: CGPoint(x: border * 0.34, y: y))
                ticks.addLine(to: CGPoint(x: border * 0.34 + tickLength, y: y))
                ticks.move(to: CGPoint(x: canvas.maxX - border * 0.34, y: y))
                ticks.addLine(to: CGPoint(x: canvas.maxX - border * 0.34 - tickLength, y: y))
            }
            ticks.stroke()

            drawSmallText("URBN NEG", in: CGRect(x: border * 1.3, y: border * 0.36, width: canvas.width - border * 2.6, height: border * 0.8), color: UIColor(red: 0.74, green: 0.86, blue: 0.82, alpha: 0.70), size: max(18, base * 0.018), alignment: .left)
        }.cgImage
    }

    private func drawFilmMarks(in context: CGContext, canvas: CGRect, photoRect: CGRect) {
        UIColor(red: 1, green: 0.36, blue: 0.12, alpha: 0.82).setStroke()
        let guide = UIBezierPath()
        guide.lineWidth = 4
        guide.move(to: CGPoint(x: photoRect.minX, y: canvas.minY + 38))
        guide.addLine(to: CGPoint(x: photoRect.maxX, y: canvas.minY + 38))
        guide.move(to: CGPoint(x: photoRect.minX, y: canvas.maxY - 42))
        guide.addLine(to: CGPoint(x: photoRect.maxX, y: canvas.maxY - 42))
        guide.stroke()

        drawSprockets(in: context, sideRect: CGRect(x: 28, y: photoRect.minY + 20, width: 58, height: photoRect.height - 40), count: 8)
        drawSprockets(in: context, sideRect: CGRect(x: canvas.maxX - 86, y: photoRect.minY + 20, width: 58, height: photoRect.height - 40), count: 8)
        drawVerticalText("LUMA 400  FILM GATE", in: CGRect(x: 80, y: photoRect.minY, width: 42, height: photoRect.height), color: UIColor(red: 1, green: 0.42, blue: 0.15, alpha: 0.9), size: 30)
        drawVerticalText("FRAME 27", in: CGRect(x: canvas.maxX - 122, y: photoRect.minY, width: 42, height: photoRect.height), color: UIColor(red: 1, green: 0.42, blue: 0.15, alpha: 0.78), size: 28)
    }

    private func drawSprockets(in context: CGContext, sideRect: CGRect, count: Int) {
        guard count > 0 else { return }
        UIColor(white: 0.12, alpha: 1).setFill()
        let spacing = sideRect.height / CGFloat(count)
        for index in 0..<count {
            let rect = CGRect(
                x: sideRect.midX - sideRect.width * 0.32,
                y: sideRect.minY + spacing * CGFloat(index) + spacing * 0.24,
                width: sideRect.width * 0.64,
                height: spacing * 0.38
            )
            UIBezierPath(roundedRect: rect, cornerRadius: min(rect.width, rect.height) * 0.18).fill()
        }
    }

    private func drawCornerLines(in path: UIBezierPath, rect: CGRect, length: CGFloat) {
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + length))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + length, y: rect.minY))

        path.move(to: CGPoint(x: rect.maxX - length, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + length))

        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - length))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - length, y: rect.maxY))

        path.move(to: CGPoint(x: rect.minX + length, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - length))
    }

    private func drawFlashStar(center: CGPoint, radius: CGFloat, color: UIColor) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        context.saveGState()
        color.setFill()
        color.withAlphaComponent(0.44).setStroke()

        let diamond = UIBezierPath()
        diamond.move(to: CGPoint(x: center.x, y: center.y - radius))
        diamond.addLine(to: CGPoint(x: center.x + radius * 0.22, y: center.y - radius * 0.22))
        diamond.addLine(to: CGPoint(x: center.x + radius, y: center.y))
        diamond.addLine(to: CGPoint(x: center.x + radius * 0.22, y: center.y + radius * 0.22))
        diamond.addLine(to: CGPoint(x: center.x, y: center.y + radius))
        diamond.addLine(to: CGPoint(x: center.x - radius * 0.22, y: center.y + radius * 0.22))
        diamond.addLine(to: CGPoint(x: center.x - radius, y: center.y))
        diamond.addLine(to: CGPoint(x: center.x - radius * 0.22, y: center.y - radius * 0.22))
        diamond.close()
        diamond.fill()

        let rays = UIBezierPath()
        rays.lineWidth = max(2, radius * 0.06)
        rays.lineCapStyle = .round
        rays.move(to: CGPoint(x: center.x, y: center.y - radius * 1.44))
        rays.addLine(to: CGPoint(x: center.x, y: center.y - radius * 1.16))
        rays.move(to: CGPoint(x: center.x + radius * 1.44, y: center.y))
        rays.addLine(to: CGPoint(x: center.x + radius * 1.16, y: center.y))
        rays.move(to: CGPoint(x: center.x, y: center.y + radius * 1.44))
        rays.addLine(to: CGPoint(x: center.x, y: center.y + radius * 1.16))
        rays.move(to: CGPoint(x: center.x - radius * 1.44, y: center.y))
        rays.addLine(to: CGPoint(x: center.x - radius * 1.16, y: center.y))
        rays.stroke()

        context.restoreGState()
    }

    private func drawHeart(center: CGPoint, size: CGFloat, color: UIColor) {
        let width = size
        let height = size * 0.88
        let rect = CGRect(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height)
        let path = UIBezierPath()
        path.move(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addCurve(
            to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.34),
            controlPoint1: CGPoint(x: rect.midX - rect.width * 0.46, y: rect.maxY - rect.height * 0.22),
            controlPoint2: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.68)
        )
        path.addCurve(
            to: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.24),
            controlPoint1: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.02),
            controlPoint2: CGPoint(x: rect.midX - rect.width * 0.24, y: rect.minY)
        )
        path.addCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.34),
            controlPoint1: CGPoint(x: rect.midX + rect.width * 0.24, y: rect.minY),
            controlPoint2: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.02)
        )
        path.addCurve(
            to: CGPoint(x: rect.midX, y: rect.maxY),
            controlPoint1: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.68),
            controlPoint2: CGPoint(x: rect.midX + rect.width * 0.46, y: rect.maxY - rect.height * 0.22)
        )
        color.setFill()
        path.fill()
    }

    private func drawVerticalText(_ text: String, in rect: CGRect, color: UIColor, size: CGFloat) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        context.saveGState()
        context.translateBy(x: rect.midX, y: rect.midY)
        context.rotate(by: -.pi / 2)
        let rotatedRect = CGRect(x: -rect.height / 2, y: -rect.width / 2, width: rect.height, height: rect.width)
        drawSmallText(text, in: rotatedRect, color: color, size: size, alignment: .center)
        context.restoreGState()
    }

    private func drawSmallText(
        _ text: String,
        in rect: CGRect,
        color: UIColor,
        size: CGFloat,
        alignment: NSTextAlignment
    ) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = alignment
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedDigitSystemFont(ofSize: size, weight: .bold),
            .foregroundColor: color,
            .paragraphStyle: paragraph,
            .kern: 1.4
        ]
        (text as NSString).draw(in: rect, withAttributes: attributes)
    }

    private func finishSaving(_ error: Error?) {
        pendingSaveCount = max(0, pendingSaveCount - 1)
        if let error {
            showStatus("\(localized("保存失败", "Save failed"))：\(error.localizedDescription)", duration: 2.6)
            if pendingSaveCount == 0 {
                hideSaveIndicator()
            }
        } else {
            updateFilterUI()
            if pendingSaveCount == 0 {
                hideSaveIndicator()
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        }
    }

    @objc private func flipCamera() {
        pickedStillImage = nil
        previewImageView.image = nil
        backgroundImageView.image = nil
        hideStatus()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        camera.flip()
    }

    @objc private func toggleFlash() {
        guard CameraFlashPolicy.isFlashButtonEnabled(canToggleTorch: camera.canToggleTorch) else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        camera.toggleTorch()
    }

    private func updateFlashUI(isAvailable: Bool = true) {
        let available = isAvailable && camera.canToggleTorch
        flashButton.isHidden = false
        flashButton.isEnabled = CameraFlashPolicy.isFlashButtonEnabled(canToggleTorch: available)
        flashButton.alpha = available ? 1 : 0.68
        let symbol = camera.isTorchOn ? "bolt.fill" : "bolt.slash"
        let icon = UIImage(
            systemName: symbol,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 8, weight: .bold)
        )
        flashButton.setImage(icon, for: .normal)
        flashButton.tintColor = .white
    }

    private func styleEmbossedButton(_ button: UIButton, cornerRadius: CGFloat) {
        button.tintColor = .white
        button.backgroundColor = UIColor(red: 0.035, green: 0.04, blue: 0.04, alpha: 0.95)
        button.layer.cornerRadius = cornerRadius
        button.layer.cornerCurve = .continuous
        button.layer.borderWidth = 1
        button.layer.borderColor = UIColor(white: 1, alpha: 0.06).cgColor
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOpacity = 0.48
        button.layer.shadowRadius = 14
        button.layer.shadowOffset = CGSize(width: 0, height: 8)
    }

    func cameraController(_ controller: CameraController, didOutput image: CIImage) {
        guard pickedStillImage == nil else { return }
        currentInputImage = image
        renderCurrentImage()
        warmCurrentFilterForCapture()
    }

    private func warmCurrentFilterForCapture() {
        let preset = selectedPreset
        DispatchQueue.global(qos: .utility).async {
            preset.prepareForCapture()
        }
    }

    func cameraController(_ controller: CameraController, didCapturePhoto image: CIImage) {
        saveHighQualityImage(
            image,
            request: PhotoSaveRequest(
                preset: selectedPreset,
                ratio: selectedRatio,
                intensity: tickSlider.normalizedValue
            )
        )
    }

    func cameraController(_ controller: CameraController, didCapturePhoto image: CIImage, context: Any?) {
        guard let request = context as? PhotoSaveRequest else {
            saveHighQualityImage(
                image,
                request: PhotoSaveRequest(
                    preset: selectedPreset,
                    ratio: selectedRatio,
                    intensity: tickSlider.normalizedValue
                )
            )
            return
        }

        saveHighQualityImage(image, request: request)
    }

    func cameraControllerShouldUsePreviewFrameForPhoto(_ controller: CameraController) {
        guard let currentInputImage else {
            finishSaving(NSError(
                domain: "Luma.Save",
                code: -2,
                userInfo: [NSLocalizedDescriptionKey: localized("模拟器没有可保存的预览画面", "No preview frame is available in Simulator.")]
            ))
            showStatus(localized("模拟器没有可保存的预览画面", "No preview frame is available in Simulator."))
            return
        }

        saveHighQualityImage(
            currentInputImage,
            request: PhotoSaveRequest(
                preset: selectedPreset,
                ratio: selectedRatio,
                intensity: tickSlider.normalizedValue
            )
        )
    }

    func cameraControllerShouldUsePreviewFrameForPhoto(_ controller: CameraController, context: Any?) {
        guard let currentInputImage else {
            finishSaving(NSError(
                domain: "Luma.Save",
                code: -2,
                userInfo: [NSLocalizedDescriptionKey: localized("模拟器没有可保存的预览画面", "No preview frame is available in Simulator.")]
            ))
            showStatus(localized("模拟器没有可保存的预览画面", "No preview frame is available in Simulator."))
            return
        }

        guard let request = context as? PhotoSaveRequest else {
            saveHighQualityImage(
                currentInputImage,
                request: PhotoSaveRequest(
                    preset: selectedPreset,
                    ratio: selectedRatio,
                    intensity: tickSlider.normalizedValue
                )
            )
            return
        }

        saveHighQualityImage(currentInputImage, request: request)
    }

    func cameraController(_ controller: CameraController, didFail message: String) {
        hideStatus()
        let image = placeholderImage()
        previewImageView.image = image
        backgroundImageView.image = image
    }

    func cameraController(_ controller: CameraController, didFail message: String, context: Any?) {
        finishSaving(NSError(
            domain: "Luma.Capture",
            code: -3,
            userInfo: [NSLocalizedDescriptionKey: message]
        ))
        guard context == nil else { return }
        cameraController(controller, didFail: message)
    }

    func cameraController(_ controller: CameraController, didChangeTorchAvailable isAvailable: Bool) {
        updateFlashUI(isAvailable: isAvailable)
    }

    private func placeholderImage() -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 1100))
        return renderer.image { context in
            let cg = context.cgContext
            let rect = CGRect(x: 0, y: 0, width: 900, height: 1100)
            let colors = [
                UIColor(red: 0.23, green: 0.28, blue: 0.25, alpha: 1).cgColor,
                UIColor(red: 0.62, green: 0.55, blue: 0.42, alpha: 1).cgColor,
                UIColor(red: 0.08, green: 0.13, blue: 0.13, alpha: 1).cgColor
            ] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.54, 1])!
            cg.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 900, y: 1100), options: [])

            cg.setFillColor(UIColor(white: 1, alpha: 0.08).cgColor)
            cg.saveGState()
            cg.translateBy(x: 360, y: -120)
            cg.rotate(by: 0.52)
            cg.fill(CGRect(x: 0, y: 0, width: 80, height: 1350))
            cg.restoreGState()

            cg.setFillColor(UIColor(white: 1, alpha: 0.12).cgColor)
            cg.saveGState()
            cg.translateBy(x: 720, y: 180)
            cg.rotate(by: 0.52)
            cg.fill(CGRect(x: 0, y: 0, width: 170, height: 1120))
            cg.restoreGState()

            cg.setStrokeColor(UIColor(white: 1, alpha: 0.18).cgColor)
            cg.setLineWidth(2)
            [rect.width / 3, rect.width * 2 / 3].forEach { x in
                cg.move(to: CGPoint(x: x, y: 0))
                cg.addLine(to: CGPoint(x: x, y: rect.height))
            }
            [rect.height / 3, rect.height * 2 / 3].forEach { y in
                cg.move(to: CGPoint(x: 0, y: y))
                cg.addLine(to: CGPoint(x: rect.width, y: y))
            }
            cg.strokePath()
        }
    }
}

private final class LumaAlbumViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    private let albumTitle: String
    private let language: AppLanguage
    private let onDismiss: () -> Void
    private let collectionView: UICollectionView
    private let emptyLabel = UILabel()
    private var assets: PHFetchResult<PHAsset>?
    private var isSelectionMode = false
    private var selectedAssetIdentifiers = Set<String>()
    private var didNotifyDismiss = false

    init(albumTitle: String, language: AppLanguage, onDismiss: @escaping () -> Void) {
        self.albumTitle = albumTitle
        self.language = language
        self.onDismiss = onDismiss
        let layout = UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 2
        layout.minimumLineSpacing = 2
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        title = "Luma"
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            image: UIImage(systemName: "chevron.left"),
            style: .plain,
            target: self,
            action: #selector(closeAlbum)
        )
        updateSelectionNavigation()

        collectionView.backgroundColor = .black
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.alwaysBounceVertical = true
        collectionView.register(LumaAlbumCell.self, forCellWithReuseIdentifier: LumaAlbumCell.reuseIdentifier)
        collectionView.translatesAutoresizingMaskIntoConstraints = false

        emptyLabel.text = localized("暂无 Luma 照片", "No Luma photos yet")
        emptyLabel.font = .roundedSystemFont(ofSize: 16, weight: .semibold)
        emptyLabel.textColor = UIColor(white: 1, alpha: 0.5)
        emptyLabel.textAlignment = .center
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(collectionView)
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
            emptyLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24)
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        fetchAssets()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed || navigationController?.isBeingDismissed == true {
            notifyDismissIfNeeded()
        }
    }

    @objc private func closeAlbum() {
        notifyDismissIfNeeded()
        dismiss(animated: true)
    }

    private func notifyDismissIfNeeded() {
        guard !didNotifyDismiss else { return }
        didNotifyDismiss = true
        onDismiss()
    }

    private func localized(_ chinese: String, _ english: String) -> String {
        language == .chinese ? chinese : english
    }

    private func updateSelectionNavigation() {
        if isSelectionMode {
            let deleteItem = UIBarButtonItem(
                title: localized("删除", "Delete"),
                style: .plain,
                target: self,
                action: #selector(confirmDeleteSelected)
            )
            deleteItem.isEnabled = !selectedAssetIdentifiers.isEmpty
            let cancelItem = UIBarButtonItem(
                title: localized("取消", "Cancel"),
                style: .plain,
                target: self,
                action: #selector(cancelSelectionMode)
            )
            navigationItem.rightBarButtonItems = [cancelItem, deleteItem]
        } else {
            navigationItem.rightBarButtonItems = [
                UIBarButtonItem(
                    title: localized("选择", "Select"),
                    style: .plain,
                    target: self,
                    action: #selector(enterSelectionMode)
                )
            ]
        }
    }

    @objc private func enterSelectionMode() {
        isSelectionMode = true
        selectedAssetIdentifiers.removeAll()
        updateSelectionNavigation()
        updateVisibleSelectionCells()
    }

    @objc private func cancelSelectionMode() {
        isSelectionMode = false
        selectedAssetIdentifiers.removeAll()
        updateSelectionNavigation()
        updateVisibleSelectionCells()
    }

    @objc private func confirmDeleteSelected() {
        guard !selectedAssetIdentifiers.isEmpty else { return }
        let count = selectedAssetIdentifiers.count
        let alert = UIAlertController(
            title: localized("删除照片", "Delete Photos"),
            message: localized("删除选中的 \(count) 张 Luma 照片？", "Delete \(count) selected Luma photos?"),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: localized("取消", "Cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: localized("删除", "Delete"), style: .destructive) { [weak self] _ in
            self?.deleteSelectedPhotos()
        })
        present(alert, animated: true)
    }

    private func deleteSelectedPhotos() {
        let identifiers = Array(selectedAssetIdentifiers)
        let assetsToDelete = PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: nil)
        PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets(assetsToDelete)
        } completionHandler: { [weak self] success, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                if success {
                    self.isSelectionMode = false
                    self.selectedAssetIdentifiers.removeAll()
                    self.updateSelectionNavigation()
                    self.fetchAssets()
                }
            }
        }
    }

    private func fetchAssets() {
        guard let album = ViewController.fetchAlbum(named: albumTitle) else {
            assets = nil
            collectionView.reloadData()
            emptyLabel.isHidden = false
            return
        }

        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        assets = PHAsset.fetchAssets(in: album, options: options)
        selectedAssetIdentifiers = selectedAssetIdentifiers.filter { identifier in
            PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).count > 0
        }
        collectionView.reloadData()
        emptyLabel.isHidden = (assets?.count ?? 0) > 0
        updateSelectionNavigation()
    }

    private func updateVisibleSelectionCells() {
        UIView.performWithoutAnimation {
            for indexPath in collectionView.indexPathsForVisibleItems {
                guard
                    let asset = assets?.object(at: indexPath.item),
                    let cell = collectionView.cellForItem(at: indexPath) as? LumaAlbumCell
                else { continue }
                cell.setSelectionMode(isSelectionMode, selected: selectedAssetIdentifiers.contains(asset.localIdentifier))
            }
        }
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        assets?.count ?? 0
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        guard
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: LumaAlbumCell.reuseIdentifier,
                for: indexPath
            ) as? LumaAlbumCell,
            let asset = assets?.object(at: indexPath.item)
        else {
            return UICollectionViewCell()
        }

        let scale = UIScreen.main.scale
        let side = max(220, collectionView.bounds.width / 3 * scale)
        cell.configure(with: asset, targetSize: CGSize(width: side, height: side))
        cell.setSelectionMode(isSelectionMode, selected: selectedAssetIdentifiers.contains(asset.localIdentifier))
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let asset = assets?.object(at: indexPath.item) else { return }
        if isSelectionMode {
            if selectedAssetIdentifiers.contains(asset.localIdentifier) {
                selectedAssetIdentifiers.remove(asset.localIdentifier)
            } else {
                selectedAssetIdentifiers.insert(asset.localIdentifier)
            }
            updateSelectionNavigation()
            if let cell = collectionView.cellForItem(at: indexPath) as? LumaAlbumCell {
                UIView.performWithoutAnimation {
                    cell.setSelectionMode(true, selected: selectedAssetIdentifiers.contains(asset.localIdentifier))
                }
            }
            return
        }

        let albumAssets = (0..<(assets?.count ?? 0)).compactMap { assets?.object(at: $0) }
        let viewer = LumaPhotoViewerController(assets: albumAssets, initialIndex: indexPath.item, language: language) { [weak self] in
            self?.fetchAssets()
        }
        navigationController?.pushViewController(viewer, animated: true)
    }

    func collectionView(
        _ collectionView: UICollectionView,
        layout collectionViewLayout: UICollectionViewLayout,
        sizeForItemAt indexPath: IndexPath
    ) -> CGSize {
        let spacing: CGFloat = 2
        let side = floor((collectionView.bounds.width - spacing * 2) / 3)
        return CGSize(width: side, height: side)
    }
}

private final class LumaAlbumCell: UICollectionViewCell {
    static let reuseIdentifier = "LumaAlbumCell"

    private let imageView = UIImageView()
    private let selectionOverlay = UIView()
    private let checkmarkView = UIImageView()
    private var representedAssetIdentifier: String?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(white: 0.06, alpha: 1)
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        imageView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(imageView)

        selectionOverlay.backgroundColor = UIColor(white: 0, alpha: 0.42)
        selectionOverlay.isHidden = true
        selectionOverlay.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(selectionOverlay)

        checkmarkView.image = UIImage(
            systemName: "checkmark.circle.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 24, weight: .bold)
        )
        checkmarkView.tintColor = UIColor(red: 0.67, green: 0.96, blue: 0.94, alpha: 1)
        checkmarkView.isHidden = true
        checkmarkView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(checkmarkView)

        NSLayoutConstraint.activate([
            imageView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            imageView.topAnchor.constraint(equalTo: contentView.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            selectionOverlay.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            selectionOverlay.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            selectionOverlay.topAnchor.constraint(equalTo: contentView.topAnchor),
            selectionOverlay.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            checkmarkView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -8),
            checkmarkView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            checkmarkView.widthAnchor.constraint(equalToConstant: 24),
            checkmarkView.heightAnchor.constraint(equalTo: checkmarkView.widthAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        representedAssetIdentifier = nil
        imageView.image = nil
        setSelectionMode(false, selected: false)
    }

    func configure(with asset: PHAsset, targetSize: CGSize) {
        representedAssetIdentifier = asset.localIdentifier
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .exact
        options.isNetworkAccessAllowed = true

        PHImageManager.default().requestImage(
            for: asset,
            targetSize: targetSize,
            contentMode: .aspectFit,
            options: options
        ) { [weak self] image, _ in
            guard self?.representedAssetIdentifier == asset.localIdentifier else { return }
            self?.imageView.image = image
        }
    }

    func setSelectionMode(_ isSelectionMode: Bool, selected: Bool) {
        selectionOverlay.isHidden = !isSelectionMode || !selected
        checkmarkView.isHidden = !isSelectionMode
        checkmarkView.alpha = selected ? 1 : 0.34
    }
}

private final class LumaPhotoViewerController: UIViewController, UIScrollViewDelegate {
    private var assets: [PHAsset]
    private var currentIndex: Int
    private var currentAsset: PHAsset? {
        guard assets.indices.contains(currentIndex) else { return nil }
        return assets[currentIndex]
    }
    private let language: AppLanguage
    private let onDelete: () -> Void
    private let scrollView = UIScrollView()
    private let imageView = UIImageView()
    private var displayedImage: UIImage?
    private var resourceRequestID: PHAssetResourceDataRequestID?
    private var imageRequestID: PHImageRequestID?
    private var loadingAssetIdentifier: String?
    private var isLockingPreviewOffset = false
    private var isChangingPhoto = false
    private var fullResolutionImageCache: [String: UIImage] = [:]
    private var fullResolutionCacheOrder: [String] = []
    private var preloadingAssetIdentifiers: Set<String> = []
    private let maxCachedFullResolutionImages = 3

    init(assets: [PHAsset], initialIndex: Int, language: AppLanguage, onDelete: @escaping () -> Void) {
        self.assets = assets
        self.currentIndex = min(max(0, initialIndex), max(0, assets.count - 1))
        self.language = language
        self.onDelete = onDelete
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        title = localized("照片", "Photo")
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            image: UIImage(systemName: "trash"),
            style: .plain,
            target: self,
            action: #selector(confirmDelete)
        )

        scrollView.backgroundColor = .black
        scrollView.delegate = self
        scrollView.bounces = false
        scrollView.alwaysBounceHorizontal = false
        scrollView.alwaysBounceVertical = false
        scrollView.bouncesZoom = true
        scrollView.maximumZoomScale = 6
        scrollView.minimumZoomScale = 1
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        imageView.contentMode = .scaleAspectFit
        imageView.backgroundColor = .black
        imageView.layer.minificationFilter = .linear
        imageView.layer.magnificationFilter = .linear
        imageView.translatesAutoresizingMaskIntoConstraints = true
        scrollView.addSubview(imageView)

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        loadFullResolutionImage()

        let swipeLeft = UISwipeGestureRecognizer(target: self, action: #selector(showNextPhoto))
        swipeLeft.direction = .left
        view.addGestureRecognizer(swipeLeft)

        let swipeRight = UISwipeGestureRecognizer(target: self, action: #selector(showPreviousPhoto))
        swipeRight.direction = .right
        view.addGestureRecognizer(swipeRight)
    }

    deinit {
        cancelImageRequests()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateZoomScales(resetZoom: scrollView.zoomScale <= scrollView.minimumZoomScale)
    }

    private func loadFullResolutionImage() {
        guard let asset = currentAsset else { return }
        cancelImageRequests()
        loadingAssetIdentifier = asset.localIdentifier
        if let cachedImage = cachedFullResolutionImage(for: asset) {
            displayFullResolution(cachedImage, for: asset)
            return
        }
        if loadOriginalResourceImage(asset) {
            return
        }
        loadMaximumSizeImageFallback(asset)
    }

    private func cancelImageRequests() {
        if let resourceRequestID {
            PHAssetResourceManager.default().cancelDataRequest(resourceRequestID)
            self.resourceRequestID = nil
        }
        if let imageRequestID {
            PHImageManager.default().cancelImageRequest(imageRequestID)
            self.imageRequestID = nil
        }
    }

    private func loadOriginalResourceImage(_ asset: PHAsset) -> Bool {
        let resources = PHAssetResource.assetResources(for: asset)
        guard let resource = resources.first(where: { $0.type == .photo }) else {
            return false
        }

        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = true

        var imageData = Data()
        resourceRequestID = PHAssetResourceManager.default().requestData(
            for: resource,
            options: options,
            dataReceivedHandler: { data in
                imageData.append(data)
            },
            completionHandler: { [weak self] error in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.resourceRequestID = nil
                    guard self.loadingAssetIdentifier == asset.localIdentifier else { return }
                    if error == nil, let image = UIImage(data: imageData, scale: 1) {
                        self.displayFullResolution(image, for: asset)
                    } else {
                        self.loadMaximumSizeImageFallback(asset)
                    }
                }
            }
        )
        return true
    }

    private func loadMaximumSizeImageFallback(_ asset: PHAsset) {
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .none
        options.version = .current
        options.isNetworkAccessAllowed = true

        imageRequestID = PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { [weak self] data, _, orientation, _ in
            guard let self else { return }
            self.imageRequestID = nil
            guard self.loadingAssetIdentifier == asset.localIdentifier else { return }
            if let data, let image = UIImage(data: data, scale: 1) {
                DispatchQueue.main.async {
                    self.displayFullResolution(image.withNormalizedOrientation(orientation), for: asset)
                }
            } else {
                self.imageRequestID = PHImageManager.default().requestImage(
                    for: asset,
                    targetSize: PHImageManagerMaximumSize,
                    contentMode: .aspectFit,
                    options: options
                ) { [weak self] image, _ in
                    DispatchQueue.main.async {
                        guard let self, self.loadingAssetIdentifier == asset.localIdentifier else { return }
                        self.imageRequestID = nil
                        guard let image else {
                            self.isChangingPhoto = false
                            return
                        }
                        self.displayFullResolution(image, for: asset)
                    }
                }
            }
        }
    }

    private func displayFullResolution(_ image: UIImage, for asset: PHAsset? = nil) {
        if let asset {
            cacheFullResolutionImage(image, for: asset)
        }
        UIView.performWithoutAnimation {
            displayedImage = image
            imageView.layer.removeAllAnimations()
            scrollView.layer.removeAllAnimations()
            imageView.image = image
            imageView.alpha = 1
            imageView.transform = .identity
            imageView.frame = CGRect(origin: .zero, size: image.size)
            scrollView.contentSize = image.size
            updateZoomScales(resetZoom: true)
            view.layoutIfNeeded()
        }
        isChangingPhoto = false
        preloadNeighboringImages()
    }

    @objc private func showNextPhoto() {
        guard currentIndex < assets.count - 1 else { return }
        currentIndex += 1
        showCurrentPhotoAfterSwipe(direction: .left)
    }

    @objc private func showPreviousPhoto() {
        guard currentIndex > 0 else { return }
        currentIndex -= 1
        showCurrentPhotoAfterSwipe(direction: .right)
    }

    private func showCurrentPhotoAfterSwipe(direction: UISwipeGestureRecognizer.Direction) {
        isChangingPhoto = true
        loadFullResolutionImage()
    }

    private func cachedFullResolutionImage(for asset: PHAsset) -> UIImage? {
        fullResolutionImageCache[asset.localIdentifier]
    }

    private func cacheFullResolutionImage(_ image: UIImage, for asset: PHAsset) {
        let identifier = asset.localIdentifier
        fullResolutionImageCache[identifier] = image
        fullResolutionCacheOrder.removeAll { $0 == identifier }
        fullResolutionCacheOrder.append(identifier)

        while fullResolutionCacheOrder.count > maxCachedFullResolutionImages {
            let removedIdentifier = fullResolutionCacheOrder.removeFirst()
            fullResolutionImageCache.removeValue(forKey: removedIdentifier)
        }
    }

    private func preloadNeighboringImages() {
        let indices = [currentIndex - 1, currentIndex + 1].filter { assets.indices.contains($0) }
        for index in indices {
            preloadFullResolutionImageIfNeeded(assets[index])
        }
    }

    private func preloadFullResolutionImageIfNeeded(_ asset: PHAsset) {
        let identifier = asset.localIdentifier
        guard fullResolutionImageCache[identifier] == nil, !preloadingAssetIdentifiers.contains(identifier) else { return }
        preloadingAssetIdentifiers.insert(identifier)

        let finish: (UIImage?) -> Void = { [weak self] image in
            DispatchQueue.main.async {
                guard let self else { return }
                self.preloadingAssetIdentifiers.remove(identifier)
                if let image {
                    self.cacheFullResolutionImage(image, for: asset)
                }
            }
        }

        if preloadOriginalResourceImage(asset, completion: { image in
            if let image {
                finish(image)
            } else {
                self.preloadMaximumSizeImageFallback(asset, completion: finish)
            }
        }) {
            return
        }
        preloadMaximumSizeImageFallback(asset, completion: finish)
    }

    private func preloadOriginalResourceImage(_ asset: PHAsset, completion: @escaping (UIImage?) -> Void) -> Bool {
        let resources = PHAssetResource.assetResources(for: asset)
        guard let resource = resources.first(where: { $0.type == .photo }) else {
            return false
        }

        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = true

        var imageData = Data()
        PHAssetResourceManager.default().requestData(
            for: resource,
            options: options,
            dataReceivedHandler: { data in
                imageData.append(data)
            },
            completionHandler: { error in
                if error == nil, let image = UIImage(data: imageData, scale: 1) {
                    completion(image)
                } else {
                    completion(nil)
                }
            }
        )
        return true
    }

    private func preloadMaximumSizeImageFallback(_ asset: PHAsset, completion: @escaping (UIImage?) -> Void) {
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .none
        options.version = .current
        options.isNetworkAccessAllowed = true

        PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, orientation, _ in
            if let data, let image = UIImage(data: data, scale: 1) {
                completion(image.withNormalizedOrientation(orientation))
            } else {
                PHImageManager.default().requestImage(
                    for: asset,
                    targetSize: PHImageManagerMaximumSize,
                    contentMode: .aspectFit,
                    options: options
                ) { image, _ in
                    completion(image)
                }
            }
        }
    }

    private func updateZoomScales(resetZoom: Bool) {
        guard
            let image = displayedImage,
            image.size.width > 0,
            image.size.height > 0,
            scrollView.bounds.width > 0,
            scrollView.bounds.height > 0
        else { return }

        let widthScale = scrollView.bounds.width / image.size.width
        let heightScale = scrollView.bounds.height / image.size.height
        let fitScale = min(widthScale, heightScale)
        let minimumScale = min(1, fitScale)
        let maximumScale = max(6, 1 / max(minimumScale, 0.01))

        scrollView.minimumZoomScale = minimumScale
        scrollView.maximumZoomScale = maximumScale

        if resetZoom {
            scrollView.setZoomScale(minimumScale, animated: false)
        }

        centerImage()
        lockPreviewOffsetIfNeeded()
    }

    private func centerImage() {
        let horizontalInset = max(0, (scrollView.bounds.width - imageView.frame.width) / 2)
        let verticalInset = max(0, (scrollView.bounds.height - imageView.frame.height) / 2)
        scrollView.contentInset = UIEdgeInsets(
            top: verticalInset,
            left: horizontalInset,
            bottom: verticalInset,
            right: horizontalInset
        )
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        imageView
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        guard !isChangingPhoto else { return }
        centerImage()
        lockPreviewOffsetIfNeeded()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard !isChangingPhoto else { return }
        lockPreviewOffsetIfNeeded()
    }

    private func lockPreviewOffsetIfNeeded() {
        guard !isLockingPreviewOffset else { return }
        guard scrollView.zoomScale <= scrollView.minimumZoomScale + 0.001 else { return }
        let lockedOffset = CGPoint(x: -scrollView.contentInset.left, y: -scrollView.contentInset.top)
        let deltaX = abs(scrollView.contentOffset.x - lockedOffset.x)
        let deltaY = abs(scrollView.contentOffset.y - lockedOffset.y)
        guard deltaX > 0.5 || deltaY > 0.5 else { return }
        isLockingPreviewOffset = true
        scrollView.setContentOffset(lockedOffset, animated: false)
        isLockingPreviewOffset = false
    }

    private func localized(_ chinese: String, _ english: String) -> String {
        language == .chinese ? chinese : english
    }

    @objc private func confirmDelete() {
        let alert = UIAlertController(
            title: localized("删除照片", "Delete Photo"),
            message: localized("从 Luma 相册和系统相册中删除这张照片？", "Delete this photo from the Luma album and system library?"),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: localized("取消", "Cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: localized("删除", "Delete"), style: .destructive) { [weak self] _ in
            self?.deleteCurrentPhoto()
        })
        present(alert, animated: true)
    }

    private func deleteCurrentPhoto() {
        guard let asset = currentAsset else { return }
        PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets([asset] as NSArray)
        } completionHandler: { [weak self] success, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                if success {
                    self.onDelete()
                    self.assets.removeAll { $0.localIdentifier == asset.localIdentifier }
                    if self.assets.isEmpty {
                        self.navigationController?.popViewController(animated: true)
                    } else {
                        self.currentIndex = min(self.currentIndex, self.assets.count - 1)
                        self.loadFullResolutionImage()
                    }
                }
            }
        }
    }
}

private final class CameraShutterButton: UIButton {
    override var isHighlighted: Bool {
        didSet {
            setNeedsDisplay()
            transform = isHighlighted ? CGAffineTransform(scaleX: 0.96, y: 0.96) : .identity
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let inset: CGFloat = isHighlighted ? 3.8 : 2
        let outerRect = bounds.insetBy(dx: inset, dy: inset)
        let outerPath = UIBezierPath(ovalIn: outerRect)

        context.saveGState()
        outerPath.addClip()
        let outerGradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [
                UIColor(red: 0.22, green: 0.24, blue: 0.25, alpha: 1).cgColor,
                UIColor(red: 0.075, green: 0.083, blue: 0.088, alpha: 1).cgColor,
                UIColor(red: 0.012, green: 0.014, blue: 0.016, alpha: 1).cgColor
            ] as CFArray,
            locations: [0, 0.48, 1]
        )
        if let outerGradient {
            context.drawLinearGradient(
                outerGradient,
                start: CGPoint(x: outerRect.minX, y: outerRect.minY),
                end: CGPoint(x: outerRect.maxX, y: outerRect.maxY),
                options: []
            )
        }
        context.restoreGState()

        UIColor(white: 1, alpha: 0.11).setStroke()
        outerPath.lineWidth = 1
        outerPath.stroke()

        let lipInset: CGFloat = isHighlighted ? 6.2 : 5
        let lipRect = bounds.insetBy(dx: lipInset, dy: lipInset)
        let lipPath = UIBezierPath(ovalIn: lipRect)

        context.saveGState()
        lipPath.addClip()
        let lipGradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [
                UIColor(red: 0.24, green: 0.255, blue: 0.265, alpha: 1).cgColor,
                UIColor(red: 0.08, green: 0.087, blue: 0.094, alpha: 1).cgColor,
                UIColor(red: 0.015, green: 0.017, blue: 0.02, alpha: 1).cgColor
            ] as CFArray,
            locations: [0, 0.46, 1]
        )
        if let lipGradient {
            context.drawLinearGradient(
                lipGradient,
                start: CGPoint(x: lipRect.minX, y: lipRect.minY),
                end: CGPoint(x: lipRect.maxX, y: lipRect.maxY),
                options: []
            )
        }
        context.restoreGState()

        UIColor(white: 0, alpha: 0.88).setStroke()
        lipPath.lineWidth = 2.2
        lipPath.stroke()

        let centerInset: CGFloat = isHighlighted ? 10.2 : 8.8
        let centerRect = bounds.insetBy(dx: centerInset, dy: centerInset)
        let centerPath = UIBezierPath(ovalIn: centerRect)

        context.saveGState()
        context.setShadow(
            offset: CGSize(width: 0, height: -2),
            blur: 5,
            color: UIColor(white: 0, alpha: 0.9).cgColor
        )
        UIColor(white: 0.018, alpha: 1).setFill()
        centerPath.fill()
        context.restoreGState()

        context.saveGState()
        centerPath.addClip()
        let centerGradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [
                UIColor(red: 0.105, green: 0.112, blue: 0.12, alpha: 1).cgColor,
                UIColor(red: 0.047, green: 0.052, blue: 0.058, alpha: 1).cgColor,
                UIColor(red: 0.016, green: 0.018, blue: 0.022, alpha: 1).cgColor
            ] as CFArray,
            locations: [0, 0.5, 1]
        )
        if let centerGradient {
            context.drawLinearGradient(
                centerGradient,
                start: CGPoint(x: centerRect.midX, y: centerRect.minY),
                end: CGPoint(x: centerRect.midX, y: centerRect.maxY),
                options: []
            )
        }
        context.restoreGState()

        UIColor(white: 0, alpha: 0.95).setStroke()
        centerPath.lineWidth = 3.0
        centerPath.stroke()

        UIColor(white: 1, alpha: isHighlighted ? 0.035 : 0.07).setStroke()
        let upperHighlight = UIBezierPath(
            arcCenter: CGPoint(x: bounds.midX, y: bounds.midY),
            radius: centerRect.width / 2 - 1.5,
            startAngle: .pi * 1.06,
            endAngle: .pi * 1.86,
            clockwise: true
        )
        upperHighlight.lineWidth = 1.4
        upperHighlight.stroke()

        UIColor(white: 0, alpha: 0.55).setStroke()
        let lowerShadow = UIBezierPath(
            arcCenter: CGPoint(x: bounds.midX, y: bounds.midY),
            radius: centerRect.width / 2 - 0.8,
            startAngle: .pi * 0.1,
            endAngle: .pi * 0.88,
            clockwise: true
        )
        lowerShadow.lineWidth = 1.8
        lowerShadow.stroke()
    }
}

private final class SavingProgressRingView: UIView {
    private let ringLayer = CAShapeLayer()
    private let rotationKey = "luma.saveIndicator.rotation"

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        layer.addSublayer(ringLayer)
        ringLayer.fillColor = UIColor.clear.cgColor
        ringLayer.strokeColor = UIColor(white: 1, alpha: 0.88).cgColor
        ringLayer.lineCap = .round
        ringLayer.shadowColor = UIColor.black.cgColor
        ringLayer.shadowOpacity = 0.34
        ringLayer.shadowRadius = 4
        ringLayer.shadowOffset = CGSize(width: 0, height: 2)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        ringLayer.frame = bounds
        ringLayer.lineWidth = CGFloat(CameraSaveIndicatorLayout.lineWidth)
        let inset = ringLayer.lineWidth / 2 + 1
        let radius = max(0, min(bounds.width, bounds.height) / 2 - inset)
        ringLayer.path = UIBezierPath(
            arcCenter: CGPoint(x: bounds.midX, y: bounds.midY),
            radius: radius,
            startAngle: -.pi * 0.92,
            endAngle: .pi * 0.72,
            clockwise: true
        ).cgPath
    }

    func startAnimating() {
        guard layer.animation(forKey: rotationKey) == nil else { return }
        let animation = CABasicAnimation(keyPath: "transform.rotation.z")
        animation.fromValue = 0
        animation.toValue = CGFloat.pi * 2
        animation.duration = 0.75
        animation.repeatCount = .infinity
        animation.timingFunction = CAMediaTimingFunction(name: .linear)
        layer.add(animation, forKey: rotationKey)
    }

    func stopAnimating() {
        layer.removeAnimation(forKey: rotationKey)
    }
}

private final class EmbossedPanelView: UIView {
    enum Style {
        case stage
        case control
    }

    private let style: Style

    init(style: Style) {
        self.style = style
        super.init(frame: .zero)
        isOpaque = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let path = UIBezierPath(roundedRect: bounds, cornerRadius: layer.cornerRadius)
        context.saveGState()
        path.addClip()

        let colors: [CGColor]
        if style == .stage {
            colors = [
                UIColor(red: 0.12, green: 0.15, blue: 0.15, alpha: 0.82).cgColor,
                UIColor(red: 0.055, green: 0.065, blue: 0.065, alpha: 0.72).cgColor,
                UIColor(red: 0.018, green: 0.02, blue: 0.02, alpha: 0.78).cgColor
            ]
        } else {
            colors = [
                UIColor(red: 0.12, green: 0.15, blue: 0.15, alpha: 1).cgColor,
                UIColor(red: 0.05, green: 0.062, blue: 0.062, alpha: 1).cgColor,
                UIColor(red: 0.005, green: 0.006, blue: 0.006, alpha: 1).cgColor
            ]
        }

        let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: colors as CFArray,
            locations: [0, 0.48, 1]
        )
        if let gradient {
            context.drawLinearGradient(
                gradient,
                start: CGPoint(x: bounds.minX, y: bounds.minY),
                end: CGPoint(x: bounds.maxX, y: bounds.maxY),
                options: []
            )
        }

        context.restoreGState()

        UIColor(white: 1, alpha: style == .stage ? 0.12 : 0.085).setStroke()
        path.lineWidth = 1
        path.stroke()

        context.saveGState()
        context.setShadow(offset: CGSize(width: -3, height: -3), blur: 10, color: UIColor(white: 1, alpha: 0.045).cgColor)
        UIColor.clear.setFill()
        path.fill()
        context.restoreGState()

        context.saveGState()
        context.setShadow(offset: CGSize(width: 5, height: 8), blur: 16, color: UIColor(white: 0, alpha: style == .stage ? 0.38 : 0.58).cgColor)
        UIColor.clear.setFill()
        path.fill()
        context.restoreGState()
    }
}

private final class ShadowOverlayView: UIView {
    override class var layerClass: AnyClass {
        CAGradientLayer.self
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        guard let layer = layer as? CAGradientLayer else { return }
        layer.colors = [
            UIColor(white: 1, alpha: 0.035).cgColor,
            UIColor.clear.cgColor,
            UIColor(white: 0, alpha: 0.045).cgColor
        ]
        layer.locations = [0, 0.48, 1]
        layer.startPoint = CGPoint(x: 0.5, y: 0)
        layer.endPoint = CGPoint(x: 0.5, y: 1)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

private final class ToastLabel: UILabel {
    private let contentInsets = UIEdgeInsets(top: 10, left: 14, bottom: 10, right: 14)

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(
            width: size.width + contentInsets.left + contentInsets.right,
            height: size.height + contentInsets.top + contentInsets.bottom
        )
    }

    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.inset(by: contentInsets))
    }

    override func textRect(
        forBounds bounds: CGRect,
        limitedToNumberOfLines numberOfLines: Int
    ) -> CGRect {
        let insetBounds = bounds.inset(by: contentInsets)
        let textRect = super.textRect(forBounds: insetBounds, limitedToNumberOfLines: numberOfLines)
        return textRect.inset(by: UIEdgeInsets(
            top: -contentInsets.top,
            left: -contentInsets.left,
            bottom: -contentInsets.bottom,
            right: -contentInsets.right
        ))
    }
}

private final class PillLabel: UILabel {
    var contentInsets = UIEdgeInsets(top: 4, left: 9, bottom: 4, right: 9) {
        didSet {
            invalidateIntrinsicContentSize()
            setNeedsDisplay()
        }
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(
            width: size.width + contentInsets.left + contentInsets.right,
            height: size.height + contentInsets.top + contentInsets.bottom
        )
    }

    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.inset(by: contentInsets))
    }

    override func textRect(
        forBounds bounds: CGRect,
        limitedToNumberOfLines numberOfLines: Int
    ) -> CGRect {
        let insetBounds = bounds.inset(by: contentInsets)
        let textRect = super.textRect(forBounds: insetBounds, limitedToNumberOfLines: numberOfLines)
        return textRect.inset(by: UIEdgeInsets(
            top: -contentInsets.top,
            left: -contentInsets.left,
            bottom: -contentInsets.bottom,
            right: -contentInsets.right
        ))
    }
}

private final class ViewfinderGridView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        context.setStrokeColor(UIColor(white: 1, alpha: 0.17).cgColor)
        context.setLineWidth(0.75)

        [rect.width / 3, rect.width * 2 / 3].forEach { x in
            context.move(to: CGPoint(x: x, y: rect.minY))
            context.addLine(to: CGPoint(x: x, y: rect.maxY))
        }
        [rect.height / 3, rect.height * 2 / 3].forEach { y in
            context.move(to: CGPoint(x: rect.minX, y: y))
            context.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        context.strokePath()
    }
}

private final class ViewfinderFrameView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerCurve = .continuous
        layer.cornerRadius = 32
        layer.borderColor = UIColor(white: 1, alpha: 0.52).cgColor
        layer.borderWidth = 1.4
        layer.shadowOpacity = 0
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ rect: CGRect) {
        super.draw(rect)
    }
}

private extension UIFont {
    static func roundedSystemFont(ofSize size: CGFloat, weight: UIFont.Weight) -> UIFont {
        let descriptor = UIFont.systemFont(ofSize: size, weight: weight).fontDescriptor.withDesign(.rounded)
        return UIFont(descriptor: descriptor ?? UIFontDescriptor(), size: size)
    }
}

private extension Array {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

private extension UIImage {
    func withNormalizedOrientation(_ assetOrientation: CGImagePropertyOrientation) -> UIImage {
        let orientation = imageOrientation == .up ? UIImage.Orientation(assetOrientation) : imageOrientation
        guard orientation != .up, let cgImage else { return self }
        return UIImage(cgImage: cgImage, scale: 1, orientation: orientation)
    }
}

private extension UIImage.Orientation {
    init(_ cgOrientation: CGImagePropertyOrientation) {
        switch cgOrientation {
        case .up:
            self = .up
        case .upMirrored:
            self = .upMirrored
        case .down:
            self = .down
        case .downMirrored:
            self = .downMirrored
        case .left:
            self = .left
        case .leftMirrored:
            self = .leftMirrored
        case .right:
            self = .right
        case .rightMirrored:
            self = .rightMirrored
        }
    }
}

private extension CIImage {
    func normalizedExtent() -> CIImage {
        let extent = extent
        guard extent.origin != .zero else { return self }
        return transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
    }

    func croppedForExport() -> CIImage {
        let normalized = normalizedExtent()
        let extent = normalized.extent.integral
        let inset = max(6, min(20, min(extent.width, extent.height) * 0.005))
        let cropRect = extent.insetBy(dx: inset, dy: inset).integral
        guard cropRect.width > 1, cropRect.height > 1 else { return normalized }
        return normalized.cropped(to: cropRect).normalizedExtent()
    }
}
