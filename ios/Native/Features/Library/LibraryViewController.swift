import UIKit

private final class LibraryGridLayout: UICollectionViewFlowLayout {
    override var flipsHorizontallyInOppositeLayoutDirection: Bool { true }

    override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool {
        collectionView?.bounds.width != newBounds.width || super.shouldInvalidateLayout(forBoundsChange: newBounds)
    }
}

@MainActor
private final class LibraryViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    private let chrome = NativePageChrome(leadingSymbol: "person.crop.circle", leadingLabel: "Settings", onBack: {
        sb_panel_navigate(Int32(SB_NAV_SETTINGS), 0)
    })
    private let filterScroller = UIScrollView()
    private let filters = UIStackView()
    private let order = UIButton(type: .system)
    private let tray = NativeCastTray(frame: .zero)
    private let notice = NativePageNotice()
    private let empty = UILabel()
    private let layout = LibraryGridLayout()
    private lazy var grid = UICollectionView(frame: .zero, collectionViewLayout: layout)
    private let artwork = PosterArtwork()
    private var state = SBLibraryState()
    private var loaded = false
    private var needsArtwork = false
    private var accent: UInt32 = 0
    private var rtl = false
    private var refreshDetailsAt: CFTimeInterval = 0
    private var profiles: [PanelSection] = []
    private var posterURL = [CChar](repeating: 0, count: 1200)
    private var backdropURL = [CChar](repeating: 0, count: 1200)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.overrideUserInterfaceStyle = .dark
        view.backgroundColor = UIColor(red: 15 / 255, green: 12 / 255, blue: 24 / 255, alpha: 1)
        chrome.select(1)

        filters.spacing = 7
        filterScroller.showsHorizontalScrollIndicator = false
        let filterContents = UIView()
        filters.translatesAutoresizingMaskIntoConstraints = false
        filterContents.translatesAutoresizingMaskIntoConstraints = false
        filterContents.addSubview(filters)
        filterScroller.addSubview(filterContents)
        let content = filterScroller.contentLayoutGuide
        let frame = filterScroller.frameLayoutGuide
        NSLayoutConstraint.activate([
            filterContents.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            filterContents.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            filterContents.topAnchor.constraint(equalTo: content.topAnchor),
            filterContents.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            filterContents.widthAnchor.constraint(greaterThanOrEqualTo: frame.widthAnchor),
            filterContents.heightAnchor.constraint(equalTo: frame.heightAnchor),
            filters.leadingAnchor.constraint(greaterThanOrEqualTo: filterContents.leadingAnchor, constant: 12),
            filters.trailingAnchor.constraint(lessThanOrEqualTo: filterContents.trailingAnchor, constant: -12),
            filters.centerXAnchor.constraint(equalTo: filterContents.centerXAnchor),
            filters.topAnchor.constraint(equalTo: filterContents.topAnchor),
            filters.bottomAnchor.constraint(equalTo: filterContents.bottomAnchor)
        ])
        let fitFilters = filterContents.widthAnchor.constraint(equalTo: frame.widthAnchor)
        fitFilters.priority = .defaultLow
        fitFilters.isActive = true

        order.showsMenuAsPrimaryAction = true
        empty.font = .preferredFont(forTextStyle: .body)
        empty.adjustsFontForContentSizeCategory = true
        empty.textColor = .secondaryLabel
        empty.numberOfLines = 0
        empty.textAlignment = .center
        grid.backgroundColor = .clear
        grid.alwaysBounceVertical = true
        grid.contentInsetAdjustmentBehavior = .never
        grid.allowsFocus = true
        grid.dataSource = self
        grid.delegate = self
        grid.register(PosterCell.self, forCellWithReuseIdentifier: PosterCell.identifier)

        let footer = UIStackView(arrangedSubviews: [tray, chrome.tabs])
        footer.axis = .vertical
        footer.spacing = 6
        let safeArea = view.safeAreaLayoutGuide
        for child in [chrome.header, filterScroller, order, grid, empty, footer, notice] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        let footerWidth = footer.widthAnchor.constraint(equalTo: safeArea.widthAnchor, constant: -24)
        footerWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            chrome.header.topAnchor.constraint(equalTo: safeArea.topAnchor, constant: 4),
            chrome.header.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor, constant: 8),
            chrome.header.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor, constant: -8),
            filterScroller.topAnchor.constraint(equalTo: chrome.header.bottomAnchor, constant: 7),
            filterScroller.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor),
            filterScroller.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor),
            order.topAnchor.constraint(equalTo: filterScroller.bottomAnchor, constant: 5),
            order.centerXAnchor.constraint(equalTo: safeArea.centerXAnchor),
            order.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            grid.topAnchor.constraint(equalTo: order.bottomAnchor, constant: 8),
            grid.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor),
            grid.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor),
            grid.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -4),
            empty.centerYAnchor.constraint(equalTo: grid.centerYAnchor),
            empty.centerXAnchor.constraint(equalTo: grid.centerXAnchor),
            empty.widthAnchor.constraint(lessThanOrEqualTo: grid.widthAnchor, multiplier: 0.8),
            empty.widthAnchor.constraint(lessThanOrEqualToConstant: 490),
            footer.bottomAnchor.constraint(equalTo: safeArea.bottomAnchor, constant: -4),
            footer.centerXAnchor.constraint(equalTo: safeArea.centerXAnchor),
            footer.widthAnchor.constraint(lessThanOrEqualToConstant: 610),
            footerWidth,
            notice.centerXAnchor.constraint(equalTo: footer.centerXAnchor),
            notice.widthAnchor.constraint(equalTo: footer.widthAnchor, multiplier: 0.93),
            notice.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -6),
            notice.heightAnchor.constraint(greaterThanOrEqualToConstant: 38)
        ])
        let swipe = UIPanGestureRecognizer(target: self, action: #selector(swipe(_:)))
        swipe.delegate = self
        grid.addGestureRecognizer(swipe)
        grid.panGestureRecognizer.require(toFail: swipe)
        grid.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(hold(_:))))
        let rightClick = UITapGestureRecognizer(target: self, action: #selector(hold(_:)))
        rightClick.buttonMaskRequired = .secondary
        grid.addGestureRecognizer(rightClick)
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        artwork.clear()
        tray.clearArtwork()
    }

    func refresh() {
        chrome.showSidebar(sb_sidebar_available() != 0)
        chrome.updateDownloadActivity()
        tray.update()
        notice.update()
        let next = sb_library_state()
        let nextAccent = sb_library_accent()
        let nextRTL = i18n_rtl() != 0
        let filterChanged = next.filter != state.filter
        let needsReload = !loaded || needsArtwork || next.revision != state.revision || next.count != state.count ||
            nextAccent != accent || nextRTL != rtl
        let layoutChanged = next.columns != state.columns || next.margin != state.margin || next.gap != state.gap
        let controlsChanged = needsReload || next.order != state.order || next.signed_in != state.signed_in
        state = next
        if layoutChanged { grid.collectionViewLayout.invalidateLayout() }
        if controlsChanged {
            accent = nextAccent
            rtl = nextRTL
            view.tintColor = NativeStyle.color(accent)
            view.semanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
            chrome.title.text = panelText("Library")
            chrome.updateLabels()
            refreshFilters()
            empty.isHidden = state.count > 0
            if state.signed_in == 0 {
                empty.text = panelText("Sign in to keep your Library and where you stopped, the same as on your TV.")
            } else {
                empty.text = panelText(state.total == 0 ? "Your library is empty." : "Nothing here yet. Try another filter")
            }
        }
        if needsReload {
            loaded = true
            needsArtwork = false
            grid.reloadData()
            if filterChanged { scrollToTop(animated: false) }
        }
        if CACurrentMediaTime() >= refreshDetailsAt {
            refreshDetailsAt = CACurrentMediaTime() + 1
            refreshProfiles()
            for index in grid.indexPathsForVisibleItems {
                if let cell = grid.cellForItem(at: index) as? PosterCell, let card = readCard(at: index) {
                    cell.updateBadges(card, accent: view.tintColor)
                }
            }
        }
    }

    private func refreshFilters() {
        if filters.arrangedSubviews.isEmpty {
            for i in 0..<sb_library_filter_count() {
                let chip = UIButton(type: .system)
                chip.addAction(UIAction { _ in
                    sb_library_activity()
                    sb_library_filter_select(i)
                }, for: .touchUpInside)
                chip.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
                filters.addArrangedSubview(chip)
            }
        }
        for (i, view) in filters.arrangedSubviews.enumerated() {
            guard let chip = view as? UIButton else { continue }
            var count: Int32 = 0
            var selected: Int32 = 0
            let name = panelString(sb_library_filter_title(Int32(i), &count, &selected))
            var button = selected != 0 ? UIButton.Configuration.filled() : UIButton.Configuration.tinted()
            button.title = "\(name)  \(count)"
            button.cornerStyle = .capsule
            button.baseBackgroundColor = selected != 0 ? .white : NativeStyle.surface
            button.baseForegroundColor = selected != 0 ? .black : .label
            chip.configuration = button
            if selected != 0 { chip.accessibilityTraits.insert(.selected) }
            else { chip.accessibilityTraits.remove(.selected) }
        }
        var configuration = UIButton.Configuration.plain()
        configuration.image = UIImage(systemName: "line.3.horizontal.decrease")
        configuration.imagePadding = 6
        configuration.title = panelString(sb_library_order_title(state.order))
        order.configuration = configuration
        order.accessibilityLabel = panelText("Order")
        order.accessibilityValue = configuration.title
        order.menu = UIMenu(title: panelText("Order"), children: (0..<sb_library_order_count()).map { i in
            UIAction(title: panelString(sb_library_order_title(i)), state: state.order == i ? .on : .off) { _ in
                sb_library_activity()
                sb_library_order_select(i)
            }
        })
    }

    private func refreshProfiles() {
        let snapshot = PanelSnapshot()
        sb_profiles_snapshot(PanelSnapshot.emit, Unmanaged.passUnretained(snapshot).toOpaque())
        guard snapshot.sections != profiles else { return }
        profiles = snapshot.sections
        let choices = profiles.flatMap(\.rows).compactMap { profile -> UIAction? in
            guard let action = profile.action else { return nil }
            let icon = profile.symbol.isEmpty ? nil : UIImage(systemName: profile.symbol)
            return UIAction(title: profile.title, image: icon, state: profile.has(Int32(SB_PANEL_SELECTED)) ? .on : .off) { _ in
                sb_library_activity()
                action(profile.argument, 0)
            }
        }
        chrome.setLeadingMenu(choices.isEmpty ? nil : UIMenu(title: panelText("Profiles"), children: choices))
    }

    func scrollToTop(animated: Bool) {
        grid.setContentOffset(.zero, animated: animated && !UIAccessibility.isReduceMotionEnabled)
    }

    func pauseArtwork() {
        artwork.cancelPending()
        tray.pause()
        refreshDetailsAt = 0
        needsArtwork = true
    }

    @objc private func swipe(_ gesture: UIPanGestureRecognizer) {
        guard gesture.state == .ended else { return }
        let distance = gesture.translation(in: grid).x
        let speed = gesture.velocity(in: grid).x
        guard abs(distance) > grid.bounds.width * 0.28 ||
              (abs(distance) > 22 && abs(speed) > 450 && distance.sign == speed.sign) else { return }
        sb_library_activity()
        let towardLeading = (distance > 0) != rtl
        sb_library_swipe(towardLeading ? -1 : 1)
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { sb_library_activity() }
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { Int(state.count) }

    private func readCard(at index: IndexPath) -> SBLibraryCard? {
        var card = SBLibraryCard()
        let capacity = posterURL.count
        guard sb_library_card(state.revision, Int32(index.item), &card, &posterURL, &backdropURL, capacity) != 0 else { return nil }
        return card
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt index: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: PosterCell.identifier, for: index) as! PosterCell
        guard let card = readCard(at: index) else { return cell }
        cell.configure(title: panelString(card.title), card: card, accent: view.tintColor)
        let size = cellSize(in: collectionView)
        let pixels = min(640, max(96, Int(ceil(size.height * traitCollection.displayScale / 32)) * 32))
        cell.request = artwork.request(poster: String(cString: posterURL), backdrop: String(cString: backdropURL), pixels: pixels) { [weak cell] in
            cell?.apply($0)
        }
        if card.collection == 0 {
            let revision = state.revision
            cell.accessibilityCustomActions = [UIAccessibilityCustomAction(name: panelText("Hold to open its menu")) { [weak self, weak cell] _ in
                self?.open(index, revision: revision, menu: true, cell: cell)
                return true
            }]
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didEndDisplaying cell: UICollectionViewCell, forItemAt index: IndexPath) {
        (cell as? PosterCell)?.request?.cancel()
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt index: IndexPath) {
        collectionView.deselectItem(at: index, animated: false)
        open(index, revision: state.revision, menu: false, cell: collectionView.cellForItem(at: index))
    }

    @objc private func hold(_ gesture: UIGestureRecognizer) {
        guard gesture.state == .began || (gesture is UITapGestureRecognizer && gesture.state == .ended),
              let index = grid.indexPathForItem(at: gesture.location(in: grid)),
              let card = readCard(at: index),
              let cell = grid.cellForItem(at: index) as? PosterCell else { return }
        if card.collection != 0 { cell.acknowledgeHold() }
        open(index, revision: state.revision, menu: true, cell: cell)
    }

    private func open(_ index: IndexPath, revision: UInt32, menu: Bool, cell: UIView?) {
        guard let host = parent?.view, host.bounds.width > 0, host.bounds.height > 0 else { return }
        let rect = cell.map { $0.convert($0.bounds, to: host) } ?? .zero
        sb_library_activity()
        sb_library_open(revision, Int32(index.item), menu ? 1 : 0,
                        Float(rect.minX / host.bounds.width), Float(rect.minY / host.bounds.height),
                        Float(rect.width / host.bounds.width), Float(rect.height / host.bounds.height))
    }

    private func cellSize(in collectionView: UICollectionView) -> CGSize {
        let width = collectionView.bounds.width
        let margin = width * CGFloat(state.margin)
        let gap = width * CGFloat(state.gap)
        let columns = CGFloat(max(state.columns, 1))
        let widthPerColumn = (width - margin * 2 - (columns - 1) * gap) / columns
        let scale = max(1, traitCollection.displayScale)
        let side = max(1, floor(widthPerColumn * scale) / scale)
        return CGSize(width: side, height: side * 1.5)
    }

    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout, sizeForItemAt index: IndexPath) -> CGSize {
        cellSize(in: collectionView)
    }

    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout, insetForSectionAt section: Int) -> UIEdgeInsets {
        let margin = collectionView.bounds.width * CGFloat(state.margin)
        return UIEdgeInsets(top: 0, left: margin, bottom: 15, right: margin)
    }

    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout, minimumLineSpacingForSectionAt section: Int) -> CGFloat {
        collectionView.bounds.width * CGFloat(state.gap)
    }

    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout, minimumInteritemSpacingForSectionAt section: Int) -> CGFloat {
        collectionView.bounds.width * CGFloat(state.gap)
    }
}

extension LibraryViewController: UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard let pan = gesture as? UIPanGestureRecognizer else { return false }
        let velocity = pan.velocity(in: grid)
        return abs(velocity.x) > 1.25 * abs(velocity.y)
    }
}

@MainActor @_cdecl("sb_native_library_create")
func createLibrary() -> UnsafeMutableRawPointer {
    Unmanaged.passRetained(LibraryViewController()).toOpaque()
}

@MainActor @_cdecl("sb_native_library_refresh")
func refreshLibrary(_ address: UnsafeMutableRawPointer) {
    Unmanaged<LibraryViewController>.fromOpaque(address).takeUnretainedValue().refresh()
}

@MainActor @_cdecl("sb_native_library_top")
func scrollLibraryToTop(_ address: UnsafeMutableRawPointer, _ animated: Int32) {
    Unmanaged<LibraryViewController>.fromOpaque(address).takeUnretainedValue().scrollToTop(animated: animated != 0)
}

@MainActor @_cdecl("sb_native_library_pause")
func pauseLibraryArtwork(_ address: UnsafeMutableRawPointer) {
    Unmanaged<LibraryViewController>.fromOpaque(address).takeUnretainedValue().pauseArtwork()
}
