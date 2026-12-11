import UIKit

@MainActor
final class DownloadDetailsViewController: UIViewController {
    private let metadata: String
    private let lines: [String]
    private let file: String
    private let accent: UInt32
    private let playOnTV: (() -> Void)?
    private let shade = UIControl()
    private let card = ReferenceGlass.sheet()
    private let grip = UIView()
    private let scroll = UIScrollView()

    init(title: String, metadata: String, lines: [String], file: String,
         accent: UInt32, playOnTV: (() -> Void)?) {
        self.metadata = metadata
        self.lines = lines
        self.file = file
        self.accent = accent
        self.playOnTV = playOnTV
        super.init(nibName: nil, bundle: nil)
        self.title = title
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.overrideUserInterfaceStyle = .dark
        view.semanticContentAttribute = i18n_rtl() != 0 ? .forceRightToLeft : .forceLeftToRight
        view.accessibilityViewIsModal = true
        shade.backgroundColor = UIColor.black.withAlphaComponent(0.51)
        shade.isAccessibilityElement = false
        shade.addAction(UIAction { [weak self] _ in self?.dismiss(animated: true) }, for: .touchUpInside)
        view.addSubview(shade)
        card.isUserInteractionEnabled = true
        view.addSubview(card)

        let handle = UIControl()
        handle.accessibilityLabel = panelText("Close")
        handle.accessibilityTraits = .button
        handle.isAccessibilityElement = true
        handle.addAction(UIAction { [weak self] _ in self?.dismiss(animated: true) }, for: .touchUpInside)
        handle.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(pull(_:))))
        handle.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(handle)
        grip.backgroundColor = UIColor.white.withAlphaComponent(0.27)
        grip.layer.cornerRadius = 2
        grip.isUserInteractionEnabled = false
        grip.translatesAutoresizingMaskIntoConstraints = false
        handle.addSubview(grip)
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.alwaysBounceVertical = true
        card.addSubview(scroll)

        let unit = ReferenceAppearance.pointsPerUnit(width: view.bounds.width)
        let content = UIStackView()
        content.axis = .vertical
        content.spacing = 10
        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(content)
        let heading = label(title ?? "", size: 38 * unit, weight: 800, style: .title2)
        heading.accessibilityTraits = .header
        content.addArrangedSubview(heading)
        if !metadata.isEmpty {
            content.addArrangedSubview(label(metadata, size: 23 * unit, weight: 600, style: .subheadline,
                                             color: ReferenceAppearance.secondary))
        }
        if let playOnTV {
            let button = UIButton(type: .system)
            button.configuration = ReferenceAppearance.pill(panelText("Play on TV"), selected: true, unit: unit,
                                                             icon: ReferenceAppearance.icon("ph_cast", size: 40 * unit))
            button.addAction(UIAction { _ in playOnTV() }, for: .touchUpInside)
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            content.addArrangedSubview(button)
        }
        if lines.allSatisfy(\.isEmpty) {
            content.addArrangedSubview(infoBox(nil, panelText("No details kept for this download."), unit: unit))
        } else {
            let addon = lines.first ?? ""
            let stream = lines.count > 1 ? lines[1] : ""
            if !addon.isEmpty || !stream.isEmpty {
                content.addArrangedSubview(infoBox(stream.isEmpty ? nil : addon, stream.isEmpty ? addon : stream, unit: unit))
            }
            if lines.count > 2, !lines[2].isEmpty {
                content.addArrangedSubview(infoBox(panelText("DETAILS"), lines[2], unit: unit))
            }
        }
        if !file.isEmpty {
            content.addArrangedSubview(infoBox(panelText("FILE"), file, unit: unit))
        }
        let area = scroll.contentLayoutGuide
        NSLayoutConstraint.activate([
            handle.topAnchor.constraint(equalTo: card.topAnchor),
            handle.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            handle.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            handle.heightAnchor.constraint(equalToConstant: 30),
            grip.topAnchor.constraint(equalTo: handle.topAnchor, constant: 8),
            grip.centerXAnchor.constraint(equalTo: handle.centerXAnchor),
            grip.widthAnchor.constraint(equalToConstant: 34),
            grip.heightAnchor.constraint(equalToConstant: 4),
            scroll.topAnchor.constraint(equalTo: handle.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            content.topAnchor.constraint(equalTo: area.topAnchor),
            content.leadingAnchor.constraint(equalTo: area.leadingAnchor, constant: 16),
            content.trailingAnchor.constraint(equalTo: area.trailingAnchor, constant: -16),
            content.bottomAnchor.constraint(equalTo: area.bottomAnchor, constant: -24),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -32)
        ])
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        shade.frame = view.bounds
        let safe = view.safeAreaLayoutGuide.layoutFrame.insetBy(dx: 8, dy: 8)
        guard safe.width > 0, safe.height > 0 else { return }
        let unit = ReferenceAppearance.pointsPerUnit(width: view.bounds.width)
        let wide = sb_sidebar_available() != 0
        let width = min(safe.width, wide ? 876 * unit : safe.width)
        let height = min(safe.height, max(0, view.bounds.height * 0.74 - view.safeAreaInsets.bottom))
        card.bounds.size = CGSize(width: width, height: height)
        card.center = CGPoint(x: safe.midX, y: wide ? safe.midY : safe.maxY - height / 2)
        grip.isHidden = wide
    }

    private func infoBox(_ heading: String?, _ text: String, unit: CGFloat) -> UIStackView {
        let box = UIStackView()
        box.axis = .vertical
        box.spacing = 8
        box.isLayoutMarginsRelativeArrangement = true
        box.directionalLayoutMargins = .init(top: 12, leading: 14, bottom: 12, trailing: 14)
        box.backgroundColor = UIColor.white.withAlphaComponent(0.04)
        box.layer.cornerRadius = 13
        box.layer.borderColor = UIColor.white.withAlphaComponent(0.09).cgColor
        box.layer.borderWidth = 0.75
        if let heading, !heading.isEmpty {
            let caption = label(heading, size: 19 * unit, weight: 800, style: .caption1,
                                color: NativeStyle.color(accent))
            caption.accessibilityTraits = .header
            box.addArrangedSubview(caption)
        }
        box.addArrangedSubview(label(text, size: 24 * unit, weight: 500, style: .body,
                                      color: UIColor.white.withAlphaComponent(0.82)))
        return box
    }

    private func label(_ text: String, size: CGFloat, weight: Int, style: UIFont.TextStyle,
                       color: UIColor? = nil) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = color ?? ReferenceAppearance.text
        label.numberOfLines = 0
        label.lineBreakMode = .byCharWrapping
        label.font = ReferenceAppearance.font(size, weight: weight, textStyle: style)
        label.adjustsFontForContentSizeCategory = true
        return label
    }

    @objc private func pull(_ gesture: UIPanGestureRecognizer) {
        let offset = max(0, gesture.translation(in: view).y)
        switch gesture.state {
        case .changed:
            card.transform = CGAffineTransform(translationX: 0, y: offset)
            shade.alpha = max(0, 1 - offset / max(1, card.bounds.height))
        case .ended, .cancelled:
            if gesture.state == .ended, offset > 80 || gesture.velocity(in: view).y > 770 {
                dismiss(animated: true)
            } else {
                UIView.animate(withDuration: 0.18) { [self] in
                    card.transform = .identity
                    shade.alpha = 1
                }
            }
        default: break
        }
    }

    override func accessibilityPerformEscape() -> Bool {
        dismiss(animated: true)
        return true
    }
}
