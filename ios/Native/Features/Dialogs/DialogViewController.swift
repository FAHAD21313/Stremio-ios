import UIKit

@MainActor
private final class DialogViewController: UIViewController {
    private let list = PanelList()
    private let shade = UIControl()
    private let card = ReferenceGlass.sheet()
    private let titleLabel = UILabel()
    private let version = UILabel()
    private let footer = UIStackView()
    private let header = UIStackView()
    private let content = UIStackView()
    private let newsList = CGSize(width: 540, height: 620)
    private var closeButton: UIButton?
    private var session: UInt32?
    private var rowCount = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        view.overrideUserInterfaceStyle = .dark
        view.tintColor = UIColor(red: 0.77, green: 0.69, blue: 1, alpha: 1)
        view.accessibilityViewIsModal = true

        shade.backgroundColor = UIColor.black.withAlphaComponent(0.50)
        shade.isAccessibilityElement = false
        shade.addAction(UIAction { [weak self] _ in self?.close() }, for: .touchUpInside)
        view.addSubview(shade)

        card.isUserInteractionEnabled = true
        view.addSubview(card)

        titleLabel.font = ReferenceAppearance.font(23, weight: 800, textStyle: .title2)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.numberOfLines = 0
        titleLabel.accessibilityTraits = .header
        let closeButton = panelButton("xmark.circle.fill", label: panelText("Close")) { [weak self] in self?.close() }
        closeButton.configuration?.image = ReferenceAppearance.icon("ph_x", size: 23)
        closeButton.configuration?.baseForegroundColor = ReferenceAppearance.text
        closeButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        self.closeButton = closeButton
        version.textAlignment = .center
        version.textColor = UIColor.white.withAlphaComponent(0.76)
        version.font = ReferenceAppearance.font(13, weight: 700, textStyle: .footnote)
        version.backgroundColor = UIColor.white.withAlphaComponent(0.06)
        version.layer.cornerRadius = 14
        version.clipsToBounds = true
        version.setContentHuggingPriority(.required, for: .horizontal)
        let versionHeight = version.heightAnchor.constraint(equalToConstant: 28)
        versionHeight.priority = .defaultHigh
        versionHeight.isActive = true
        [titleLabel, version, closeButton].forEach(header.addArrangedSubview)
        header.alignment = .center
        header.spacing = 8
        header.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(drag(_:))))
        footer.alignment = .center
        footer.spacing = 6
        [header, list.table, footer].forEach(content.addArrangedSubview)
        content.axis = .vertical
        content.spacing = 6
        content.layoutMargins = UIEdgeInsets(top: 12, left: 16, bottom: 8, right: 16)
        content.isLayoutMarginsRelativeArrangement = true
        content.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            content.topAnchor.constraint(equalTo: card.topAnchor),
            content.bottomAnchor.constraint(equalTo: card.bottomAnchor)
        ])
        list.activate = { [weak self] row, _ in
            guard let self, self.isCurrent else { return }
            row.action?(row.argument, 0)
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        shade.frame = view.bounds
        let safe = view.safeAreaLayoutGuide.layoutFrame.insetBy(dx: 12, dy: 8)
        guard safe.width > 0, safe.height > 0 else { return }
        let unit = ReferenceAppearance.pointsPerUnit(width: view.bounds.width)
        if list.releaseNotes { list.pointScale = unit }
        let width = min(safe.width, list.releaseNotes ? min(newsList.width, 736 * unit) : 540)
        let line = UIFont.preferredFont(forTextStyle: .body).lineHeight
        let desired = list.releaseNotes ? min(newsList.height, 114 + CGFloat(rowCount) * max(55, line * 2.4))
            : 94 + CGFloat(rowCount) * max(56, line + 24)
        let height = min(safe.height, max(220, desired))
        let top = traitCollection.horizontalSizeClass == .regular ? safe.midY - height / 2 : safe.maxY - height
        card.bounds.size = CGSize(width: width, height: height)
        card.center = CGPoint(x: safe.midX, y: top + height / 2)
    }

    private var isCurrent: Bool {
        session == sb_native_sheet_session() && sb_native_sheet_kind() != 0
    }

    private func close() {
        if isCurrent { sb_native_sheet_close() }
    }

    override func accessibilityPerformEscape() -> Bool {
        close()
        return true
    }

    @objc private func drag(_ gesture: UIPanGestureRecognizer) {
        let offset = max(0, gesture.translation(in: view).y)
        if gesture.state == .changed {
            card.transform = CGAffineTransform(translationX: 0, y: offset)
        } else if gesture.state == .ended || gesture.state == .cancelled {
            if gesture.state == .ended && (offset > 90 || gesture.velocity(in: view).y > 780) { close() }
            UIView.animate(withDuration: 0.18) { self.card.transform = .identity }
        }
    }

    func update() {
        let next = sb_native_sheet_session()
        guard session != next else { return }
        session = next
        view.semanticContentAttribute = i18n_rtl() != 0 ? .forceRightToLeft : .forceLeftToRight
        card.transform = .identity
        let kind = sb_native_sheet_kind()
        let news = kind == SB_SHEET_WHATS_NEW
        titleLabel.text = panelString(sb_dialog_title(kind))
        titleLabel.font = ReferenceAppearance.font(news ? 28 : 23, weight: 800, textStyle: .title2)
        version.isHidden = !news
        closeButton?.isHidden = news
        footer.isHidden = !news
        list.releaseNotes = news
        let snapshot = PanelSnapshot()
        sb_dialog_snapshot(next, PanelSnapshot.emit, Unmanaged.passUnretained(snapshot).toOpaque())
        let sections = snapshot.sections.filter { !$0.rows.isEmpty }
        if news {
            version.text = "   \(sections.first?.title ?? "")   "
            let rows = sections.flatMap(\.rows)
            let articles = rows.filter { $0.kind == Int32(SB_PANEL_TEXT) }
            rowCount = articles.count
            configureNewsActions(rows.filter { $0.action != nil })
            list.show([PanelSection(rows: articles)], preserveScroll: false)
        } else {
            rowCount = sections.reduce(0) { $0 + $1.rows.count }
            list.show(sections, preserveScroll: false)
        }
        view.setNeedsLayout()
        UIAccessibility.post(notification: .screenChanged, argument: titleLabel)
    }

    private func configureNewsActions(_ actions: [PanelRow]) {
        footer.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let unit = ReferenceAppearance.pointsPerUnit(width: view.bounds.width)
        for row in actions {
            let primary = row.symbol == "arrow.forward" || row.symbol.isEmpty
            if primary { footer.addArrangedSubview(UIView()) }
            let star = row.symbol == "star"
            let glyph = primary ? nil : ReferenceAppearance.icon(star ? "ph_star" : "ph_heart", size: 19)?
                .withTintColor(NativeStyle.color(star ? 0xffc857 : 0xff6b9a), renderingMode: .alwaysOriginal)
            var configuration = ReferenceAppearance.pill(star ? "" : row.title, selected: primary, unit: unit, icon: glyph)
            if star {
                configuration.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 9, bottom: 8, trailing: 9)
                configuration.baseForegroundColor = NativeStyle.color(0xffc857)
            }
            let control = UIButton(configuration: configuration, primaryAction: UIAction { [weak self] _ in
                guard let self, self.isCurrent else { return }
                row.action?(row.argument, 0)
            })
            let height = control.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
            height.priority = .defaultHigh
            height.isActive = true
            control.accessibilityLabel = row.title
            footer.addArrangedSubview(control)
        }
    }

    func pause() { session = nil }
}

@MainActor @_cdecl("sb_native_dialogs_create")
func createDialogs() -> UnsafeMutableRawPointer {
    Unmanaged.passRetained(DialogViewController()).toOpaque()
}

@MainActor @_cdecl("sb_native_dialogs_update")
func updateDialogs(_ address: UnsafeMutableRawPointer) {
    Unmanaged<DialogViewController>.fromOpaque(address).takeUnretainedValue().update()
}

@MainActor @_cdecl("sb_native_dialogs_pause")
func pauseDialogs(_ address: UnsafeMutableRawPointer) {
    Unmanaged<DialogViewController>.fromOpaque(address).takeUnretainedValue().pause()
}
