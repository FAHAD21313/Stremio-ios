import UIKit

@MainActor
final class DownloadHelpCard: UIStackView {
    private let sample = UIView()
    private let holdRing = CAShapeLayer()
    private let deleteLane = UIView()
    private let holdLane = UIView()
    var showsExamples = true {
        didSet { if showsExamples != oldValue { updateMotion() } }
    }

    init(onDismiss: @escaping () -> Void) {
        super.init(frame: .zero)
        axis = .vertical
        spacing = 9
        isLayoutMarginsRelativeArrangement = true
        directionalLayoutMargins = .init(top: 13, leading: 14, bottom: 10, trailing: 14)
        backgroundColor = NativeStyle.surface.withAlphaComponent(0.79)
        layer.cornerRadius = 15
        layer.borderColor = UIColor.white.withAlphaComponent(0.12).cgColor
        layer.borderWidth = 0.75

        for illustration in [deleteLane, holdLane] {
            illustration.widthAnchor.constraint(equalToConstant: 50).isActive = true
            illustration.heightAnchor.constraint(equalToConstant: 32).isActive = true
            illustration.isAccessibilityElement = false
            illustration.isUserInteractionEnabled = false
            illustration.clipsToBounds = true
            illustration.layer.cornerRadius = 8
        }
        buildSwipe()
        buildHold()
        addArrangedSubview(instruction("Swipe left to delete", illustration: deleteLane))
        addArrangedSubview(instruction("Hold one to see its stream", illustration: holdLane))

        let closeLine = UIStackView()
        closeLine.axis = .vertical
        closeLine.alignment = .trailing
        let text = panelText("Got it")
        let button = UIButton(configuration: ReferenceAppearance.pill(text, selected: true, unit: 0.57),
                              primaryAction: UIAction { _ in onDismiss() })
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        closeLine.addArrangedSubview(button)
        addArrangedSubview(closeLine)
    }

    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isHidden: Bool {
        didSet { if isHidden != oldValue { updateMotion() } }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateMotion()
    }

    private func instruction(_ text: String, illustration: UIView) -> UIStackView {
        let label = UILabel()
        label.text = panelText(text)
        label.textColor = ReferenceAppearance.text
        label.font = ReferenceAppearance.font(14, weight: 700, textStyle: .footnote)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        let row = UIStackView(arrangedSubviews: [illustration, label])
        row.alignment = .center
        row.spacing = 12
        return row
    }

    private func buildSwipe() {
        deleteLane.backgroundColor = NativeStyle.color(0xe53e3e)
        let trash = UIImageView(image: ReferenceAppearance.icon("ph_trash", size: 14))
        trash.contentMode = .center
        trash.tintColor = .white
        trash.frame = CGRect(x: 28, y: 0, width: 22, height: 32)
        deleteLane.addSubview(trash)
        sample.frame = CGRect(x: -8, y: 0, width: 50, height: 32)
        sample.layer.cornerRadius = 8
        sample.backgroundColor = NativeStyle.color(0x3a3648)
        for frame in [CGRect(x: 10, y: 7, width: 12, height: 18),
                      CGRect(x: 27, y: 9, width: 15, height: 4),
                      CGRect(x: 27, y: 18, width: 11, height: 3)] {
            let block = UIView(frame: frame)
            block.backgroundColor = UIColor.white.withAlphaComponent(0.23)
            block.layer.cornerRadius = 2
            sample.addSubview(block)
        }
        deleteLane.addSubview(sample)
    }

    private func buildHold() {
        let center = CGPoint(x: 25, y: 16)
        let circle = UIView(frame: CGRect(x: center.x - 13, y: center.y - 13, width: 26, height: 26))
        circle.backgroundColor = UIColor.white.withAlphaComponent(0.08)
        circle.layer.cornerRadius = 13
        holdLane.addSubview(circle)
        holdRing.path = UIBezierPath(arcCenter: center, radius: 12, startAngle: -.pi / 2,
                                      endAngle: 3 * .pi / 2, clockwise: true).cgPath
        holdRing.fillColor = UIColor.clear.cgColor
        holdRing.strokeColor = NativeStyle.color(sb_panel_accent()).cgColor
        holdRing.lineWidth = 2
        holdRing.lineCap = .round
        holdRing.strokeEnd = 0.75
        holdLane.layer.addSublayer(holdRing)
        let centerDot = UIView(frame: CGRect(x: center.x - 5, y: center.y - 5, width: 10, height: 10))
        centerDot.backgroundColor = UIColor.white.withAlphaComponent(0.8)
        centerDot.layer.cornerRadius = 5
        holdLane.addSubview(centerDot)
    }

    private func updateMotion() {
        sample.layer.removeAnimation(forKey: "swipe")
        holdRing.removeAnimation(forKey: "hold")
        guard window != nil, !isHidden, showsExamples, !UIAccessibility.isReduceMotionEnabled else { return }

        let swipe = CAKeyframeAnimation(keyPath: "transform.translation.x")
        swipe.values = [8, 8, -16, -16, 8]
        swipe.keyTimes = [0, 0.17, 0.54, 0.79, 1]
        swipe.duration = 2.4
        swipe.repeatCount = .infinity
        sample.layer.add(swipe, forKey: "swipe")

        let hold = CAKeyframeAnimation(keyPath: "strokeEnd")
        hold.values = [0, 1, 1, 0, 0]
        hold.keyTimes = [0, 0.6, 0.7, 0.73, 1]
        hold.duration = 2
        hold.repeatCount = .infinity
        holdRing.add(hold, forKey: "hold")
    }
}
