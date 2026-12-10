import UIKit

@MainActor
private final class SettingsViewController: UIViewController {
    private let list = PanelList(.settings)
    private let preview = SettingsPreview()
    private let palette = SettingsPalette()
    private var previewHeight: NSLayoutConstraint?
    private var previewTop: NSLayoutConstraint?
    private var previewKind: Int32 = 0
    private var previewURL = [CChar](repeating: 0, count: 1200)
    private let chrome = NativePageChrome()
    private let titleLabel = UILabel()
    private let titlePlate = ReferenceGlass.control()
    private let titleSpacer = UIView()
    private var columnMaximum: NSLayoutConstraint?
    private var columnGutter: NSLayoutConstraint?
    private var unit: CGFloat = 0.57
    private var titleSizeCategory: UIContentSizeCategory?
    private let notice = UILabel()
    private let glow = CAGradientLayer()
    private let cornerGlow = CAGradientLayer()
    private var accent: UInt32?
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
        view.backgroundColor = ReferenceAppearance.page
        for layer in [glow, cornerGlow] {
            layer.type = .radial
            view.layer.insertSublayer(layer, at: 0)
        }
        glow.startPoint = CGPoint(x: 0.72, y: 0.44)
        glow.endPoint = CGPoint(x: 1.35, y: 1.07)
        cornerGlow.startPoint = CGPoint(x: 0.28, y: 0.84)
        cornerGlow.endPoint = CGPoint(x: 0.88, y: 1.28)
        updateAccent()

        titleLabel.textColor = ReferenceAppearance.text
        titleLabel.textAlignment = .center
        titleLabel.font = ReferenceAppearance.font(56 * unit, weight: 900, textStyle: .largeTitle)
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.62
        titleLabel.accessibilityTraits = .header
        titleLabel.isUserInteractionEnabled = false
        titlePlate.alpha = 0
        chrome.title.isHidden = true

        let navigation = chrome.header
        let tabs = chrome.tabs

        notice.numberOfLines = 0
        notice.font = .preferredFont(forTextStyle: .footnote)
        notice.adjustsFontForContentSizeCategory = true
        notice.textAlignment = .center
        notice.backgroundColor = .secondarySystemGroupedBackground
        notice.isUserInteractionEnabled = false
        notice.layer.cornerRadius = 12
        notice.clipsToBounds = true
        notice.isHidden = true

