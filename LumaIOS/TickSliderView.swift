import UIKit

final class TickSliderView: UIControl {
    var value: Int = 5 {
        didSet {
            value = max(minimumValue, min(maximumValue, value))
            setNeedsDisplay()
            if oldValue != value {
                selectionFeedback.selectionChanged()
                sendActions(for: .valueChanged)
            }
        }
    }

    let minimumValue = -10
    let maximumValue = 20

    var normalizedValue: Float {
        Float(value) / 10
    }

    private let selectionFeedback = UISelectionFeedbackGenerator()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isMultipleTouchEnabled = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: 34)
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }

        let steps = maximumValue - minimumValue
        let availableWidth = rect.width - 20
        let startX = rect.minX + 10
        let centerY = rect.midY

        context.setLineCap(.round)

        for offset in 0...steps {
            let valueAtTick = minimumValue + offset
            let progress = CGFloat(offset) / CGFloat(steps)
            let x = startX + progress * availableWidth
            let isMajor = valueAtTick % 5 == 0
            let isActive = value >= 0
                ? valueAtTick >= 0 && valueAtTick <= value
                : valueAtTick <= 0 && valueAtTick >= value
            let height: CGFloat = isMajor ? 28 : 18
            let color = isActive || valueAtTick == 0
                ? UIColor(red: 0.44, green: 0.92, blue: 0.9, alpha: 1)
                : UIColor(white: 0.38, alpha: 1)

            context.setStrokeColor(color.cgColor)
            context.setShadow(
                offset: .zero,
                blur: isActive ? 5 : 0,
                color: UIColor(red: 0.44, green: 0.92, blue: 0.9, alpha: isActive ? 0.35 : 0).cgColor
            )
            context.setLineWidth(isMajor ? 3.6 : 3)
            context.move(to: CGPoint(x: x, y: centerY - height / 2))
            context.addLine(to: CGPoint(x: x, y: centerY + height / 2))
            context.strokePath()
            context.setShadow(offset: .zero, blur: 0, color: nil)
        }
    }

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        selectionFeedback.prepare()
        updateValue(with: touch)
        return true
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        updateValue(with: touch)
        return true
    }

    private func updateValue(with touch: UITouch) {
        let location = touch.location(in: self)
        let availableWidth = bounds.width - 20
        guard availableWidth > 0 else { return }
        let progress = max(0, min(1, (location.x - 10) / availableWidth))
        value = minimumValue + Int(round(progress * CGFloat(maximumValue - minimumValue)))
    }
}
