import StoreKit
import UIKit

final class ProPurchaseViewController: UIViewController {
    var onEntitlementChanged: (() -> Void)?

    private let purchaseManager = StoreKitPurchaseManager.shared
    private let isChinese: Bool

    private let backdropView = UIView()
    private let panelView = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterialDark))
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let benefitsLabel = UILabel()
    private let purchaseButton = UIButton(type: .system)
    private let restoreButton = UIButton(type: .system)
    private let closeButton = UIButton(type: .system)
    private let statusLabel = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)

    private var panelCenterYConstraint: NSLayoutConstraint?
    private var product: Product?
    private var isWorking = false {
        didSet { updateWorkingState() }
    }

    init(isChinese: Bool) {
        self.isChinese = isChinese
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildInterface()
        loadProduct()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        panelCenterYConstraint?.constant = view.bounds.height * ProPurchaseModalLayout.centerYOffsetRatio
    }

    private func buildInterface() {
        view.backgroundColor = .clear

        backdropView.backgroundColor = UIColor(white: 0, alpha: 0.58)
        backdropView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(backdropView)

        panelView.layer.cornerRadius = 26
        panelView.layer.cornerCurve = .continuous
        panelView.layer.masksToBounds = true
        panelView.layer.borderWidth = 1
        panelView.layer.borderColor = UIColor(white: 1, alpha: 0.12).cgColor
        panelView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(panelView)

        titleLabel.text = localized("Luma Pro 永久会员", "Luma Pro Lifetime")
        titleLabel.font = roundedFont(ofSize: 24, weight: .heavy)
        titleLabel.textColor = UIColor(red: 0.88, green: 1, blue: 0.98, alpha: 1)
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 2

        subtitleLabel.text = localized("一次购买，永久解锁全部高级滤镜。", "One-time purchase. Unlock every premium filter forever.")
        subtitleLabel.font = roundedFont(ofSize: 14, weight: .semibold)
        subtitleLabel.textColor = UIColor(white: 1, alpha: 0.74)
        subtitleLabel.textAlignment = .center
        subtitleLabel.numberOfLines = 0

        benefitsLabel.text = localized(
            "包含：\n- 全部 Pro 滤镜\n- 不限次数 Pro 滤镜拍摄\n- 高清照片保存\n- 可恢复购买",
            "Includes:\n- All Pro filters\n- Unlimited Pro filter captures\n- High-quality photo saves\n- Restore Purchases support"
        )
        benefitsLabel.font = roundedFont(ofSize: 14, weight: .semibold)
        benefitsLabel.textColor = UIColor(white: 1, alpha: 0.82)
        benefitsLabel.numberOfLines = 0

        purchaseButton.titleLabel?.font = roundedFont(ofSize: 16, weight: .heavy)
        purchaseButton.setTitle(localized("正在加载价格", "Loading price"), for: .normal)
        purchaseButton.setTitleColor(UIColor(red: 0.02, green: 0.08, blue: 0.08, alpha: 1), for: .normal)
        purchaseButton.backgroundColor = UIColor(red: 0.67, green: 0.96, blue: 0.94, alpha: 1)
        purchaseButton.layer.cornerRadius = 17
        purchaseButton.layer.cornerCurve = .continuous
        purchaseButton.addTarget(self, action: #selector(buyPro), for: .touchUpInside)

        restoreButton.titleLabel?.font = roundedFont(ofSize: 14, weight: .bold)
        restoreButton.setTitle(localized("恢复购买", "Restore Purchases"), for: .normal)
        restoreButton.setTitleColor(UIColor(white: 1, alpha: 0.78), for: .normal)
        restoreButton.addTarget(self, action: #selector(restorePurchases), for: .touchUpInside)

        closeButton.setImage(UIImage(systemName: "xmark"), for: .normal)
        closeButton.tintColor = UIColor(white: 1, alpha: 0.72)
        closeButton.addTarget(self, action: #selector(close), for: .touchUpInside)

        statusLabel.font = roundedFont(ofSize: 12, weight: .semibold)
        statusLabel.textColor = UIColor(white: 1, alpha: 0.68)
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 2
        statusLabel.text = localized("付款由 App Store 安全处理。", "Payment is securely handled by the App Store.")

        spinner.color = UIColor(red: 0.67, green: 0.96, blue: 0.94, alpha: 1)
        spinner.hidesWhenStopped = true

        let stack = UIStackView(arrangedSubviews: [
            titleLabel,
            subtitleLabel,
            benefitsLabel,
            purchaseButton,
            restoreButton,
            statusLabel
        ])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 15
        stack.translatesAutoresizingMaskIntoConstraints = false

        [titleLabel, subtitleLabel, benefitsLabel, purchaseButton, restoreButton, closeButton, statusLabel, spinner].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
        }

        panelView.contentView.addSubview(stack)
        panelView.contentView.addSubview(closeButton)
        panelView.contentView.addSubview(spinner)

        let panelCenterYConstraint = panelView.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        self.panelCenterYConstraint = panelCenterYConstraint

        NSLayoutConstraint.activate([
            backdropView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            backdropView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            backdropView.topAnchor.constraint(equalTo: view.topAnchor),
            backdropView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            panelView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: ProPurchaseModalLayout.horizontalInset),
            panelView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -ProPurchaseModalLayout.horizontalInset),
            panelCenterYConstraint,
            panelView.topAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            panelView.bottomAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -148),

            stack.leadingAnchor.constraint(equalTo: panelView.contentView.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: panelView.contentView.trailingAnchor, constant: -24),
            stack.topAnchor.constraint(equalTo: panelView.contentView.topAnchor, constant: 36),
            stack.bottomAnchor.constraint(equalTo: panelView.contentView.bottomAnchor, constant: -24),

            purchaseButton.heightAnchor.constraint(equalToConstant: 52),
            restoreButton.heightAnchor.constraint(equalToConstant: 32),

            closeButton.topAnchor.constraint(equalTo: panelView.contentView.topAnchor, constant: 12),
            closeButton.trailingAnchor.constraint(equalTo: panelView.contentView.trailingAnchor, constant: -12),
            closeButton.widthAnchor.constraint(equalToConstant: 32),
            closeButton.heightAnchor.constraint(equalTo: closeButton.widthAnchor),

            spinner.centerXAnchor.constraint(equalTo: purchaseButton.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: purchaseButton.centerYAnchor)
        ])
    }

    private func loadProduct() {
        isWorking = true
        Task { [weak self] in
            guard let self else { return }
            do {
                let product = try await purchaseManager.loadProduct(forceReload: true)
                self.product = product
                self.purchaseButton.setTitle(self.purchaseTitle(for: product), for: .normal)
                self.statusLabel.text = self.localized("付款由 App Store 安全处理。", "Payment is securely handled by the App Store.")
            } catch {
                self.statusLabel.text = self.localized("暂时无法加载购买项目，请稍后重试。", "The Pro purchase is unavailable. Please try again later.")
                self.purchaseButton.setTitle(self.localized("无法购买", "Unavailable"), for: .normal)
            }
            self.isWorking = false
        }
    }

    @objc private func buyPro() {
        guard !isWorking else { return }
        isWorking = true
        statusLabel.text = localized("正在连接 App Store", "Connecting to the App Store")

        Task { [weak self] in
            guard let self else { return }
            do {
                let didPurchase = try await purchaseManager.purchaseLifetimePro()
                if didPurchase {
                    self.statusLabel.text = self.localized("已解锁 Luma Pro", "Luma Pro unlocked")
                    self.onEntitlementChanged?()
                    self.dismiss(animated: true)
                } else {
                    self.statusLabel.text = self.localized("已取消购买", "Purchase cancelled")
                }
            } catch {
                self.statusLabel.text = self.message(for: error)
            }
            self.isWorking = false
        }
    }

    @objc private func restorePurchases() {
        guard !isWorking else { return }
        isWorking = true
        statusLabel.text = localized("正在恢复购买", "Restoring purchases")

        Task { [weak self] in
            guard let self else { return }
            do {
                let restored = try await purchaseManager.restorePurchases()
                if restored {
                    self.statusLabel.text = self.localized("已恢复 Luma Pro", "Luma Pro restored")
                    self.onEntitlementChanged?()
                    self.dismiss(animated: true)
                } else {
                    self.statusLabel.text = self.localized("没有找到可恢复的购买", "No purchases found to restore")
                }
            } catch {
                self.statusLabel.text = self.message(for: error)
            }
            self.isWorking = false
        }
    }

    @objc private func close() {
        dismiss(animated: true)
    }

    private func updateWorkingState() {
        purchaseButton.isEnabled = !isWorking && product != nil
        restoreButton.isEnabled = !isWorking
        closeButton.isEnabled = !isWorking
        purchaseButton.alpha = purchaseButton.isEnabled ? 1 : 0.62
        restoreButton.alpha = restoreButton.isEnabled ? 1 : 0.62

        if isWorking {
            spinner.startAnimating()
            purchaseButton.setTitle("", for: .normal)
        } else {
            spinner.stopAnimating()
            purchaseButton.setTitle(product.map(purchaseTitle) ?? localized("无法购买", "Unavailable"), for: .normal)
        }
    }

    private func purchaseTitle(for product: Product) -> String {
        ProPurchasePolicy.purchaseTitle(displayPrice: product.displayPrice, isChinese: isChinese)
    }

    private func message(for error: Error) -> String {
        if let purchaseError = error as? StoreKitPurchaseManager.PurchaseError {
            switch purchaseError {
            case .productUnavailable:
                return localized("暂时无法加载购买项目，请稍后重试。", "The Pro purchase is unavailable. Please try again later.")
            case .pending:
                return localized("购买正在等待批准。", "The purchase is pending approval.")
            case .verificationFailed:
                return localized("无法验证购买，请稍后重试。", "The purchase could not be verified.")
            }
        }

        return localized("购买失败，请稍后重试。", "Purchase failed. Please try again.")
    }

    private func localized(_ chinese: String, _ english: String) -> String {
        isChinese ? chinese : english
    }

    private func roundedFont(ofSize size: CGFloat, weight: UIFont.Weight) -> UIFont {
        let descriptor = UIFont.systemFont(ofSize: size, weight: weight).fontDescriptor.withDesign(.rounded)
            ?? UIFont.systemFont(ofSize: size, weight: weight).fontDescriptor
        return UIFont(descriptor: descriptor, size: size)
    }
}