        for child in [preview, list.table, titlePlate, titleLabel, navigation, tabs, notice] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        let safe = view.safeAreaLayoutGuide
        let tableWidth = list.table.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -32)
        tableWidth.priority = .defaultHigh
        columnGutter = tableWidth
        let maximum = list.table.widthAnchor.constraint(lessThanOrEqualToConstant: 600)
        columnMaximum = maximum
        preview.isHidden = true
        let height = preview.heightAnchor.constraint(equalToConstant: 0)
        previewHeight = height
        let previewOffset = preview.topAnchor.constraint(equalTo: navigation.bottomAnchor, constant: 3)
        previewTop = previewOffset
        NSLayoutConstraint.activate([
            height,
            previewOffset,
            preview.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            preview.widthAnchor.constraint(equalTo: list.table.widthAnchor, multiplier: 0.93),
            navigation.topAnchor.constraint(equalTo: safe.topAnchor, constant: 4),
            navigation.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 8),
            navigation.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -8),
            list.table.topAnchor.constraint(equalTo: preview.bottomAnchor, constant: 3),
            list.table.bottomAnchor.constraint(equalTo: tabs.topAnchor, constant: -4),
            list.table.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            maximum,
            titleLabel.topAnchor.constraint(equalTo: navigation.bottomAnchor, constant: 20),
            titleLabel.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            titleLabel.widthAnchor.constraint(lessThanOrEqualTo: safe.widthAnchor, constant: -36),
            titlePlate.centerXAnchor.constraint(equalTo: titleLabel.centerXAnchor),
            titlePlate.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            titlePlate.widthAnchor.constraint(equalTo: titleLabel.widthAnchor, constant: 26),
            titlePlate.heightAnchor.constraint(equalTo: titleLabel.heightAnchor, constant: 12),
            tableWidth,
            tabs.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -4),
            tabs.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            tabs.widthAnchor.constraint(equalTo: list.table.widthAnchor, multiplier: 0.96),
            notice.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            notice.widthAnchor.constraint(equalTo: tabs.widthAnchor, multiplier: 0.93),
            notice.bottomAnchor.constraint(equalTo: tabs.topAnchor, constant: -6),
            notice.heightAnchor.constraint(greaterThanOrEqualToConstant: 38)
        ])
        list.didScroll = { [weak self] offset in self?.layoutTitle(offset: offset) }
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
        glow.frame = view.bounds
        cornerGlow.frame = view.bounds
        CATransaction.commit()
        let scale = ReferenceAppearance.pointsPerUnit(width: view.window?.bounds.width ?? view.bounds.width)
        if abs(scale - unit) > 0.005 || titleSizeCategory != traitCollection.preferredContentSizeCategory {
            unit = scale
            titleSizeCategory = traitCollection.preferredContentSizeCategory
            list.pointScale = scale
            columnMaximum?.constant = 1044 * scale
            columnGutter?.constant = -56 * scale
            titleLabel.font = ReferenceAppearance.font(56 * scale, weight: 900, textStyle: .largeTitle)
            refreshAt = 0
        }
        let spacerHeight = previewKind == 0 ? max(63, 150 * unit - 6) : 0
        if titleSpacer.frame.height != spacerHeight || titleSpacer.frame.width != list.table.bounds.width {
            titleSpacer.frame.size = CGSize(width: list.table.bounds.width, height: spacerHeight)
            list.table.tableHeaderView = spacerHeight > 0 ? titleSpacer : nil
        }
        let height = previewKind == 0 ? 0 : min(184, view.safeAreaLayoutGuide.layoutFrame.height * 0.29)
        let offset: CGFloat = previewKind == 0 ? 3 : max(72, 145 * unit)
        if previewTop?.constant != offset { previewTop?.constant = offset }
        if previewHeight?.constant != height { previewHeight?.constant = height }
        if previewKind == Int32(SB_PREVIEW_APPEARANCE) && palette.frame.width != list.table.bounds.width {
            palette.frame.size = CGSize(width: list.table.bounds.width, height: 294)
            list.table.tableFooterView = palette
        }
    }

    private func updateAccent() {
        let color = sb_panel_accent()
        guard accent != color else { return }
        accent = color
        let tint = NativeStyle.color(color)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glow.colors = [tint.withAlphaComponent(0.42).cgColor, tint.withAlphaComponent(0).cgColor]
        cornerGlow.colors = [tint.withAlphaComponent(0.11).cgColor, tint.withAlphaComponent(0).cgColor]
        CATransaction.commit()
        view.tintColor = NativeStyle.color(sb_library_accent())
    }

    private func layoutTitle(offset: CGFloat) {
        let progress = previewKind == 0 ? min(1, offset / (140 * unit)) : 0
        let ease = progress * progress * (3 - 2 * progress)
        let scale = 1 - ease * (1 - 40.0 / 56.0)
        let transform = CGAffineTransform(translationX: 0, y: -ease * 18 * unit).scaledBy(x: scale, y: scale)
        titleLabel.transform = transform
        titlePlate.transform = transform
        titlePlate.alpha = ease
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
        chrome.showSidebar(sb_sidebar_available() != 0)
        chrome.updateDownloadActivity()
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
        chrome.updateLabels()
        updateAccent()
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

        layoutTitle(offset: max(0, list.table.contentOffset.y + list.table.adjustedContentInset.top))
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
        guard page == sb_settings_page(), presentedViewController == nil, parent?.presentedViewController == nil else { return }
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
