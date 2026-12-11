import UIKit

@MainActor
private final class DownloadsViewController: UIViewController, UICollectionViewDelegate, UIGestureRecognizerDelegate {
    private enum Row: Hashable {
        case item(DownloadID)
        case group(DownloadGroup)
    }

    private enum Section: Hashable { case downloads }

    private let chrome = NativePageChrome(onBack: { if ios_downloads_back() == 0 { sb_downloads_home() } })
    private let tray = NativeCastTray(frame: .zero)
    private let notice = NativePageNotice()
    private let selection = UIStackView()
    private let headerOverlay = PageHeaderOverlay()
    private let tools = PageHeaderOverlay()
    private let heading = UILabel()
    private let headingPlate = ReferenceGlass.control()
    private let settings = panelButton("slider.horizontal.3", label: panelText("Downloads")) { sb_downloads_settings() }
    private let topSettings = panelButton("slider.horizontal.3", label: panelText("Downloads")) { sb_downloads_settings() }
    private let tip = UIStackView()
    private let empty = ReferenceEmptyState()
    private let room = UIButton(type: .system)
    private let roomLine = UIStackView()
    private let selectButton = UIButton(type: .system)
    private let selectAll = UIButton(type: .system)
    private let deleteButton = UIButton(type: .system)
    private let artwork = PosterArtwork()
    private lazy var listLayout = makeLayout()
    private let columnsLayout = DownloadColumnsLayout()
    private lazy var list = UICollectionView(frame: .zero, collectionViewLayout: listLayout)
    private lazy var columnSwipe = UIPanGestureRecognizer(target: self, action: #selector(swipeColumn(_:)))
    private var widthLimit: NSLayoutConstraint?
    private var cardLengths: [Int] = []
    private var swipedRow: Row?
    private weak var swipedCell: DownloadCardCell?
    private var swipePassedThreshold = false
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
    private var wide = false
    private var unit: CGFloat = 0.57
    private var accent: UInt32?
    private var emptyCenter: NSLayoutConstraint?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = ReferenceAppearance.page
        view.overrideUserInterfaceStyle = .dark
        chrome.select(2)
        chrome.title.isHidden = true
        chrome.setTrailingAction(topSettings)
        topSettings.alpha = 0
        headingPlate.alpha = 0
        headerOverlay.clipsToBounds = true
        heading.text = panelText("Downloads")
        heading.textColor = ReferenceAppearance.text
        heading.textAlignment = .center
        heading.font = ReferenceAppearance.font(56 * unit, weight: 900, textStyle: .largeTitle)
        heading.adjustsFontSizeToFitWidth = true
        heading.minimumScaleFactor = 0.65
        heading.accessibilityTraits = .header
        for button in [settings, topSettings] {
            button.configuration = ReferenceAppearance.pill("", unit: unit,
                                                            icon: ReferenceAppearance.icon("ph_sliders", size: 40 * unit))
            button.configuration?.contentInsets = .zero
        }
        settings.widthAnchor.constraint(equalTo: settings.heightAnchor).isActive = true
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
        for child in [headingPlate, selectButton, heading, settings] {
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
            headingPlate.centerXAnchor.constraint(equalTo: heading.centerXAnchor),
            headingPlate.centerYAnchor.constraint(equalTo: heading.centerYAnchor),
            headingPlate.widthAnchor.constraint(equalTo: heading.widthAnchor, constant: 24),
            headingPlate.heightAnchor.constraint(equalTo: heading.heightAnchor, constant: 12),
            tools.heightAnchor.constraint(greaterThanOrEqualTo: heading.heightAnchor, constant: 12),
            tools.heightAnchor.constraint(greaterThanOrEqualTo: settings.heightAnchor),
            tools.heightAnchor.constraint(greaterThanOrEqualTo: selectButton.heightAnchor)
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
        selection.distribution = .equalSpacing
        selection.alignment = .center
        selection.isLayoutMarginsRelativeArrangement = true
        selection.directionalLayoutMargins = .init(top: 5, leading: 12, bottom: 5, trailing: 7)
        selection.backgroundColor = NativeStyle.color(0x1e1c26).withAlphaComponent(0.97)
        selection.layer.borderColor = UIColor.white.withAlphaComponent(0.1).cgColor
        selection.layer.borderWidth = 0.75
        selection.addArrangedSubview(selectAll)
        selection.addArrangedSubview(deleteButton)
        selection.isHidden = true

        empty.isUserInteractionEnabled = false
        list.backgroundColor = .clear
        list.contentInsetAdjustmentBehavior = .never
        list.alwaysBounceVertical = true
        list.delegate = self
        list.allowsFocus = true
        columnSwipe.delegate = self
        columnSwipe.isEnabled = false
        list.addGestureRecognizer(columnSwipe)
        list.panGestureRecognizer.require(toFail: columnSwipe)
        list.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(hold(_:))))
        setUpDataSource()

