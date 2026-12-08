import CoreText
import UIKit

@MainActor
final class SettingsPreview: UIView {
    private struct Contents: Equatable {
        let kind: Int32
        let title: String
        let detail: String
        let font: String
        let size: Float
        let position: Float
        let background: Float
        let foreground: UInt32
        let outline: UInt32
        let accent: UInt32
    }

    private let artwork = PosterArtwork()
    private let image = UIImageView()
    private let heading = UILabel()
    private let detail = UILabel()
    private let shade = CAGradientLayer()
    private var currentArt = ""
    private var contents: Contents?
    private var request: Operation?
    private var fonts: [String: String] = [:]
    private var pendingFonts = Set<String>()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = NativeStyle.surface
        clipsToBounds = true
        layer.cornerRadius = 16
        layer.cornerCurve = .continuous
        image.contentMode = .scaleAspectFill
        addSubview(image)
        shade.colors = [UIColor.black.withAlphaComponent(0.1).cgColor, UIColor.black.withAlphaComponent(0.78).cgColor]
        layer.addSublayer(shade)
        for label in [heading, detail] {
            label.textAlignment = .center
            label.numberOfLines = 2
            addSubview(label)
        }
        heading.textColor = .white
        detail.font = .preferredFont(forTextStyle: .caption1)
        detail.adjustsFontForContentSizeCategory = true
    }

    required init?(coder: NSCoder) { nil }

    func update(kind: Int32, model: SBSettingsPreview, art: String) {
        let next = Contents(kind: kind, title: panelString(model.title), detail: panelString(model.detail),
                            font: panelString(model.font), size: model.size, position: model.position,
                            background: model.background, foreground: model.foreground,
                            outline: model.outline, accent: model.accent)
        if currentArt != art {
            currentArt = art
            request?.cancel()
            request = artwork.request(poster: art, backdrop: "", pixels: 760) { [weak self] result in
                guard let self, self.currentArt == art else { return }
                if UIAccessibility.isReduceMotionEnabled { self.image.image = result?.image }
                else {
                    UIView.transition(with: self.image, duration: 0.24, options: .transitionCrossDissolve) {
                        self.image.image = result?.image
                    }
                }
            }
        }
        guard contents != next else { return }
        contents = next
        configureLabels()
    }

    func pause() {
        request?.cancel()
        request = nil
        artwork.cancelPending()
        currentArt = ""
    }

    func clearArtworkCache() { artwork.clear() }

    private func configureLabels() {
        guard let contents else { return }
        if contents.kind == Int32(SB_PREVIEW_SUBTITLES) {
            let size = CGFloat(contents.size)
            let font = fonts[contents.font].flatMap { UIFont(name: $0, size: size) } ?? .systemFont(ofSize: size, weight: .semibold)
            let centered = NSMutableParagraphStyle()
            centered.alignment = .center
            centered.lineBreakMode = .byWordWrapping
            heading.attributedText = NSAttributedString(string: contents.title, attributes: [
                .font: font, .foregroundColor: NativeStyle.color(contents.foreground),
                .strokeColor: NativeStyle.color(contents.outline), .strokeWidth: -2.8, .paragraphStyle: centered
            ])
            heading.backgroundColor = UIColor.black.withAlphaComponent(CGFloat(min(1, max(0, contents.background))))
            heading.layer.cornerRadius = 6
            heading.clipsToBounds = true
            detail.text = nil
            loadFont(contents.font)
        } else {
            heading.attributedText = nil
            heading.font = .preferredFont(forTextStyle: .title2)
            heading.text = contents.title
            heading.backgroundColor = .clear
            detail.text = contents.detail
            detail.textColor = .white
            detail.backgroundColor = NativeStyle.color(contents.accent).withAlphaComponent(0.58)
            detail.layer.cornerRadius = 8
            detail.clipsToBounds = true
        }
        setNeedsLayout()
    }

    private func loadFont(_ file: String) {
        guard !file.isEmpty, fonts[file] == nil, pendingFonts.insert(file).inserted,
              let root = Bundle.main.resourceURL else { return }
        let url = root.appendingPathComponent("assets/fonts/\(file).ttf")
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let provider = CGDataProvider(url: url as CFURL)
            let name = provider.flatMap { CGFont($0)?.postScriptName }.map { $0 as String } ?? ""
            if !name.isEmpty { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.pendingFonts.remove(file)
                self.fonts[file] = name
                if self.contents?.font == file { self.configureLabels() }
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        image.frame = bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shade.frame = bounds
        CATransaction.commit()
        guard let contents else { return }
        let maxWidth = max(1, bounds.width - 32)
        let size = heading.sizeThatFits(CGSize(width: maxWidth, height: bounds.height))
        let titleWidth = min(maxWidth, size.width.rounded(.up) + 16)
        let titleHeight = min(bounds.height, size.height.rounded(.up) + 8)
        let titleY = contents.kind == Int32(SB_PREVIEW_SUBTITLES) ?
            max(0, bounds.height * (1 - CGFloat(contents.position)) - titleHeight - 4) :
            max(0, bounds.midY - titleHeight * 0.55)
        heading.frame = CGRect(x: (bounds.width - titleWidth) / 2, y: titleY, width: titleWidth, height: titleHeight)
        let subtitle = detail.sizeThatFits(CGSize(width: maxWidth, height: 60))
        let width = min(maxWidth, subtitle.width.rounded(.up) + 16)
        detail.frame = CGRect(x: (bounds.width - width) / 2, y: heading.frame.maxY + 9,
                              width: width, height: subtitle.height.rounded(.up) + 7)
    }
}

