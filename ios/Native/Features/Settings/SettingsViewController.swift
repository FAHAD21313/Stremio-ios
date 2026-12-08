import UIKit

@MainActor
private final class SettingsViewController: UIViewController {
    private let list = PanelList()
    private let preview = SettingsPreview()
    private let palette = SettingsPalette()
    private var previewHeight: NSLayoutConstraint?
    private var previewKind: Int32 = 0
    private var previewURL = [CChar](repeating: 0, count: 1200)
    private let navigation = UIStackView()
    private let titleLabel = UILabel()
    private let notice = UILabel()
    private let gradient = CAGradientLayer()
    private var sidebarButton: UIButton?
    private var backSwipe: UIScreenEdgePanGestureRecognizer?
    private var homeSwipe: UISwipeGestureRecognizer?
    private var page: Int32 = -1
    private var refreshAt: CFTimeInterval = 0
    private var offsets: [Int32: CGFloat] = [:]
    private var storagePath = ""
    private var storageReadAt: CFTimeInterval = 0
    private var storageRequestActive = false
    private var availableBytes: Int64?
    private var volumeBytes: Int64?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.overrideUserInterfaceStyle = .dark
        view.backgroundColor = UIColor(red: 15 / 255, green: 12 / 255, blue: 24 / 255, alpha: 1)
        gradient.colors = [
            UIColor(red: 52 / 255, green: 31 / 255, blue: 93 / 255, alpha: 1).cgColor,
            view.backgroundColor!.cgColor
        ]
        gradient.startPoint = CGPoint(x: 0.85, y: 0)
        gradient.endPoint = CGPoint(x: 0.25, y: 0.8)
        view.layer.insertSublayer(gradient, at: 0)

        let sidebar = panelButton("sidebar.leading", label: panelText("Sidebar")) {
            sb_panel_navigate(Int32(SB_NAV_SIDEBAR), 0)
        }
        sidebarButton = sidebar
        let back = panelButton("chevron.backward", label: panelText("Back")) {
            sb_panel_navigate(Int32(SB_NAV_BACK), 0)
        }
        let cast = panelButton("airplay.video", label: panelText("Cast to TV")) {
            sb_panel_navigate(Int32(SB_NAV_TV), 0)
        }
        titleLabel.font = .preferredFont(forTextStyle: .headline)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textAlignment = .center
        titleLabel.accessibilityTraits = .header
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        navigation.alignment = .center
        navigation.addArrangedSubview(sidebar)
        navigation.addArrangedSubview(back)
        navigation.addArrangedSubview(titleLabel)
        navigation.addArrangedSubview(cast)
        view.tintColor = UIColor(red: 0.77, green: 0.69, blue: 1, alpha: 1)

