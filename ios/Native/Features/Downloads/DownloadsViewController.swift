import UIKit

@MainActor
private final class DownloadsViewController: UIViewController, UICollectionViewDelegate {
    private enum Row: Hashable {
        case item(DownloadID)
        case group(DownloadGroup)
    }

    private enum Section: Hashable { case downloads }

    private let chrome = NativePageChrome(onBack: { if ios_downloads_back() == 0 { sb_downloads_home() } })
    private let tray = NativeCastTray(frame: .zero)
    private let notice = NativePageNotice()
    private let selection = UIStackView()
    private let tools = UIView()
    private let heading = UILabel()
    private let tip = UIStackView()
    private let empty = UILabel()
    private let room = UIButton(type: .system)
    private let selectButton = UIButton(type: .system)
    private let selectAll = UIButton(type: .system)
    private let deleteButton = UIButton(type: .system)
    private let artwork = PosterArtwork()
    private lazy var list = UICollectionView(frame: .zero, collectionViewLayout: makeLayout())
    private var data: UICollectionViewDiffableDataSource<Section, Row>!
    private var entries: [DownloadID: DownloadEntry] = [:]
    private var order: [DownloadID] = []
    private var groups: [DownloadGroup: [DownloadID]] = [:]
    private var expanded: Set<DownloadGroup> = []
    private var picked: Set<DownloadID> = []
    private var selecting = false
    private var castAvailable = false
    private var storagePath = ""
    private var freeSpace: Int64?
    private var storageRequest: Task<Void, Never>?
    private var nextStorageUpdate: CFTimeInterval = 0
    private var nextSnapshot: CFTimeInterval = 0
    private var deleting = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = ReferenceAppearance.page
        view.overrideUserInterfaceStyle = .dark
        chrome.select(2)
        chrome.title.isHidden = true
        heading.text = panelText("Downloads")
        heading.textColor = ReferenceAppearance.text
        heading.textAlignment = .center
        heading.font = ReferenceAppearance.font(33, weight: 900, textStyle: .largeTitle)
        heading.adjustsFontSizeToFitWidth = true
        heading.minimumScaleFactor = 0.65
        heading.accessibilityTraits = .header
        let settings = panelButton("slider.horizontal.3", label: panelText("Downloads")) { sb_downloads_settings() }
        settings.configuration?.image = ReferenceAppearance.icon("ph_sliders", size: 26)
        settings.configuration?.background.backgroundColor = ReferenceAppearance.tint(0xffffff, alpha: 0.055)
        settings.configuration?.background.strokeColor = ReferenceAppearance.tint(0xffffff, alpha: 0.13)
        settings.configuration?.background.strokeWidth = 0.75
        settings.configuration?.cornerStyle = .capsule
        settings.configuration?.baseForegroundColor = ReferenceAppearance.text
        let gotIt = panelButton("checkmark", label: panelText("Got it")) { [weak self] in
            sb_downloads_tip_seen(0)
            self?.updateControls()
        }
        gotIt.setTitle(panelText("Got it"), for: .normal)
        let tipText = UILabel()
        tipText.text = [panelText("Swipe left to delete"), panelText("Hold one to see its stream")].joined(separator: "\n")
        tipText.numberOfLines = 0
        tipText.font = .preferredFont(forTextStyle: .footnote)
        tipText.adjustsFontForContentSizeCategory = true
        tipText.textColor = .secondaryLabel
        tip.axis = .horizontal
        tip.alignment = .center
        tip.spacing = 10
        tip.addArrangedSubview(tipText)
        tip.addArrangedSubview(gotIt)