        roomLine.axis = .vertical
        roomLine.alignment = .center
        roomLine.addArrangedSubview(room)
        let head = UIStackView(arrangedSubviews: [tools, roomLine, tip])
        head.bringSubviewToFront(tools)
        head.translatesAutoresizingMaskIntoConstraints = false
        headerOverlay.addSubview(head)
        let footer = UIStackView(arrangedSubviews: [selection, tray, chrome.tabs])
        for stack in [head, footer] {
            stack.axis = .vertical
            stack.spacing = 4
        }
        let safe = view.safeAreaLayoutGuide
        for child in [list, empty, headerOverlay, chrome.header, footer, notice] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        let listWidth = list.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -16)
        listWidth.priority = .defaultHigh
        let widthLimit = list.widthAnchor.constraint(lessThanOrEqualToConstant: 850)
        self.widthLimit = widthLimit
        let footerWidth = footer.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -24)
        footerWidth.priority = .defaultHigh
        let emptyCenter = empty.medallionCenterY.constraint(equalTo: list.centerYAnchor)
        self.emptyCenter = emptyCenter
        let idealToolHeight = tools.heightAnchor.constraint(equalToConstant: 44)
        idealToolHeight.priority = .defaultLow
        let emptyWidth = empty.widthAnchor.constraint(equalTo: list.widthAnchor, multiplier: 0.85)
        emptyWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            chrome.header.topAnchor.constraint(equalTo: safe.topAnchor, constant: 4),
            chrome.header.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 8),
            chrome.header.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -8),
            headerOverlay.topAnchor.constraint(equalTo: list.topAnchor),
            headerOverlay.leadingAnchor.constraint(equalTo: chrome.header.leadingAnchor),
            headerOverlay.trailingAnchor.constraint(equalTo: chrome.header.trailingAnchor),
            headerOverlay.bottomAnchor.constraint(equalTo: head.bottomAnchor, constant: 5),
            head.topAnchor.constraint(equalTo: headerOverlay.topAnchor, constant: 12),
            head.leadingAnchor.constraint(equalTo: headerOverlay.leadingAnchor),
            head.trailingAnchor.constraint(equalTo: headerOverlay.trailingAnchor),
            tools.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            idealToolHeight,
            list.topAnchor.constraint(equalTo: chrome.header.bottomAnchor),
            list.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -5),
            list.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            widthLimit, listWidth,
            empty.centerXAnchor.constraint(equalTo: list.centerXAnchor),
            emptyCenter,
            empty.widthAnchor.constraint(lessThanOrEqualToConstant: 430), emptyWidth,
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

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let scale = ReferenceAppearance.pointsPerUnit(width: view.window?.bounds.width ?? view.bounds.width)
        if abs(scale - unit) > 0.005 {
            unit = scale
            heading.font = ReferenceAppearance.font(56 * unit, weight: 900, textStyle: .largeTitle)
            empty.resize(unit: unit)
            for button in [settings, topSettings] {
                button.configuration?.image = ReferenceAppearance.icon("ph_sliders", size: 40 * unit)
            }
        }
        let inset = headerOverlay.bounds.height
        if inset > 0, abs(list.contentInset.top - inset) > 0.5 {
            let offset = list.contentOffset.y + list.contentInset.top
            list.contentInset.top = inset
            list.verticalScrollIndicatorInsets.top = inset
            list.contentOffset.y = offset - inset
        }
        let center = -list.bounds.height * 0.12
        if emptyCenter?.constant != center { emptyCenter?.constant = center }
        selection.layer.cornerRadius = selection.bounds.height / 2
        updateColumnsLayout()
        updateHeader(scroll: list.contentOffset.y + list.adjustedContentInset.top)
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        artwork.clear()
        tray.clearArtwork()
    }

    func refresh() {
        loadViewIfNeeded()
        wide = sb_sidebar_available() != 0
        chrome.showSidebar(wide)
        updateColumnsLayout()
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
        let newAccent = sb_panel_accent()
        if accent != newAccent {
            accent = newAccent
            view.tintColor = NativeStyle.color(newAccent)
            empty.configure(icon: "ph_down", title: panelText("Nothing downloaded yet"),
                            message: panelText("Use Download on a film or an episode: it plays here without a connection."),
                            accent: newAccent, unit: unit)
        }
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
        list.setContentOffset(CGPoint(x: 0, y: -list.adjustedContentInset.top),
                              animated: !UIAccessibility.isReduceMotionEnabled)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        updateHeader(scroll: scrollView.contentOffset.y + scrollView.adjustedContentInset.top)
    }

    private func updateHeader(scroll position: CGFloat) {
        let offset = max(0, position)
        let progress = min(1, offset / (140 * unit))
        let eased = progress * progress * (3 - 2 * progress)
        let translation = CGAffineTransform(translationX: 0, y: -offset)
        tip.transform = translation
        tip.alpha = max(0, 1 - offset / max(1, tip.bounds.height))
        room.transform = translation
        if wide {
            let opacity = 1 - min(1, offset / (120 * unit))
            heading.alpha = opacity
            heading.transform = translation
            settings.alpha = opacity
            settings.transform = translation
            room.alpha = opacity
            headingPlate.alpha = 0
            selectButton.transform = .identity
            topSettings.alpha = min(1, max(0, (offset - 70 * unit) / (90 * unit)))
        } else {
            let lift = CGAffineTransform(translationX: 0, y: -8 * unit * eased)
            let scale = 1 - (1 - 40.0 / 56.0) * eased
            heading.transform = lift.scaledBy(x: scale, y: scale)
            heading.alpha = 1
            settings.transform = lift
            settings.alpha = 1
            selectButton.transform = lift
            headingPlate.transform = heading.transform
            headingPlate.alpha = eased
            room.alpha = 0
            topSettings.alpha = 0
        }
    }

    private func updateControls() {
        let hasRows = !order.isEmpty
        empty.isHidden = hasRows
        tip.isHidden = !hasRows || sb_downloads_tip() == 0
        roomLine.isHidden = !hasRows || !wide
        selectButton.isHidden = !hasRows
        selection.isHidden = !selecting
        let text = panelText(selecting ? "Done" : "Select")
        if selectButton.configuration?.title != text {
            var style = ReferenceAppearance.pill(text, unit: unit)
            style.background.backgroundColor = selecting
                ? ReferenceAppearance.tint(sb_panel_accent(), alpha: 0.36) : UIColor.white.withAlphaComponent(0.055)
            selectButton.configuration = style
        }
        let all = panelText(!order.isEmpty && picked.count == order.count ? "Select none" : "Select all")
        if selectAll.configuration?.title != all {
            var style = ReferenceAppearance.pill(all, unit: unit)
            style.background = .clear()
            selectAll.configuration = style
        }
        let remove = picked.isEmpty ? panelText("Delete") : panelCountedText("Delete {n}", ("n", picked.count))
        let canDelete = !picked.isEmpty && !deleting
        if deleteButton.configuration?.title != remove || deleteButton.isEnabled != canDelete {
            var style = ReferenceAppearance.pill(remove, unit: unit)
            style.background.backgroundColor = canDelete ? NativeStyle.color(0xe53e3e) : UIColor.white.withAlphaComponent(0.08)
            style.background.strokeWidth = 0
            deleteButton.configuration = style
        }
        deleteButton.isEnabled = canDelete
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

    private func updateColumnsLayout() {
        // The reference uses two columns only when each card has at least 550 layout units.
        let minimumWidth: Int32 = 1180
        let columns = wide && sb_panel_layout_width() >= minimumWidth
        columnsLayout.update(unit: unit, contentSizeCategory: traitCollection.preferredContentSizeCategory,
                             lengths: cardLengths)
        guard (list.collectionViewLayout === columnsLayout) != columns else { return }
        swipedCell?.clearSwipe()
        swipedCell = nil
        swipedRow = nil
        columnSwipe.isEnabled = columns
        widthLimit?.isActive = !columns
        list.setCollectionViewLayout(columns ? columnsLayout : listLayout, animated: false)
        if let data {
            var snapshot = data.snapshot()
            snapshot.reconfigureItems(snapshot.itemIdentifiers)
            data.apply(snapshot, animatingDifferences: false)
        }
    }

    private func setUpDataSource() {
        let registration = UICollectionView.CellRegistration<DownloadCardCell, Row> {
            [weak self] cell, _, row in self?.configure(cell, for: row)
        }
        data = UICollectionViewDiffableDataSource<Section, Row>(collectionView: list) { view, path, row in
            view.dequeueConfiguredReusableCell(using: registration, for: path, item: row)
        }
    }

    private func applyRows(changed: Set<Row> = []) {
        let oldIDs = data.snapshot().itemIdentifiers
        var rows: [Row] = []
        var lengths: [Int] = []
        var shown: Set<DownloadGroup> = []
        for id in order {
            let start = rows.count
            if let group = entries[id]?.group, let members = groups[group], members.count > 1 {
                guard shown.insert(group).inserted else { continue }
                rows.append(.group(group))
                if expanded.contains(group) { rows.append(contentsOf: members.map(Row.item)) }
            } else {
                rows.append(.item(id))
            }
            lengths.append(rows.count - start)
        }
        guard rows != oldIDs || !changed.isEmpty else { return }
        var snapshot = NSDiffableDataSourceSnapshot<Section, Row>()
        snapshot.appendSections([.downloads])
        snapshot.appendItems(rows)
        let live = changed.intersection(rows).intersection(oldIDs)
        snapshot.reconfigureItems(Array(live))
        cardLengths = lengths
        columnsLayout.update(unit: unit, contentSizeCategory: traitCollection.preferredContentSizeCategory,
                             lengths: lengths)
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
        delete.image = ReferenceAppearance.icon("ph_trash", size: 22) ?? UIImage(systemName: "trash")
        return UISwipeActionsConfiguration(actions: [delete])
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === columnSwipe, !selecting, !deleting else { return false }
        let speed = columnSwipe.velocity(in: list)
        let rtl = view.effectiveUserInterfaceLayoutDirection == .rightToLeft
        let trailingSwipe = rtl ? speed.x : -speed.x
        return trailingSwipe > abs(speed.y) * 1.25
            && list.indexPathForItem(at: columnSwipe.location(in: list)) != nil
    }

    @objc private func swipeColumn(_ gesture: UIPanGestureRecognizer) {
        let rtl = view.effectiveUserInterfaceLayoutDirection == .rightToLeft
        let direction: CGFloat = rtl ? 1 : -1
        let distance = max(0, gesture.translation(in: list).x * direction)
        switch gesture.state {
        case .began:
            guard let path = list.indexPathForItem(at: gesture.location(in: list)),
                  let cell = list.cellForItem(at: path) as? DownloadCardCell else { return }
            sb_panel_activity()
            swipedRow = data.itemIdentifier(for: path)
            swipedCell = cell
            swipePassedThreshold = false
        case .changed:
            guard let cell = swipedCell, let path = list.indexPath(for: cell),
                  data.itemIdentifier(for: path) == swipedRow else { return }
            let crossed = distance > cell.bounds.width * 0.42
            if crossed != swipePassedThreshold {
                swipePassedThreshold = crossed
                UISelectionFeedbackGenerator().selectionChanged()
            }
            cell.revealDelete(distance: distance, rtl: rtl)
        case .ended, .cancelled, .failed:
            let row = swipedRow
            let cell = swipedCell
            let currentRow = cell.flatMap { list.indexPath(for: $0) }.flatMap { data.itemIdentifier(for: $0) }
            swipedRow = nil
            swipedCell = nil
            let speed = gesture.velocity(in: list).x * direction
            let delete = gesture.state == .ended && currentRow == row && !selecting
                && (swipePassedThreshold || speed > 900)
            if delete, let row {
                cell?.clearSwipe()
                remove(members(of: row))
            } else if UIAccessibility.isReduceMotionEnabled {
                cell?.clearSwipe()
            } else {
                UIView.animate(withDuration: 0.22) { cell?.clearSwipe() }
            }
        default: break
        }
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
        let twoColumns = list.collectionViewLayout === columnsLayout
        let isChild: Bool
        if case .item = row {
            isChild = entry.group.flatMap { groups[$0]?.count }.map { $0 > 1 } ?? false
        } else {
            isChild = false
        }
        content.textProperties.font = ReferenceAppearance.font(25 * unit, weight: 700, textStyle: .headline)
        content.textProperties.numberOfLines = twoColumns ? (isChild ? 1 : 2) : 0
        content.secondaryTextProperties.font = ReferenceAppearance.font(20 * unit, weight: 600, textStyle: .footnote)
        content.secondaryTextProperties.color = .secondaryLabel
        content.secondaryTextProperties.numberOfLines = twoColumns ? (isChild ? 2 : 4) : 0
        let posterSize = CGSize(width: 120 * unit, height: 180 * unit)
        content.imageProperties.maximumSize = posterSize
        content.imageProperties.cornerRadius = 14 * unit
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
        content.secondaryText = subtitle.joined(separator: isChild && twoColumns ? " · " : "\n")
        if !poster.isEmpty {
            content.image = UIImage(systemName: "film")
            content.imageProperties.reservedLayoutSize = posterSize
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
        if !selecting {
            var actions: [UIAccessibilityCustomAction] = []
            if case .item = row {
                actions.append(UIAccessibilityCustomAction(name: panelText("Details")) { [weak self] _ in
                    self?.showDetails(id)
                    return self != nil
                })
            }
            actions.append(UIAccessibilityCustomAction(name: panelText("Delete")) { [weak self] _ in
                guard let self, !self.deleting else { return false }
                self.remove(self.members(of: row))
                return true
            })
            cell.accessibilityCustomActions = actions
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
                                                    file: panelString(file), accent: sb_panel_accent(),
                                                    playOnTV: entry.finished ? { [weak self] in
            self?.dismiss(animated: true) { [weak self] in self?.perform(id, action: Int32(SB_DL_CAST)) }
        } : nil)
        present(details, animated: true)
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
