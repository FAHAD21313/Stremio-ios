import UIKit

@MainActor
private final class SidebarViewController: UIViewController {
    private let list = PanelList(sidebar: true)
    private let drawer = UIView()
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

        shade.backgroundColor = UIColor.black.withAlphaComponent(0.42)
        shade.addAction(UIAction { _ in sb_panel_navigate(Int32(SB_NAV_SIDEBAR), 0) }, for: .touchUpInside)
        shade.isAccessibilityElement = false

        drawer.backgroundColor = UIColor(red: 29 / 255, green: 26 / 255, blue: 40 / 255, alpha: 1)
        drawer.layer.cornerRadius = 20
        drawer.layer.cornerCurve = .continuous
        drawer.layer.shadowColor = UIColor.black.cgColor
        drawer.layer.shadowOpacity = 0.4
        drawer.layer.shadowRadius = 16
        drawer.layer.shadowOffset = CGSize(width: 0, height: 5)
        drawer.tintColor = UIColor(red: 0.77, green: 0.69, blue: 1, alpha: 1)

        let title = UILabel()
        title.text = "Stremio Origin"
        title.font = .preferredFont(forTextStyle: .headline)
        title.adjustsFontForContentSizeCategory = true
        title.accessibilityTraits = .header
        let mark = UIImageView(image: UIImage(systemName: "play.circle.fill"))
        mark.tintColor = drawer.tintColor
        mark.contentMode = .scaleAspectFit
        mark.widthAnchor.constraint(equalToConstant: 22).isActive = true
        let header = UIStackView(arrangedSubviews: [close, mark, title])
        header.alignment = .center
        header.spacing = 7

        for child in [shade, drawer] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        for child in [header, list.table] {
            child.translatesAutoresizingMaskIntoConstraints = false
            drawer.addSubview(child)
        }
        let safe = view.safeAreaLayoutGuide
        let width = drawer.widthAnchor.constraint(equalTo: safe.widthAnchor, multiplier: 0.45)
        width.priority = .defaultHigh
        NSLayoutConstraint.activate([
            shade.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            shade.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            shade.topAnchor.constraint(equalTo: view.topAnchor),
            shade.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            drawer.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 8),
            drawer.topAnchor.constraint(equalTo: safe.topAnchor, constant: 8),
            drawer.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -8),
            drawer.widthAnchor.constraint(lessThanOrEqualToConstant: 320),
            width,
            header.leadingAnchor.constraint(equalTo: drawer.leadingAnchor, constant: 6),
            header.trailingAnchor.constraint(equalTo: drawer.trailingAnchor, constant: -12),
            header.topAnchor.constraint(equalTo: drawer.topAnchor, constant: 4),
            list.table.topAnchor.constraint(equalTo: header.bottomAnchor),
            list.table.leadingAnchor.constraint(equalTo: drawer.leadingAnchor),
            list.table.trailingAnchor.constraint(equalTo: drawer.trailingAnchor),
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
        drawer.layer.shadowPath = UIBezierPath(roundedRect: drawer.bounds, cornerRadius: 20).cgPath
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