        room.titleLabel?.font = .preferredFont(forTextStyle: .footnote)
        room.titleLabel?.adjustsFontForContentSizeCategory = true
        room.titleLabel?.numberOfLines = 2
        room.addAction(UIAction { _ in sb_downloads_settings() }, for: .touchUpInside)
        selectButton.setTitle(panelText("Select"), for: .normal)
        selectButton.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.setSelecting(!self.selecting)
        }, for: .touchUpInside)
        for child in [selectButton, heading, settings] {
            child.translatesAutoresizingMaskIntoConstraints = false
            tools.addSubview(child)
        }
        NSLayoutConstraint.activate([
            selectButton.leadingAnchor.constraint(equalTo: tools.leadingAnchor, constant: 8),
            selectButton.centerYAnchor.constraint(equalTo: tools.centerYAnchor),
            settings.trailingAnchor.constraint(equalTo: tools.trailingAnchor, constant: -8),
            settings.centerYAnchor.constraint(equalTo: tools.centerYAnchor),
            heading.centerXAnchor.constraint(equalTo: tools.centerXAnchor),
            heading.centerYAnchor.constraint(equalTo: tools.centerYAnchor),
            heading.leadingAnchor.constraint(greaterThanOrEqualTo: selectButton.trailingAnchor, constant: 6),
            heading.trailingAnchor.constraint(lessThanOrEqualTo: settings.leadingAnchor, constant: -6),
            tools.heightAnchor.constraint(greaterThanOrEqualTo: heading.heightAnchor)
        ])

        selectAll.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.picked = self.picked.count == self.order.count ? [] : Set(self.order)
            self.updateControls()
            self.applyRows(changed: Set(self.data.snapshot().itemIdentifiers))
        }, for: .touchUpInside)
        deleteButton.tintColor = .systemRed
        deleteButton.addAction(UIAction { [weak self] _ in
            guard let self, !self.picked.isEmpty else { return }
            self.remove(Array(self.picked))
            self.setSelecting(false)
        }, for: .touchUpInside)
        selection.distribution = .fillEqually
        selection.addArrangedSubview(selectAll)
        selection.addArrangedSubview(deleteButton)
        selection.isHidden = true

        empty.text = [panelText("Nothing downloaded yet"),
                      panelText("Use Download on a film or an episode: it plays here without a connection.")].joined(separator: "\n\n")
        empty.textAlignment = .center
        empty.numberOfLines = 0
        empty.font = .preferredFont(forTextStyle: .body)
        empty.textColor = .secondaryLabel
        empty.adjustsFontForContentSizeCategory = true
        list.backgroundColor = .clear
        list.contentInsetAdjustmentBehavior = .never
        list.alwaysBounceVertical = true
        list.delegate = self
        list.allowsFocus = true
        list.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(hold(_:))))
        setUpDataSource()

        let roomLine = UIStackView(arrangedSubviews: [room])
        roomLine.axis = .vertical
        roomLine.alignment = .center
        let head = UIStackView(arrangedSubviews: [chrome.header, tools, roomLine, tip])
        head.setCustomSpacing(12, after: chrome.header)
        let footer = UIStackView(arrangedSubviews: [selection, tray, chrome.tabs])
        for stack in [head, footer] {
            stack.axis = .vertical
            stack.spacing = 4
        }
        let safe = view.safeAreaLayoutGuide
        for child in [head, list, empty, footer, notice] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        let listWidth = list.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -16)
        listWidth.priority = .defaultHigh
        let footerWidth = footer.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -24)
        footerWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            head.topAnchor.constraint(equalTo: safe.topAnchor, constant: 4),
            head.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 8),
            head.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -8),
            tools.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            list.topAnchor.constraint(equalTo: head.bottomAnchor, constant: 5),
            list.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -5),
            list.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            list.widthAnchor.constraint(lessThanOrEqualToConstant: 850), listWidth,
            empty.centerXAnchor.constraint(equalTo: list.centerXAnchor),
            empty.centerYAnchor.constraint(equalTo: list.centerYAnchor),
            empty.widthAnchor.constraint(lessThanOrEqualTo: list.widthAnchor, multiplier: 0.85),
            empty.widthAnchor.constraint(lessThanOrEqualToConstant: 430),
            footer.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -4),
            footer.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            footer.widthAnchor.constraint(lessThanOrEqualToConstant: 610), footerWidth,
            selection.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            notice.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -6),
            notice.centerXAnchor.constraint(equalTo: footer.centerXAnchor),
            notice.widthAnchor.constraint(equalTo: footer.widthAnchor, multiplier: 0.93),
            notice.heightAnchor.constraint(greaterThanOrEqualToConstant: 38)
        ])
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        artwork.clear()
        tray.clearArtwork()
    }

    func refresh() {
        loadViewIfNeeded()
        chrome.showSidebar(sb_sidebar_available() != 0)
        chrome.updateDownloadActivity()
        tray.update()
        notice.update()
        guard CACurrentMediaTime() >= nextSnapshot else { return }
        nextSnapshot = CACurrentMediaTime() + 1
        let direction: UISemanticContentAttribute = i18n_rtl() != 0 ? .forceRightToLeft : .forceLeftToRight
        if view.semanticContentAttribute != direction { view.semanticContentAttribute = direction }
        chrome.updateLabels()
        let snapshot = readDownloads()
        let previousEntries = entries
        let wasCastAvailable = castAvailable
        castAvailable = sb_downloads_cast_available() != 0
        var unique: Set<DownloadID> = []
        order = snapshot.map(\.id).filter { unique.insert($0).inserted }
        entries = Dictionary(snapshot.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        groups = [:]
        for id in order {
            if let group = entries[id]?.group { groups[group, default: []].append(id) }
        }
        picked.formIntersection(entries.keys)
        if order.isEmpty { selecting = false }
        updateControls()
        refreshStorage()
        var changes: Set<Row> = []
        for entry in snapshot where previousEntries[entry.id] != entry || castAvailable != wasCastAvailable {
            changes.insert(.item(entry.id))
            if let group = entry.group { changes.insert(.group(group)) }
        }
        applyRows(changed: changes)
    }

    func pause() {
        nextSnapshot = 0
        // Workers already running are bounded and can finish into the cache for the next visit.
    }

    func goBack() -> Bool {
        if let presentedViewController {
            presentedViewController.dismiss(animated: true)
            return true
        }
        guard selecting else { return false }
        setSelecting(false)
        return true
    }

    func scrollTop() {
        list.setContentOffset(.zero, animated: true)
    }

    private func updateControls() {
        let hasRows = !order.isEmpty
        empty.isHidden = hasRows
        tip.isHidden = !hasRows || sb_downloads_tip() == 0
        room.isHidden = !hasRows
        selectButton.isHidden = !hasRows
        selection.isHidden = !selecting
        let text = panelText(selecting ? "Done" : "Select")
        if selectButton.configuration?.title != text {
            let unit = ReferenceAppearance.pointsPerUnit(width: view.window?.bounds.width ?? view.bounds.width)
            selectButton.configuration = ReferenceAppearance.pill(text, selected: selecting, unit: unit)
        }
        selectAll.setTitle(panelText(!order.isEmpty && picked.count == order.count ? "Select none" : "Select all"), for: .normal)
        deleteButton.setTitle(picked.isEmpty ? panelText("Delete") : panelCountedText("Delete {n}", ("n", picked.count)), for: .normal)
        deleteButton.isEnabled = !picked.isEmpty && !deleting
        updateRoom()
    }

    private func refreshStorage() {
        guard !order.isEmpty, CACurrentMediaTime() >= nextStorageUpdate else { return }
        nextStorageUpdate = CACurrentMediaTime() + 3
        let path = panelString(sb_settings_storage_path())
        if storagePath != path {
            storagePath = path
            freeSpace = nil
            storageRequest?.cancel()
            storageRequest = nil
        }
        guard !path.isEmpty, storageRequest == nil else { return }
        storageRequest = Task { [weak self] in
            let bytes = await Task.detached(priority: .utility) {
                let attributes = try? FileManager.default.attributesOfFileSystem(forPath: path)
                return (attributes?[.systemFreeSize] as? NSNumber)?.int64Value
            }.value
            guard !Task.isCancelled, let self else { return }
            self.storageRequest = nil
            self.freeSpace = bytes
            self.updateRoom()
        }
    }

    private func updateRoom() {
        guard !order.isEmpty else { return }
        let bytes = entries.values.reduce(Int64(0)) { $0 + $1.received }
        var parts = [panelCountedText("{n} downloads", ("n", order.count)), DownloadProgress.bytes(bytes)]
        if let freeSpace { parts.append("\(DownloadProgress.bytes(freeSpace)) \(panelText("free"))") }
        let text = parts.joined(separator: " · ")
        if room.configuration?.title != text {
            let unit = ReferenceAppearance.pointsPerUnit(width: view.window?.bounds.width ?? view.bounds.width)
            room.configuration = ReferenceAppearance.pill(text, unit: unit, icon: ReferenceAppearance.icon("ph_down", size: 19))
        }
    }

    private func makeLayout() -> UICollectionViewLayout {
        var config = UICollectionLayoutListConfiguration(appearance: .insetGrouped)
        config.trailingSwipeActionsConfigurationProvider = { [weak self] path in self?.swipe(at: path) }
        return UICollectionViewCompositionalLayout.list(using: config)
    }

    private func setUpDataSource() {
        let registration = UICollectionView.CellRegistration<ArtworkListCell, Row> {
            [weak self] cell, _, row in self?.configure(cell, for: row)
        }
        data = UICollectionViewDiffableDataSource<Section, Row>(collectionView: list) { view, path, row in
            view.dequeueConfiguredReusableCell(using: registration, for: path, item: row)
        }
    }

    private func applyRows(changed: Set<Row> = []) {
        let oldIDs = data.snapshot().itemIdentifiers
        var rows: [Row] = []
        var shown: Set<DownloadGroup> = []
        for id in order {
            if let group = entries[id]?.group, let members = groups[group], members.count > 1 {
                guard shown.insert(group).inserted else { continue }
                rows.append(.group(group))
                if expanded.contains(group) { rows.append(contentsOf: members.map(Row.item)) }
            } else {
                rows.append(.item(id))
            }
        }
        guard rows != oldIDs || !changed.isEmpty else { return }
        var snapshot = NSDiffableDataSourceSnapshot<Section, Row>()
        snapshot.appendSections([.downloads])
        snapshot.appendItems(rows)
        let live = changed.intersection(rows).intersection(oldIDs)
        snapshot.reconfigureItems(Array(live))
        data.apply(snapshot, animatingDifferences: !UIAccessibility.isReduceMotionEnabled)
    }

    private func setSelecting(_ enabled: Bool) {
        selecting = enabled
        picked.removeAll()
        updateControls()
        applyRows(changed: Set(data.snapshot().itemIdentifiers))
    }

    private func members(of row: Row) -> [DownloadID] {
        switch row {
        case let .item(id): return [id]
        case let .group(group): return groups[group] ?? []
        }
    }

    private func pick(_ row: Row) {
        let ids = members(of: row)
        if ids.allSatisfy(picked.contains) { picked.subtract(ids) }
        else { picked.formUnion(ids) }
        var changed: Set<Row> = [row]
        for id in ids {
            changed.insert(.item(id))
            if let group = entries[id]?.group { changed.insert(.group(group)) }
        }
        updateControls()
        applyRows(changed: changed)
    }

    private func toggle(_ group: DownloadGroup) {
        if expanded.remove(group) == nil { expanded.insert(group) }
        applyRows(changed: [.group(group)])
    }

    private func remove(_ ids: [DownloadID]) {
        guard !deleting, !ids.isEmpty else { return }
        deleting = true
        Task { [self] in
            var deleted: Int32 = 0
            for id in ids {
                deleted += sb_download_remove(id.title, id.video)
                // The existing engine owns these mutations. Pace bulk deletes so UIKit can draw between them.
                if ids.count > 1 { try? await Task.sleep(nanoseconds: 12_000_000) }
            }
            deleting = false
            if deleted > 0 { sb_downloads_tip_seen(0) }
            sb_downloads_deleted(deleted)
            nextSnapshot = 0
            if viewIfLoaded?.window != nil { refresh() }
        }
    }

    private func swipe(at path: IndexPath) -> UISwipeActionsConfiguration? {
        guard !selecting, !deleting, let row = data.itemIdentifier(for: path) else { return nil }
        let delete = UIContextualAction(style: .destructive, title: panelText("Delete")) { [weak self] _, _, done in
            guard let self else { done(false); return }
            self.remove(self.members(of: row))
            done(true)
        }
        delete.image = UIImage(systemName: "trash")
        return UISwipeActionsConfiguration(actions: [delete])
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt path: IndexPath) {
        collectionView.deselectItem(at: path, animated: true)
        guard let row = data.itemIdentifier(for: path) else { return }
        if selecting { pick(row); return }
        switch row {
        case let .group(group): toggle(group)
        case let .item(id): perform(id, action: Int32(SB_DL_OPEN))
        }
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { sb_panel_activity() }

    private func perform(_ id: DownloadID, action: Int32) {
        sb_panel_activity()
        sb_download_action(id.title, id.video, action)
        if action == SB_DL_TOGGLE {
            nextSnapshot = 0
            refresh()
        }
    }

    private func configure(_ cell: ArtworkListCell, for row: Row) {
        let ids = members(of: row)
        guard let id = ids.first, let entry = entries[id] else { return }
        var content = UIListContentConfiguration.subtitleCell()
        let unit = ReferenceAppearance.pointsPerUnit(width: view.window?.bounds.width ?? view.bounds.width)
        content.textProperties.font = ReferenceAppearance.font(25 * unit, weight: 700, textStyle: .headline)
        content.textProperties.numberOfLines = 0
        content.secondaryTextProperties.font = ReferenceAppearance.font(20 * unit, weight: 600, textStyle: .footnote)
        content.secondaryTextProperties.color = .secondaryLabel
        content.secondaryTextProperties.numberOfLines = 0
        content.imageProperties.maximumSize = CGSize(width: 48, height: 68)
        content.imageProperties.cornerRadius = 6
        var poster = ""
        var subtitle: [String] = []
        var controls: [UIView] = []
        let progress: DownloadProgress
        switch row {
        case let .group(group):
            let members = ids.compactMap { entries[$0] }
            let finished = members.filter { $0.finished || $0.inPack }.count
            let episodes = members.map(\.episodeNumber)
            let minEpisode = episodes.min() ?? 0
            let maxEpisode = episodes.max() ?? 0
            let count = members.count
            content.text = entry.collection ? entry.groupName : entry.name
            poster = entry.groupPoster
            if entry.collection {
                subtitle.append(panelCountedText("{n} films", ("n", count)))
            } else {
                subtitle.append(entry.groupName)
                subtitle.append(minEpisode > 0 && maxEpisode - minEpisode + 1 == count
                                ? panelCountedText("Episodes {a}–{b}", ("a", minEpisode), ("b", maxEpisode))
                                : panelCountedText("{n} episodes", ("n", count)))
            }
            if finished == count { subtitle.append(panelText("Downloaded")) }
            else if members.contains(where: \.choosing) { subtitle.append(panelText("Finding streams")) }
            else if members.contains(where: \.running) {
                subtitle.append(panelCountedText("Downloading  {a} of {b}", ("a", finished), ("b", count)))
            } else if members.contains(where: \.failed) {
                subtitle.append(panelText("Some have no stream: open to try again"))
            } else {
                subtitle.append(panelText("Paused"))
            }
            progress = DownloadProgress(received: members.reduce(0) { $0 + $1.received },
                                        total: members.reduce(0) { $0 + $1.total },
                                        speed: members.reduce(0) { $0 + $1.speed }, peers: "")
            let opened = expanded.contains(group)
            controls.append(panelButton(opened ? "chevron.down" : "chevron.forward",
                                        label: panelText(opened ? "Close" : "Open")) { [weak self] in
                self?.toggle(group)
            })
        case .item:
            let isChild = entry.group.flatMap { groups[$0]?.count }.map { $0 > 1 } ?? false
            let showEpisode = isChild && !entry.collection && !entry.episode.isEmpty
            content.text = showEpisode ? entry.episode : entry.name
            if !showEpisode && !entry.episode.isEmpty { subtitle.append(entry.episode) }
            if !isChild { poster = entry.poster }
            subtitle.append(entry.status)
            progress = DownloadProgress(received: entry.received, total: entry.total, speed: entry.speed, peers: entry.peers)
            if !selecting {
                if entry.finished && castAvailable {
                    controls.append(actionButton("airplay.video", "Play on TV", for: id, action: Int32(SB_DL_CAST)))
                }
                if entry.canToggle {
                    let icon = entry.failed ? "arrow.clockwise" : entry.running ? "pause.fill" : "arrow.down"
                    let label = entry.failed ? "Try again" : entry.running ? "Pause" : "Resume"
                    controls.append(actionButton(icon, label, for: id, action: Int32(SB_DL_TOGGLE)))
                }
                if entry.canPlay { controls.append(actionButton("play.fill", "Play", for: id, action: Int32(SB_DL_OPEN))) }
                if entry.choosing {
                    let spinner = UIActivityIndicatorView(style: .medium)
                    spinner.startAnimating()
                    controls.append(spinner)
                }
            }
        }
        if let fraction = progress.fraction {
            subtitle.append(fraction.formatted(.percent.precision(.fractionLength(0))))
        }
        let transfer = progress.summary
        if !transfer.isEmpty { subtitle.append(transfer.joined(separator: " · ")) }
        content.secondaryText = subtitle.joined(separator: "\n")
        if !poster.isEmpty {
            content.image = UIImage(systemName: "film")
            content.imageProperties.reservedLayoutSize = CGSize(width: 48, height: 68)
        }
        var background = UIBackgroundConfiguration.clear()
        background.cornerRadius = 22 * unit
        background.backgroundColor = ReferenceAppearance.tint(0xffffff, alpha: 0.038)
        background.backgroundInsets = NSDirectionalEdgeInsets(top: 2, leading: 0, bottom: 2, trailing: 0)
        background.strokeColor = ReferenceAppearance.tint(0xffffff, alpha: 0.08)
        background.strokeWidth = 0.65
        cell.backgroundConfiguration = background
        cell.show(poster, in: content, using: artwork)
        cell.showProgress(progress.fraction)
        var accessories: [UICellAccessory] = []
        let checked = selecting && ids.allSatisfy(picked.contains)
        if selecting {
            let indicator = UIImageView(image: UIImage(systemName: checked ? "checkmark.circle.fill" : "circle"))
            indicator.tintColor = checked ? view.tintColor : .tertiaryLabel
            accessories.append(.customView(configuration: .init(customView: indicator, placement: .leading())))
        }
        if !controls.isEmpty {
            let stack = UIStackView(arrangedSubviews: controls)
            stack.alignment = .center
            accessories.append(.customView(configuration: .init(customView: stack, placement: .trailing())))
        }
        cell.accessories = accessories
        if !selecting, case .item = row {
            let action = UIAccessibilityCustomAction(name: panelText("Details")) { [weak self] _ in
                self?.showDetails(id)
                return self != nil
            }
            cell.accessibilityCustomActions = [action]
        } else {
            cell.accessibilityCustomActions = nil
        }
        if checked { cell.accessibilityTraits.insert(.selected) }
        else { cell.accessibilityTraits.remove(.selected) }
        cell.accessibilityIdentifier = "download-\(id.title)-\(id.video)"
    }

    private func actionButton(_ symbol: String, _ label: String, for id: DownloadID, action: Int32) -> UIButton {
        let button = panelButton(symbol, label: panelText(label)) { [weak self] in self?.perform(id, action: action) }
        let icons = ["play.fill": "p_play", "pause.fill": "p_pause", "arrow.down": "ph_down", "airplay.video": "ph_cast"]
        if let icon = icons[symbol] { button.configuration?.image = ReferenceAppearance.icon(icon, size: 23) }
        let primary = action == Int32(SB_DL_OPEN)
        button.configuration?.cornerStyle = .capsule
        button.configuration?.background.backgroundColor = primary ? ReferenceAppearance.text : ReferenceAppearance.tint(0xffffff, alpha: 0.08)
        button.configuration?.baseForegroundColor = primary ? ReferenceAppearance.page : ReferenceAppearance.text
        return button
    }

    @objc private func hold(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, !selecting,
              let path = list.indexPathForItem(at: gesture.location(in: list)),
              case let .item(id) = data.itemIdentifier(for: path) else { return }
        showDetails(id)
    }

    private func showDetails(_ id: DownloadID) {
        guard let entry = entries[id], presentedViewController == nil else { return }
        sb_panel_activity()
        sb_downloads_tip_seen(1)
        updateControls()
        var info = [CChar](repeating: 0, count: 900)
        var file = [CChar](repeating: 0, count: 600)
        sb_downloads_detail(id.title, id.video, &info, 900, &file, 600)
        let lines = panelString(info).split(separator: "\n", maxSplits: 2, omittingEmptySubsequences: false)
        let metadata = [entry.episode, entry.status, entry.total > 0 ? DownloadProgress.bytes(entry.total) : ""]
            .filter { !$0.isEmpty }.joined(separator: " · ")
        let details = DownloadDetailsViewController(title: entry.name, metadata: metadata, lines: lines.map(String.init),
                                                    file: panelString(file), playOnTV: entry.finished ? { [weak self] in
            self?.dismiss(animated: true) { [weak self] in self?.perform(id, action: Int32(SB_DL_CAST)) }
        } : nil)
        let navigation = UINavigationController(rootViewController: details)
        navigation.modalPresentationStyle = .pageSheet
        navigation.sheetPresentationController?.detents = [.medium(), .large()]
        navigation.sheetPresentationController?.prefersGrabberVisible = true
        present(navigation, animated: true)
    }
}

@_cdecl("sb_native_downloads_create")
@MainActor
func makeDownloads() -> UnsafeMutableRawPointer {
    Unmanaged.passRetained(DownloadsViewController()).toOpaque()
}

@_cdecl("sb_native_downloads_update")
@MainActor
func updateDownloads(_ address: UnsafeMutableRawPointer) {
    Unmanaged<DownloadsViewController>.fromOpaque(address).takeUnretainedValue().refresh()
}

@_cdecl("sb_native_downloads_pause")
@MainActor
func pauseDownloads(_ address: UnsafeMutableRawPointer) {
    Unmanaged<DownloadsViewController>.fromOpaque(address).takeUnretainedValue().pause()
}

@_cdecl("sb_native_downloads_back")
@MainActor
func backFromDownloads(_ address: UnsafeMutableRawPointer) -> Int32 {
    Unmanaged<DownloadsViewController>.fromOpaque(address).takeUnretainedValue().goBack() ? 1 : 0
}

@_cdecl("sb_native_downloads_scroll_top")
@MainActor
func scrollDownloadsToTop(_ address: UnsafeMutableRawPointer) {
    Unmanaged<DownloadsViewController>.fromOpaque(address).takeUnretainedValue().scrollTop()
}
