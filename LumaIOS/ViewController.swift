import AVFoundation
import CoreImage
import Photos
import PhotosUI
import UIKit

private enum PhotoRatio: Int, CaseIterable {
    case sixteenNine
    case fourThree
    case square

    var title: String {
        switch self {
        case .sixteenNine:
            "16:9"
        case .fourThree:
            "4:3"
        case .square:
            "1:1"
        }
    }

    var widthOverHeight: CGFloat {
        switch self {
        case .sixteenNine:
            9 / 16
        case .fourThree:
            3 / 4
        case .square:
            1
        }
    }
}

final class ViewController: UIViewController, CameraControllerDelegate, PHPickerViewControllerDelegate {
    private let camera = CameraController()
    private let ciContext = CIContext(options: [.cacheIntermediates: false])
    private let entitlementStore = EntitlementStore.shared

    private let filters = FilterCatalog.all
    private var selectedFilterIndex = 2
    private var selectedPreset: FilterPreset { filters[selectedFilterIndex] }
    private var selectedRatio: PhotoRatio = .fourThree
    private var currentInputImage: CIImage?
    private var currentOutputImage: CIImage?
    private var pickedStillImage: CIImage?
    private var isRendering = false
    private var isCapturingPhoto = false

    private let stageView = EmbossedPanelView(style: .stage)
    private let backgroundImageView = UIImageView()
    private let shadowOverlayView = ShadowOverlayView()
    private let screenFlashView = UIView()
    private let filterTitleLabel = UILabel()
    private let shotFrameView = ViewfinderFrameView()
    private let previewImageView = UIImageView()
    private let viewfinderGridView = ViewfinderGridView()
    private let intensityLabel = UILabel()
    private let tickSlider = TickSliderView()
    private let ratioStack = UIStackView()
    private let filterScrollView = UIScrollView()
    private let filterStrip = UIStackView()
    private let controlPanelView = EmbossedPanelView(style: .control)
    private let albumButton = UIButton(type: .system)
    private let shutterButton = CameraShutterButton(type: .custom)
    private let flipButton = UIButton(type: .system)
    private let flashButton = UIButton(type: .system)
    private let statusLabel = UILabel()

    private var stageHeightConstraint: NSLayoutConstraint!
    private var stageTopConstraint: NSLayoutConstraint!
    private var shotWidthConstraint: NSLayoutConstraint!
    private var shotHeightConstraint: NSLayoutConstraint!
    private var controlPanelHeightConstraint: NSLayoutConstraint!
    private var controlPanelBottomConstraint: NSLayoutConstraint!

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        camera.delegate = self
        buildInterface()
        updateRatioUI()
        updateFilterUI()
        camera.start()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateStageLayout()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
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

        backgroundImageView.contentMode = .scaleAspectFill
        backgroundImageView.clipsToBounds = true
        backgroundImageView.alpha = 0.05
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
        filterScrollView.alwaysBounceHorizontal = false
        filterScrollView.isScrollEnabled = false
        filterScrollView.translatesAutoresizingMaskIntoConstraints = false

        filterStrip.axis = .horizontal
        filterStrip.alignment = .center
        filterStrip.distribution = .fill
        filterStrip.spacing = 6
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

