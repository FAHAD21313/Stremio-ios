import UIKit

@MainActor
private final class SidebarViewController: UIViewController {
    private let list = PanelList(.sidebar)
    private let drawer = UIView()
    private let surface = ReferenceGlass(top: UIColor(white: 0.19, alpha: 0.96),
                                         bottom: UIColor(red: 0.105, green: 0.09, blue: 0.14, alpha: 0.96),
                                         rim: 0.19, radius: 22)
    private let markSurface = ReferenceGlass(top: NativeStyle.color(0x7b66ff), bottom: NativeStyle.color(0x553fe0),
                                             rim: 0, capsule: true)
    private let heading = UILabel()
    private var width: NSLayoutConstraint?
    private var unit: CGFloat = 0.57
    private let shade = UIControl()
    private let close = panelButton("sidebar.leading", label: panelText("Close")) {
        sb_panel_navigate(Int32(SB_NAV_SIDEBAR), 0)
    }
    private var refreshAt: CFTimeInterval = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        view.overrideUserInterfaceStyle = .dark
        view.isOpaque = false
        view.backgroundColor = .clear
        view.accessibilityViewIsModal = true

        shade.backgroundColor = UIColor.black.withAlphaComponent(100.0 / 255)
        shade.addAction(UIAction { _ in sb_panel_navigate(Int32(SB_NAV_SIDEBAR), 0) }, for: .touchUpInside)
        shade.isAccessibilityElement = false

        drawer.layer.cornerRadius = 22
        drawer.layer.cornerCurve = .continuous
        drawer.layer.shadowColor = UIColor.black.cgColor
        drawer.layer.shadowOpacity = 0.4
        drawer.layer.shadowRadius = 16
        drawer.layer.shadowOffset = CGSize(width: 0, height: 5)
        drawer.tintColor = UIColor(red: 0.77, green: 0.69, blue: 1, alpha: 1)

        heading.text = "Stremio Origin"
        heading.textColor = ReferenceAppearance.text
        heading.font = ReferenceAppearance.font(25 * unit, weight: 800, textStyle: .headline)
        heading.adjustsFontSizeToFitWidth = true
        heading.minimumScaleFactor = 0.7
        heading.accessibilityTraits = .header
        let mark = UIImageView(image: ReferenceAppearance.icon("p_play", size: 16))
        mark.tintColor = .white
        mark.contentMode = .center
        mark.translatesAutoresizingMaskIntoConstraints = false
        markSurface.addSubview(mark)
        markSurface.translatesAutoresizingMaskIntoConstraints = false
        close.configuration?.image = ReferenceAppearance.icon("ph_sidebar", size: 32)
        close.configuration?.baseForegroundColor = ReferenceAppearance.text
        close.configuration?.background.backgroundColor = UIColor.black.withAlphaComponent(0.24)
        close.configuration?.background.strokeColor = UIColor.white.withAlphaComponent(0.19)
        close.configuration?.background.strokeWidth = 0.75
        close.configuration?.cornerStyle = .capsule
        let header = UIStackView(arrangedSubviews: [close, markSurface, heading])
        header.alignment = .center
        header.spacing = 8
        header.setCustomSpacing(11, after: close)