        let tabs = UIStackView()
        tabs.distribution = .fillEqually
        for (index, tab) in [("house", "Home"), ("books.vertical", "Library"), ("arrow.down.to.line", "Downloads"),
                             ("magnifyingglass", "Search")].enumerated() {
            let button = panelButton(tab.0, label: panelText(tab.1)) {
                sb_panel_navigate(Int32(SB_NAV_TAB), Int32(index))
            }
            var configuration = button.configuration
            configuration?.title = panelText(tab.1)
            configuration?.imagePlacement = .top
            configuration?.imagePadding = 3
            configuration?.titleLineBreakMode = .byTruncatingTail
            configuration?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
                var result = incoming
                result.font = UIFont.preferredFont(forTextStyle: .caption2)
                return result
            }
            button.configuration = configuration
            tabs.addArrangedSubview(button)
        }
        tabs.backgroundColor = UIColor(red: 28 / 255, green: 23 / 255, blue: 45 / 255, alpha: 1)
        tabs.layer.cornerRadius = 18

        notice.numberOfLines = 0
        notice.font = .preferredFont(forTextStyle: .footnote)
        notice.adjustsFontForContentSizeCategory = true
        notice.textAlignment = .center
        notice.backgroundColor = .secondarySystemGroupedBackground
        notice.isUserInteractionEnabled = false
        notice.layer.cornerRadius = 12
        notice.clipsToBounds = true
        notice.isHidden = true

        for child in [navigation, preview, list.table, tabs, notice] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        let safe = view.safeAreaLayoutGuide
        let tableWidth = list.table.widthAnchor.constraint(equalTo: safe.widthAnchor)
        tableWidth.priority = .defaultHigh
        preview.isHidden = true
        let height = preview.heightAnchor.constraint(equalToConstant: 0)
        previewHeight = height
        NSLayoutConstraint.activate([
            height,
            preview.topAnchor.constraint(equalTo: navigation.bottomAnchor, constant: 3),
            preview.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            preview.widthAnchor.constraint(equalTo: list.table.widthAnchor, multiplier: 0.93),
            navigation.topAnchor.constraint(equalTo: safe.topAnchor, constant: 4),
            navigation.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 8),
            navigation.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -8),
            list.table.topAnchor.constraint(equalTo: preview.bottomAnchor, constant: 3),
            list.table.bottomAnchor.constraint(equalTo: tabs.topAnchor, constant: -4),
            list.table.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            list.table.widthAnchor.constraint(lessThanOrEqualToConstant: 640),
            tableWidth,
            tabs.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -4),
            tabs.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            tabs.widthAnchor.constraint(equalTo: list.table.widthAnchor, multiplier: 0.96),
            notice.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            notice.widthAnchor.constraint(equalTo: tabs.widthAnchor, multiplier: 0.93),
            notice.bottomAnchor.constraint(equalTo: tabs.topAnchor, constant: -6),
            notice.heightAnchor.constraint(greaterThanOrEqualToConstant: 38)
        ])
        list.activate = { [weak self] row, cell in self?.open(row, from: cell) }
        list.toggle = { [weak self] row, on in self?.apply(row, value: on ? "true" : "false", toggle: true) }
        list.artworkURLs = { row in
            var url = [CChar](repeating: 0, count: 1200)
            let capacity = url.count
            return (0..<Int32(6)).map { index in
                sb_settings_row_artwork(row.argument, index, &url, capacity) != 0 ? String(cString: url) : ""
            }
        }
        list.move = { [weak self] from, to in
            sb_settings_move(from, to)
            self?.refreshAt = 0
        }
        palette.changed = { [weak self] in self?.refreshAt = 0 }
        let edge = UIScreenEdgePanGestureRecognizer(target: self, action: #selector(goBack(_:)))
        edge.edges = i18n_rtl() != 0 ? .right : .left
        view.addGestureRecognizer(edge)
        backSwipe = edge
        let home = UISwipeGestureRecognizer(target: self, action: #selector(swipeToHome))
        view.addGestureRecognizer(home)
        homeSwipe = home
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradient.frame = view.bounds
        CATransaction.commit()
        let height = previewKind == 0 ? 0 : min(184, view.safeAreaLayoutGuide.layoutFrame.height * 0.29)
        if previewHeight?.constant != height { previewHeight?.constant = height }
        if previewKind == Int32(SB_PREVIEW_APPEARANCE) && palette.frame.width != list.table.bounds.width {
            palette.frame.size = CGSize(width: list.table.bounds.width, height: 294)
            list.table.tableFooterView = palette
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshAt = 0
    }

    func pause() {
        refreshAt = 0
        preview.pause()
        list.pauseArtwork()
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        preview.clearArtworkCache()
        list.clearArtworkCache()
        if view.window == nil { preview.pause() }
    }

    override func accessibilityPerformEscape() -> Bool {
        sb_panel_navigate(Int32(SB_NAV_BACK), 0)
        return true
    }

    @objc private func goBack(_ gesture: UIScreenEdgePanGestureRecognizer) {
        if gesture.state == .ended { sb_panel_navigate(Int32(SB_NAV_BACK), 0) }
    }

    @objc private func swipeToHome() {
        guard page == 0 else { return }
        sb_panel_navigate(Int32(SB_NAV_TAB), 0)
    }

    func update(page next: Int32) {
        let now = CACurrentMediaTime()
        let changed = page != next
        sidebarButton?.isHidden = sb_sidebar_available() == 0
        guard changed || now >= refreshAt else { return }
        // Avoid reconfiguring a live list under a finger. Actions invalidate it explicitly.
        if !changed && (list.table.isTracking || list.table.isDecelerating ||
                       presentedViewController != nil || parent?.presentedViewController != nil) { return }
        refreshAt = now + 0.4
        if changed {
            offsets[page] = list.table.contentOffset.y
            page = next
        }
        let rtl = i18n_rtl() != 0
        view.semanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
        backSwipe?.edges = rtl ? .right : .left
        homeSwipe?.direction = rtl ? .right : .left
        homeSwipe?.isEnabled = page == 0
        titleLabel.text = panelString(sb_settings_title(page))
        let snapshot = PanelSnapshot()
        sb_settings_snapshot(page, PanelSnapshot.emit, Unmanaged.passUnretained(snapshot).toOpaque())
        updateStorage(now, snapshot: snapshot)
        updatePreview()
        let arranging = sb_settings_is_arranging() != 0
        if list.table.isEditing != arranging { list.table.setEditing(arranging, animated: false) }
        list.show(snapshot.sections, preserveScroll: !changed)
        if changed {
            list.table.layoutIfNeeded()
            list.table.contentOffset.y = offsets[page] ?? -list.table.adjustedContentInset.top
            UIAccessibility.post(notification: .screenChanged, argument: titleLabel)
        }

        if arranging { list.refreshArtwork() }
        let highlight = Int(sb_settings_highlight_row())
        if highlight >= 0 { list.highlightReorderRow(highlight) }
        let message = panelString(sb_settings_notice())
        if notice.text != message {
            notice.text = message
            notice.isHidden = message.isEmpty
            if !message.isEmpty { UIAccessibility.post(notification: .announcement, argument: message) }
        }
    }

    private func updatePreview() {
        var model = SBSettingsPreview()
        let capacity = previewURL.count
        let kind = sb_settings_preview(&model, &previewURL, capacity)
        if previewKind != kind {
            previewKind = kind
            preview.isHidden = kind == 0
            if kind == 0 { preview.pause() }
            if kind == Int32(SB_PREVIEW_APPEARANCE) {
                palette.frame.size = CGSize(width: list.table.bounds.width, height: 294)
                list.table.tableFooterView = palette
            } else { list.table.tableFooterView = nil }
            view.setNeedsLayout()
        }
        if kind != 0 { preview.update(kind: kind, model: model, art: String(cString: previewURL)) }
        if kind == Int32(SB_PREVIEW_APPEARANCE) { palette.refresh() }
    }

    private func updateStorage(_ now: CFTimeInterval, snapshot: PanelSnapshot) {
        let path = panelString(sb_settings_storage_path())
        guard !path.isEmpty else { return }
        if storagePath != path {
            storagePath = path
            storageReadAt = 0
            availableBytes = nil
            volumeBytes = nil
        }
        if now >= storageReadAt && !storageRequestActive {
            storageReadAt = now + 3
            storageRequestActive = true
            DispatchQueue.global(qos: .utility).async { [weak self] in
                let location = URL(fileURLWithPath: path, isDirectory: true)
                let values = try? location.resourceValues(forKeys: [.volumeAvailableCapacityKey, .volumeTotalCapacityKey])
                let free = (values?.volumeAvailableCapacity).map { Int64($0) }
                let total = (values?.volumeTotalCapacity).map { Int64($0) }
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.storageRequestActive = false
                    if self.storagePath == path {
                        self.availableBytes = free
                        self.volumeBytes = total
                    }
                    self.refreshAt = 0
                }
            }
        }
        let downloadBytes = sb_settings_download_bytes()
        let downloaded = ByteCountFormatter.string(fromByteCount: downloadBytes, countStyle: .file)
        let free = availableBytes.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) }
        var details = free.map { "\($0) \(panelText("free"))" } ?? ""
        if let availableBytes, let volumeBytes, volumeBytes > 0 {
            let other = ByteCountFormatter.string(fromByteCount: max(0, volumeBytes - availableBytes - downloadBytes), countStyle: .file)
            details += " · \(panelText("Other")) \(other)"
        }
        snapshot.sections.insert(PanelSection(rows: [PanelRow(title: "\(downloaded) \(panelText("of downloads"))",
                                                            detail: details, symbol: "internaldrive")]), at: 0)
    }

    private func open(_ row: PanelRow, from cell: UIView) {
        sb_panel_activity()
        guard !row.options.isEmpty else {
            row.action?(row.argument, 0)
            refreshAt = 0
            return
        }
        let options = UIAlertController(title: row.title, message: nil, preferredStyle: .actionSheet)
        for (index, option) in row.options.enumerated() {
            let title = index == Int(row.argument) ? "✓  \(option.title)" : option.title
            options.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                self?.apply(row, value: option.value, toggle: false)
            })
        }
        options.addAction(UIAlertAction(title: panelText("Cancel"), style: .cancel))
        options.popoverPresentationController?.sourceView = cell
        options.popoverPresentationController?.sourceRect = cell.bounds
        present(options, animated: true)
    }

    private func apply(_ row: PanelRow, value: String, toggle: Bool) {
        guard page == sb_settings_page() else { return }
        sb_panel_activity()
        if row.key.isEmpty { row.action?(row.argument, 0) }
        else { sb_settings_write(row.key, value, toggle ? 1 : 0) }
        refreshAt = 0
    }
}

@MainActor @_cdecl("sb_native_settings_create")
func createNativeSettings() -> UnsafeMutableRawPointer {
    Unmanaged.passRetained(SettingsViewController()).toOpaque()
}

@MainActor @_cdecl("sb_native_settings_update")
func updateNativeSettings(_ address: UnsafeMutableRawPointer, _ page: Int32) {
    Unmanaged<SettingsViewController>.fromOpaque(address).takeUnretainedValue().update(page: page)
}

@MainActor @_cdecl("sb_native_settings_pause")
func pauseNativeSettings(_ address: UnsafeMutableRawPointer) {
    Unmanaged<SettingsViewController>.fromOpaque(address).takeUnretainedValue().pause()
}