        styleEmbossedButton(albumButton, cornerRadius: 13)
        let albumIcon = UIImage(
            systemName: "photo.on.rectangle",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        )
        albumButton.setImage(albumIcon, for: .normal)
        albumButton.addTarget(self, action: #selector(openAlbum), for: .touchUpInside)
        albumButton.translatesAutoresizingMaskIntoConstraints = false

        shutterButton.backgroundColor = .clear
        shutterButton.layer.cornerRadius = 31
        shutterButton.layer.cornerCurve = .circular
        shutterButton.layer.shadowColor = UIColor.black.cgColor
        shutterButton.layer.shadowOpacity = 0.58
        shutterButton.layer.shadowRadius = 16
        shutterButton.layer.shadowOffset = CGSize(width: 0, height: 10)
        shutterButton.addTarget(self, action: #selector(capturePhoto), for: .touchUpInside)
        shutterButton.translatesAutoresizingMaskIntoConstraints = false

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

        statusLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        statusLabel.textColor = UIColor(white: 1, alpha: 0.38)
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 2
        statusLabel.isHidden = true
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(stageView)
        stageView.addSubview(backgroundImageView)
        stageView.addSubview(shadowOverlayView)
        stageView.addSubview(filterTitleLabel)
        stageView.addSubview(shotFrameView)
        shotFrameView.addSubview(previewImageView)
        shotFrameView.addSubview(viewfinderGridView)
        stageView.bringSubviewToFront(filterTitleLabel)

        let filterSwipeLeft = UISwipeGestureRecognizer(target: self, action: #selector(nextFilter))
        filterSwipeLeft.direction = .left
        let filterSwipeRight = UISwipeGestureRecognizer(target: self, action: #selector(previousFilter))
        filterSwipeRight.direction = .right
        stageView.addGestureRecognizer(filterSwipeLeft)
        stageView.addGestureRecognizer(filterSwipeRight)

        view.addSubview(flashButton)
        view.addSubview(filterScrollView)
        filterScrollView.addSubview(filterStrip)
        view.addSubview(controlPanelView)
        controlPanelView.addSubview(intensityLabel)
        controlPanelView.addSubview(tickSlider)
        controlPanelView.addSubview(ratioStack)
        controlPanelView.addSubview(albumButton)
        controlPanelView.addSubview(shutterButton)
        controlPanelView.addSubview(flipButton)
        controlPanelView.addSubview(statusLabel)
        view.addSubview(screenFlashView)

        stageHeightConstraint = stageView.heightAnchor.constraint(equalToConstant: 520)
        stageTopConstraint = stageView.topAnchor.constraint(equalTo: view.topAnchor, constant: 84)
        shotWidthConstraint = shotFrameView.widthAnchor.constraint(equalToConstant: 320)
        shotHeightConstraint = shotFrameView.heightAnchor.constraint(equalToConstant: 430)
        controlPanelHeightConstraint = controlPanelView.heightAnchor.constraint(equalToConstant: 260)
        controlPanelBottomConstraint = controlPanelView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -31)

        NSLayoutConstraint.activate([
            flashButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 21),
            flashButton.topAnchor.constraint(equalTo: view.topAnchor, constant: 44),
            flashButton.widthAnchor.constraint(equalToConstant: 26),
            flashButton.heightAnchor.constraint(equalToConstant: 26),

            filterScrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 152),
            filterScrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -21),
            filterScrollView.centerYAnchor.constraint(equalTo: flashButton.centerYAnchor),
            filterScrollView.heightAnchor.constraint(equalToConstant: 5),

            filterStrip.leadingAnchor.constraint(equalTo: filterScrollView.contentLayoutGuide.leadingAnchor),
            filterStrip.trailingAnchor.constraint(equalTo: filterScrollView.contentLayoutGuide.trailingAnchor),
            filterStrip.centerXAnchor.constraint(equalTo: filterScrollView.frameLayoutGuide.centerXAnchor),
            filterStrip.topAnchor.constraint(equalTo: filterScrollView.contentLayoutGuide.topAnchor),
            filterStrip.bottomAnchor.constraint(equalTo: filterScrollView.contentLayoutGuide.bottomAnchor),
            filterStrip.heightAnchor.constraint(equalTo: filterScrollView.frameLayoutGuide.heightAnchor),

            stageView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 19),
            stageView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -19),
            stageTopConstraint,
            stageHeightConstraint,