@MainActor
final class SettingsPalette: UIView {
    private var colors: [UIButton] = []
    var changed: (() -> Void)?
    private var lastPick = -1

    override init(frame: CGRect) {
        super.init(frame: frame)
        let grid = UIStackView()
        grid.axis = .vertical
        grid.spacing = 2
        grid.distribution = .fillEqually
        grid.translatesAutoresizingMaskIntoConstraints = false
        addSubview(grid)
        NSLayoutConstraint.activate([
            grid.widthAnchor.constraint(lessThanOrEqualToConstant: 330),
            grid.centerXAnchor.constraint(equalTo: centerXAnchor),
            grid.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            grid.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12)
        ])
        let width = grid.widthAnchor.constraint(equalTo: widthAnchor, constant: -28)
        width.priority = .defaultHigh
        width.isActive = true

        var row: UIStackView?
        for index in 0..<Int(sb_settings_swatch_count()) {
            if index % 5 == 0 {
                let stack = UIStackView()
                stack.distribution = .fillEqually
                stack.alignment = .center
                grid.addArrangedSubview(stack)
                row = stack
            }
            let button = UIButton(type: .system)
            button.tag = index
            button.heightAnchor.constraint(equalToConstant: 44).isActive = true
            button.addAction(UIAction { [weak self] _ in self?.pick(index) }, for: .touchUpInside)
            row?.addArrangedSubview(button)
            colors.append(button)
        }
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(scrub(_:)))
        hold.minimumPressDuration = 0.18
        addGestureRecognizer(hold)
    }

    required init?(coder: NSCoder) { nil }

    func refresh() {
        let selected = Int(sb_settings_swatch_selected())
        for (index, button) in colors.enumerated() {
            let name = panelString(sb_settings_swatch_name(Int32(index)))
            let on = selected == index
            guard button.accessibilityLabel != name || button.isSelected != on || button.currentImage == nil else { continue }
            button.accessibilityLabel = name
            button.isSelected = on
            button.accessibilityTraits = on ? [.button, .selected] : .button
            let symbol = index == 0 ? "textformat" : index == 1 ? "photo.circle.fill" :
                on ? "checkmark.circle.fill" : "circle.fill"
            button.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 26)), for: .normal)
            button.tintColor = index < 2 ? .label : NativeStyle.color(sb_settings_swatch_color(Int32(index)))
        }
    }

    private func pick(_ index: Int) {
        sb_panel_activity()
        sb_settings_select_swatch(Int32(index))
        refresh()
        changed?()
    }

    @objc private func scrub(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began || gesture.state == .changed else { lastPick = -1; return }
        let point = gesture.location(in: self)
        guard let button = colors.first(where: { $0.convert($0.bounds, to: self).contains(point) }),
              button.tag != lastPick else { return }
        lastPick = button.tag
        pick(button.tag)
    }
}