        for child in [shade, drawer] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        for child in [surface, header, list.table] {
            child.translatesAutoresizingMaskIntoConstraints = false
            drawer.addSubview(child)
        }
        let safe = view.safeAreaLayoutGuide
        let width = drawer.widthAnchor.constraint(equalToConstant: 240)
        self.width = width
        let minimumClose = close.widthAnchor.constraint(equalToConstant: 51)
        minimumClose.priority = .defaultHigh
        NSLayoutConstraint.activate([
            shade.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            shade.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            shade.topAnchor.constraint(equalTo: view.topAnchor),
            shade.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            drawer.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 8),
            drawer.topAnchor.constraint(equalTo: safe.topAnchor, constant: 8),
            drawer.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -8),
            surface.topAnchor.constraint(equalTo: drawer.topAnchor),
            surface.leadingAnchor.constraint(equalTo: drawer.leadingAnchor),
            surface.trailingAnchor.constraint(equalTo: drawer.trailingAnchor),
            surface.bottomAnchor.constraint(equalTo: drawer.bottomAnchor),
            mark.centerXAnchor.constraint(equalTo: markSurface.centerXAnchor, constant: 1),
            mark.centerYAnchor.constraint(equalTo: markSurface.centerYAnchor),
            markSurface.widthAnchor.constraint(equalToConstant: 25),
            markSurface.heightAnchor.constraint(equalTo: markSurface.widthAnchor),
            minimumClose,
            close.heightAnchor.constraint(equalTo: close.widthAnchor),
            width,
            header.leadingAnchor.constraint(equalTo: drawer.leadingAnchor, constant: 6),
            header.trailingAnchor.constraint(equalTo: drawer.trailingAnchor, constant: -12),
            header.topAnchor.constraint(equalTo: drawer.topAnchor, constant: 4),
            list.table.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 11),
            list.table.leadingAnchor.constraint(equalTo: drawer.leadingAnchor, constant: 9),
            list.table.trailingAnchor.constraint(equalTo: drawer.trailingAnchor, constant: -9),
            list.table.bottomAnchor.constraint(equalTo: drawer.bottomAnchor, constant: -8)
        ])
        list.activate = { row, _ in
            guard sb_sidebar_requested() != 0 else { return }
            sb_panel_activity()
            row.action?(row.argument, 0)
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let viewport = view.window?.bounds.width ?? view.bounds.width
        let scale = ReferenceAppearance.pointsPerUnit(width: viewport)
        let width = min(400 * scale, view.safeAreaLayoutGuide.layoutFrame.width * 0.4)
        if width > 0, self.width?.constant != width { self.width?.constant = width }
        if abs(scale - unit) > 0.005 {
            unit = scale
            list.pointScale = scale
            heading.font = ReferenceAppearance.font(25 * scale, weight: 800, textStyle: .headline)
            refreshAt = 0
        }
        drawer.layer.shadowPath = UIBezierPath(roundedRect: drawer.bounds, cornerRadius: 22).cgPath
    }

    override func accessibilityPerformEscape() -> Bool {
        sb_panel_navigate(Int32(SB_NAV_SIDEBAR), 0)
        return true
    }

    func refresh(opened: Bool) {
        let now = CACurrentMediaTime()
        guard opened || (now >= refreshAt && !list.table.isTracking && !list.table.isDecelerating) else { return }
        refreshAt = now + 0.5
        view.semanticContentAttribute = i18n_rtl() != 0 ? .forceRightToLeft : .forceLeftToRight
        let model = PanelSnapshot()
        sb_sidebar_snapshot(PanelSnapshot.emit, Unmanaged.passUnretained(model).toOpaque())
        list.show(model.sections, preserveScroll: !opened)
        guard opened else { return }
        list.table.setContentOffset(.zero, animated: false)
        if !UIAccessibility.isReduceMotionEnabled {
            view.layoutIfNeeded()
            let sign: CGFloat = view.effectiveUserInterfaceLayoutDirection == .rightToLeft ? 1 : -1
            drawer.transform = CGAffineTransform(translationX: sign * (drawer.bounds.width + 10), y: 0)
            shade.alpha = 0
            UIView.animate(withDuration: 0.24, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                self.drawer.transform = .identity
                self.shade.alpha = 1
            }
        }
        UIAccessibility.post(notification: .screenChanged, argument: close)
    }
}

@MainActor @_cdecl("sb_native_sidebar_create")
func createNativeSidebar() -> UnsafeMutableRawPointer {
    Unmanaged.passRetained(SidebarViewController()).toOpaque()
}

@MainActor @_cdecl("sb_native_sidebar_update")
func updateNativeSidebar(_ address: UnsafeMutableRawPointer, _ opened: Int32) {
    Unmanaged<SidebarViewController>.fromOpaque(address).takeUnretainedValue().refresh(opened: opened != 0)
}