            controlPanelView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 15),
            controlPanelView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -15),
            controlPanelBottomConstraint,
            controlPanelHeightConstraint,

            intensityLabel.topAnchor.constraint(equalTo: controlPanelView.topAnchor, constant: 23),
            intensityLabel.centerXAnchor.constraint(equalTo: controlPanelView.centerXAnchor),

            tickSlider.topAnchor.constraint(equalTo: intensityLabel.bottomAnchor, constant: 5),
            tickSlider.centerXAnchor.constraint(equalTo: controlPanelView.centerXAnchor),
            tickSlider.widthAnchor.constraint(equalTo: controlPanelView.widthAnchor, multiplier: 0.48),
            tickSlider.heightAnchor.constraint(equalToConstant: 22),

            ratioStack.topAnchor.constraint(equalTo: tickSlider.bottomAnchor, constant: 24),
            ratioStack.centerXAnchor.constraint(equalTo: controlPanelView.centerXAnchor),

            backgroundImageView.leadingAnchor.constraint(equalTo: stageView.leadingAnchor),
            backgroundImageView.trailingAnchor.constraint(equalTo: stageView.trailingAnchor),
            backgroundImageView.topAnchor.constraint(equalTo: stageView.topAnchor),
            backgroundImageView.bottomAnchor.constraint(equalTo: stageView.bottomAnchor),

            shadowOverlayView.leadingAnchor.constraint(equalTo: stageView.leadingAnchor),
            shadowOverlayView.trailingAnchor.constraint(equalTo: stageView.trailingAnchor),
            shadowOverlayView.topAnchor.constraint(equalTo: stageView.topAnchor),
            shadowOverlayView.bottomAnchor.constraint(equalTo: stageView.bottomAnchor),

            filterTitleLabel.topAnchor.constraint(equalTo: stageView.topAnchor, constant: 24),
            filterTitleLabel.centerXAnchor.constraint(equalTo: stageView.centerXAnchor),
            filterTitleLabel.heightAnchor.constraint(equalToConstant: 24),
            filterTitleLabel.widthAnchor.constraint(lessThanOrEqualTo: stageView.widthAnchor, constant: -48),

            shotFrameView.centerXAnchor.constraint(equalTo: stageView.centerXAnchor),
            shotFrameView.centerYAnchor.constraint(equalTo: stageView.centerYAnchor),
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

            shutterButton.centerXAnchor.constraint(equalTo: controlPanelView.centerXAnchor),
            shutterButton.bottomAnchor.constraint(equalTo: controlPanelView.bottomAnchor, constant: -27),
            shutterButton.widthAnchor.constraint(equalToConstant: 62),
            shutterButton.heightAnchor.constraint(equalTo: shutterButton.widthAnchor),

            albumButton.centerYAnchor.constraint(equalTo: shutterButton.centerYAnchor),
            albumButton.leadingAnchor.constraint(equalTo: controlPanelView.leadingAnchor, constant: 32),
            albumButton.widthAnchor.constraint(equalToConstant: 44),
            albumButton.heightAnchor.constraint(equalTo: albumButton.widthAnchor),

            flipButton.centerYAnchor.constraint(equalTo: shutterButton.centerYAnchor),
            flipButton.trailingAnchor.constraint(equalTo: controlPanelView.trailingAnchor, constant: -32),
            flipButton.widthAnchor.constraint(equalToConstant: 44),
            flipButton.heightAnchor.constraint(equalTo: flipButton.widthAnchor),

            screenFlashView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            screenFlashView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            screenFlashView.topAnchor.constraint(equalTo: view.topAnchor),
            screenFlashView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            statusLabel.leadingAnchor.constraint(equalTo: controlPanelView.leadingAnchor, constant: 20),
            statusLabel.trailingAnchor.constraint(equalTo: controlPanelView.trailingAnchor, constant: -20),
            statusLabel.bottomAnchor.constraint(equalTo: shutterButton.topAnchor, constant: -8)
        ])
    }

    private func updateStageLayout() {
        let screenWidth = view.bounds.width
        let screenHeight = view.bounds.height
        let width = screenWidth - 38
        guard width > 0, screenHeight > 0 else { return }

        let scale = min(screenWidth / 390, screenHeight / 844)
        let panelBottom = screenHeight * (92 / 2532)
        let panelHeight = screenHeight * (780 / 2532)
        controlPanelHeightConstraint.constant = panelHeight
        controlPanelBottomConstraint.constant = -panelBottom

        let panelTop = screenHeight - panelBottom - panelHeight
        let stageTop = screenHeight * (252 / 2532) + view.safeAreaInsets.top * 0.22
        stageTopConstraint.constant = stageTop
        let targetStageHeight = screenHeight * (1312 / 2532)
        let availableHeight = panelTop - stageTop - 28 * scale
        let stageHeight = max(320 * scale, min(targetStageHeight, availableHeight))
        stageHeightConstraint.constant = stageHeight

        let horizontalInset = 18 * scale
        let verticalInset = 16 * scale
        var shotWidth = max(220, width - horizontalInset * 2)
        var shotHeight = shotWidth / selectedRatio.widthOverHeight
        let maxShotHeight = max(220, stageHeight - verticalInset * 2)

        if shotHeight > maxShotHeight {
            shotHeight = maxShotHeight
            shotWidth = shotHeight * selectedRatio.widthOverHeight
        }

        shotWidthConstraint.constant = shotWidth
        shotHeightConstraint.constant = shotHeight
        stageView.layer.cornerRadius = 25 * scale
        previewImageView.layer.cornerRadius = max(14 * scale, stageView.layer.cornerRadius - 7 * scale)
        shotFrameView.layer.cornerRadius = previewImageView.layer.cornerRadius
        controlPanelView.layer.cornerRadius = 28 * scale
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
        button.layer.cornerRadius = 1.7
        button.backgroundColor = UIColor(white: 1, alpha: 0.24)
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOpacity = 0.2
        button.layer.shadowRadius = 4
        button.layer.shadowOffset = CGSize(width: 0, height: 2)
        button.addTarget(self, action: #selector(selectFilter(_:)), for: .touchUpInside)
        button.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: 19),
            button.heightAnchor.constraint(equalToConstant: 3.4)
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
            let output = self.renderFilteredImage(source, preset: preset, ratio: ratio, intensity: intensity)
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
        intensity: Float
    ) -> CIImage {
        let cropped = crop(source, to: ratio.widthOverHeight).normalizedExtent()
        let enhanced = ImageEnhancementPipeline.apply(to: cropped, config: NativeAppConfig.beauty).cropped(to: cropped.extent)
        return preset.apply(to: enhanced, intensity: intensity).normalizedExtent()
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

        return image.cropped(to: crop)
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
        filterTitleLabel.text = selectedPreset.title
        intensityLabel.text = String(format: "%.1f", tickSlider.normalizedValue)

        for case let button as UIButton in filterStrip.arrangedSubviews {
            let preset = filters[button.tag]
            let selected = button.tag == selectedFilterIndex
            let locked = !entitlementStore.canUse(preset)
            button.backgroundColor = selected
                ? UIColor(red: 0.44, green: 0.92, blue: 0.9, alpha: 1)
                : UIColor(white: 1, alpha: locked ? 0.12 : 0.25)
            button.layer.shadowColor = selected ? UIColor(red: 0.44, green: 0.92, blue: 0.9, alpha: 1).cgColor : UIColor.black.cgColor
            button.layer.shadowOpacity = selected ? 0.52 : 0.2
            button.layer.shadowRadius = selected ? 10 : 4
        }

        if let selectedDot = filterStrip.arrangedSubviews[safe: selectedFilterIndex] {
            filterScrollView.scrollRectToVisible(selectedDot.frame.insetBy(dx: -30, dy: 0), animated: true)
        }
    }

    @objc private func intensityChanged() {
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
        applyFilterSelection(index: sender.tag, preset: preset)
    }

    private func applyFilterSelection(index: Int, preset: FilterPreset) {
        guard index != selectedFilterIndex else {
            UISelectionFeedbackGenerator().selectionChanged()
            return
        }

        guard entitlementStore.canUse(preset) else {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            let alert = UIAlertController(
                title: "Pro 特效",
                message: "这里已预留内购入口。当前免费版可使用前三个固定特效。",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "知道了", style: .default))
            present(alert, animated: true)
            return
        }

        selectedFilterIndex = index
        UISelectionFeedbackGenerator().selectionChanged()
        updateFilterUI()
        UIView.animate(withDuration: 0.18) {
            self.filterStrip.layoutIfNeeded()
        }
        renderCurrentImage()
    }

    @objc private func nextFilter() {
        let index = min(filters.count - 1, selectedFilterIndex + 1)
        guard index != selectedFilterIndex else { return }
        applyFilterSelection(index: index, preset: filters[index])
    }

    @objc private func previousFilter() {
        let index = max(0, selectedFilterIndex - 1)
        guard index != selectedFilterIndex else { return }
        applyFilterSelection(index: index, preset: filters[index])
    }

    private func flashScreenForFrontCamera() {
        screenFlashView.alpha = 0
        UIView.animate(withDuration: 0.08) {
            self.screenFlashView.alpha = 0.72
        } completion: { _ in
            UIView.animate(withDuration: 0.22) {
                self.screenFlashView.alpha = 0
            }
        }
    }

    @objc private func openAlbum() {
        var configuration = PHPickerConfiguration(photoLibrary: .shared())
        configuration.filter = .images
        configuration.selectionLimit = 1

        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        present(picker, animated: true)
    }

    @objc private func capturePhoto() {
        guard !isCapturingPhoto else { return }
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async {
                    self.statusLabel.isHidden = false
                    self.statusLabel.text = "请允许保存到相册"
                }
                return
            }

            DispatchQueue.main.async {
                if let pickedStillImage = self.pickedStillImage {
                    self.saveHighQualityImage(pickedStillImage)
                } else {
                    self.isCapturingPhoto = true
                    self.camera.capturePhoto()
                }
            }
        }
    }

    private func saveHighQualityImage(_ source: CIImage) {
        let preset = selectedPreset
        let ratio = selectedRatio
        let intensity = tickSlider.normalizedValue

        DispatchQueue.global(qos: .userInitiated).async {
            let output = self.renderFilteredImage(source, preset: preset, ratio: ratio, intensity: intensity)
                .croppedForExport()
            guard let jpegData = self.jpegDataWithoutWhiteEdges(from: output) else {
                DispatchQueue.main.async {
                    self.statusLabel.isHidden = false
                    self.statusLabel.text = "保存失败"
                }
                return
            }

            PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .photo, data: jpegData, options: nil)
            } completionHandler: { _, error in
                DispatchQueue.main.async {
                    self.finishSaving(error)
                }
            }
        }
    }

    private func jpegDataWithoutWhiteEdges(from image: CIImage) -> Data? {
        let extent = image.extent.integral
        guard extent.width > 8, extent.height > 8 else { return nil }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let format = CIFormat.RGBA8
        guard let cgImage = ciContext.createCGImage(
            image.cropped(to: extent).normalizedExtent(),
            from: extent,
            format: format,
            colorSpace: colorSpace
        ) else { return nil }
        let uiImage = UIImage(cgImage: cgImage, scale: 1, orientation: .up)
        return uiImage.jpegData(compressionQuality: 0.98)
    }

    private func finishSaving(_ error: Error?) {
        if let error {
            statusLabel.isHidden = false
            statusLabel.text = "保存失败：\(error.localizedDescription)"
        } else {
            statusLabel.isHidden = false
            statusLabel.text = "已保存到相册"
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    @objc private func flipCamera() {
        pickedStillImage = nil
        previewImageView.image = nil
        backgroundImageView.image = nil
        statusLabel.text = ""
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        camera.flip()
    }

    @objc private func toggleFlash() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if camera.canToggleTorch {
            camera.toggleTorch()
        } else {
            flashScreenForFrontCamera()
        }
    }

    private func updateFlashUI(isAvailable: Bool = true) {
        let available = isAvailable && camera.canToggleTorch
        flashButton.isEnabled = true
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
    }

    func cameraController(_ controller: CameraController, didCapturePhoto image: CIImage) {
        isCapturingPhoto = false
        saveHighQualityImage(image)
    }

    func cameraController(_ controller: CameraController, didFail message: String) {
        isCapturingPhoto = false
        statusLabel.text = ""
        statusLabel.isHidden = true
        let image = placeholderImage()
        previewImageView.image = image
        backgroundImageView.image = image
    }

    func cameraController(_ controller: CameraController, didChangeTorchAvailable isAvailable: Bool) {
        updateFlashUI(isAvailable: isAvailable)
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider else { return }

        if provider.canLoadObject(ofClass: UIImage.self) {
            provider.loadObject(ofClass: UIImage.self) { [weak self] object, _ in
                guard let self, let image = object as? UIImage, let ciImage = CIImage(image: image) else { return }
                DispatchQueue.main.async {
                    self.pickedStillImage = ciImage
                    self.currentInputImage = ciImage
                    self.statusLabel.text = "相册照片预览中"
                    self.renderCurrentImage()
                }
            }
        }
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
                UIColor(red: 0.11, green: 0.14, blue: 0.14, alpha: 1).cgColor,
                UIColor(red: 0.055, green: 0.065, blue: 0.065, alpha: 1).cgColor,
                UIColor(red: 0.018, green: 0.02, blue: 0.02, alpha: 1).cgColor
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

        UIColor(white: 1, alpha: style == .stage ? 0.1 : 0.085).setStroke()
        path.lineWidth = 1
        path.stroke()

        context.saveGState()
        context.setShadow(offset: CGSize(width: -3, height: -3), blur: 10, color: UIColor(white: 1, alpha: 0.045).cgColor)
        UIColor.clear.setFill()
        path.fill()
        context.restoreGState()

        context.saveGState()
        context.setShadow(offset: CGSize(width: 5, height: 8), blur: 16, color: UIColor(white: 0, alpha: 0.58).cgColor)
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
            UIColor(white: 1, alpha: 0.025).cgColor,
            UIColor.clear.cgColor,
            UIColor(white: 0, alpha: 0.08).cgColor
        ]
        layer.locations = [0, 0.48, 1]
        layer.startPoint = CGPoint(x: 0.5, y: 0)
        layer.endPoint = CGPoint(x: 0.5, y: 1)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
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

private extension CIImage {
    func normalizedExtent() -> CIImage {
        let extent = extent
        guard extent.origin != .zero else { return self }
        return transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
    }

    func croppedForExport() -> CIImage {
        let normalized = normalizedExtent()
        let extent = normalized.extent.integral
        let inset = max(1, min(extent.width, extent.height) * 0.0015)
        let cropRect = extent.insetBy(dx: inset, dy: inset).integral
        guard cropRect.width > 1, cropRect.height > 1 else { return normalized }
        return normalized.cropped(to: cropRect).normalizedExtent()
    }
}
