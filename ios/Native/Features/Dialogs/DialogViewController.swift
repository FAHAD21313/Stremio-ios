import UIKit

@MainActor
private final class DialogViewController: UIViewController {
    private let list = PanelList()
    private let shade = UIControl()
    private let card = ReferenceGlass.sheet()
    private let titleLabel = UILabel()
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
        let header = UIStackView(arrangedSubviews: [titleLabel, closeButton])
        header.alignment = .center
        header.spacing = 8
        header.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(drag(_:))))
        let content = UIStackView(arrangedSubviews: [header, list.table])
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
        let width = min(safe.width, 540)
        let line = UIFont.preferredFont(forTextStyle: .body).lineHeight
        let desired = 94 + CGFloat(rowCount) * max(56, line + 24)
        let height = min(safe.height, max(260, desired))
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
        titleLabel.text = panelString(sb_dialog_title(sb_native_sheet_kind()))
        let snapshot = PanelSnapshot()
        sb_dialog_snapshot(next, PanelSnapshot.emit, Unmanaged.passUnretained(snapshot).toOpaque())
        let sections = snapshot.sections.filter { !$0.rows.isEmpty }
        rowCount = sections.reduce(0) { $0 + $1.rows.count }
        list.show(sections, preserveScroll: false)
        view.setNeedsLayout()
        UIAccessibility.post(notification: .screenChanged, argument: titleLabel)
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
