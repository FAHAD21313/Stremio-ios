import UIKit

@MainActor
final class HomeShelfHeader: UICollectionReusableView {
    private let title = UILabel()
    private let chips = UIStackView()
    private let scroll = UIScrollView()
    private let moodRow = UIStackView()
    private let mainMood = UIButton(type: .system)
    private var arrange: (() -> Void)?
    private var pick: ((Int32) -> Void)?
    private var lastTitles: [String] = []
    private var lastMoods: [Int32] = []
    private var lastSelected: Int32 = -1
    private var lastUnit: CGFloat = 0
    private var lastAccent: UInt32 = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        title.font = .preferredFont(forTextStyle: .title3)
        title.adjustsFontForContentSizeCategory = true
        title.textColor = .label
        title.numberOfLines = 0
        title.accessibilityTraits = .header
        title.isUserInteractionEnabled = true
        title.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(hold(_:))))
        scroll.showsHorizontalScrollIndicator = false
        moodRow.isHidden = true
        moodRow.alignment = .center
        moodRow.spacing = 6
        moodRow.addArrangedSubview(mainMood)
        moodRow.addArrangedSubview(scroll)
        mainMood.setContentHuggingPriority(.required, for: .horizontal)
        mainMood.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(hold(_:))))
        chips.spacing = 5
        chips.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(chips)
        let stack = UIStackView(arrangedSubviews: [title, moodRow])
        stack.axis = .vertical
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            chips.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            chips.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            chips.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            chips.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            chips.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 5),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5)
        ])
    }

    required init?(coder: NSCoder) { nil }

    func configure(title: String, moods: [(Int32, String)], selected: Int32, unit: CGFloat, accent: UInt32,
                   arrange: @escaping () -> Void, pick: @escaping (Int32) -> Void) {
        self.title.text = title
        self.title.font = ReferenceAppearance.font(30 * unit, weight: 800, textStyle: .title2)
        self.title.textColor = ReferenceAppearance.text
        self.arrange = arrange
        self.pick = pick
        let arrangeAction = UIAccessibilityCustomAction(name: panelText("Arrange rows")) { _ in arrange(); return true }
        self.title.accessibilityCustomActions = [arrangeAction]
        mainMood.accessibilityCustomActions = [arrangeAction]
        let choices = moods.map { $0.0 }
        let labels = moods.map { $0.1 }
        guard choices != lastMoods || labels != lastTitles || selected != lastSelected ||
              abs(lastUnit - unit) > 0.005 || lastAccent != accent else { return }
        lastMoods = choices
        lastTitles = labels
        lastSelected = selected
        lastUnit = unit
        lastAccent = accent
        self.title.isHidden = !choices.isEmpty
        moodRow.isHidden = choices.isEmpty
        chips.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let mainIdentity = UIAction.Identifier("main-mood")
        mainMood.removeAction(identifiedBy: mainIdentity, for: .touchUpInside)
        guard let main = moods.first else { return }
        mainMood.configuration = style(main.1, value: main.0, selected: selected < 0 || main.0 == selected,
                                       unit: unit, accent: accent, main: true)
        mainMood.addAction(UIAction(identifier: mainIdentity) { [weak self] _ in
            self?.pick?(main.0)
        }, for: .touchUpInside)
        mainMood.accessibilityTraits = selected < 0 || main.0 == selected ? [.button, .selected] : .button
        for (value, label) in moods.dropFirst() {
            let config = style(label, value: value, selected: value == selected, unit: unit, accent: accent, main: false)
            let chip = UIButton(configuration: config, primaryAction: UIAction { [weak self] _ in self?.pick?(value) })
            let minHeight = chip.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
            minHeight.priority = .defaultHigh
            minHeight.isActive = true
            if value == selected { chip.accessibilityTraits.insert(.selected) }
            chips.addArrangedSubview(chip)
        }
    }

    private func style(_ title: String, value: Int32, selected: Bool, unit: CGFloat, accent: UInt32,
                       main: Bool) -> UIButton.Configuration {
        let name = panelString(sb_home_mood_icon(value))
        var configuration = ReferenceAppearance.pill(title, unit: unit,
            icon: ReferenceAppearance.icon(name, size: (main ? 36.0 : 26.0) * unit))
        configuration.background.backgroundColor = selected
            ? ReferenceAppearance.tint(accent, alpha: 0.36) : UIColor.white.withAlphaComponent(0.055)
        if main {
            configuration.contentInsets = .init(top: 11, leading: 12, bottom: 11, trailing: 12)
        }
        return configuration
    }

    @objc private func hold(_ gesture: UILongPressGestureRecognizer) { if gesture.state == .began { arrange?() } }
}
