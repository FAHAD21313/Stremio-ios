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
    private let heading = UILabel()
    private let headingPlate = ReferenceGlass.control()
    private let headingOverlay = PageHeaderOverlay()
    private let order = UIButton(type: .system)
    private let compactOrder = UIButton(type: .system)
    private let topOrder = UIButton(type: .system)
    private var titleTop: NSLayoutConstraint?
    private var compactOrderCenter: NSLayoutConstraint?
    private var regularConstraints: [NSLayoutConstraint] = []
    private var compactConstraints: [NSLayoutConstraint] = []
    private var wide = false
    private var unit: CGFloat = 0.57
    private let tray = NativeCastTray(frame: .zero)
    private let notice = NativePageNotice()
    private let empty = ReferenceEmptyState()
    private let emptyHint = UILabel()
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
        view.backgroundColor = ReferenceAppearance.page
        chrome.select(1)
        chrome.title.isHidden = true
        heading.text = panelText("Library")
        heading.textColor = ReferenceAppearance.text
        heading.font = ReferenceAppearance.font(56 * unit, weight: 900, textStyle: .largeTitle)
        heading.textAlignment = .center
        heading.adjustsFontSizeToFitWidth = true
        heading.minimumScaleFactor = 0.62
        heading.accessibilityTraits = .header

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

        for button in [order, compactOrder, topOrder] { button.showsMenuAsPrimaryAction = true }
        chrome.setTrailingAction(topOrder)
        headingPlate.alpha = 0
        compactOrder.alpha = 0
        topOrder.alpha = 0
        headingOverlay.clipsToBounds = true
        empty.isUserInteractionEnabled = false
        emptyHint.font = ReferenceAppearance.font(26 * unit, weight: 500, textStyle: .body)
        emptyHint.adjustsFontForContentSizeCategory = true
        emptyHint.textColor = ReferenceAppearance.secondary
        emptyHint.numberOfLines = 0
        emptyHint.textAlignment = .natural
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
        for child in [grid, empty, emptyHint, headingOverlay, chrome.header, filterScroller, footer, notice] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        for child in [headingPlate, heading, order, compactOrder] {
            child.translatesAutoresizingMaskIntoConstraints = false
            headingOverlay.addSubview(child)
        }
        let titleTop = heading.topAnchor.constraint(equalTo: headingOverlay.topAnchor, constant: 16)
        self.titleTop = titleTop
        let compactCenter = compactOrder.centerXAnchor.constraint(equalTo: headingOverlay.centerXAnchor)
        compactOrderCenter = compactCenter
        let footerWidth = footer.widthAnchor.constraint(equalTo: safeArea.widthAnchor, constant: -24)
        footerWidth.priority = .defaultHigh
        let emptyWidth = empty.widthAnchor.constraint(equalTo: grid.widthAnchor, multiplier: 0.86)
        emptyWidth.priority = .defaultHigh
        regularConstraints = [
            filterScroller.topAnchor.constraint(equalTo: chrome.header.bottomAnchor, constant: 7),
            grid.topAnchor.constraint(equalTo: filterScroller.bottomAnchor),
            grid.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -4)
        ]
        compactConstraints = [
            filterScroller.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -6),
            grid.topAnchor.constraint(equalTo: chrome.header.bottomAnchor),
            grid.bottomAnchor.constraint(equalTo: filterScroller.topAnchor, constant: -5)
        ]
        NSLayoutConstraint.activate(compactConstraints)
        NSLayoutConstraint.activate([
            chrome.header.topAnchor.constraint(equalTo: safeArea.topAnchor, constant: 4),
            chrome.header.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor, constant: 8),
            chrome.header.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor, constant: -8),
            filterScroller.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor),
            filterScroller.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor),
            headingOverlay.topAnchor.constraint(equalTo: grid.topAnchor),
            headingOverlay.leadingAnchor.constraint(equalTo: grid.leadingAnchor),
            headingOverlay.trailingAnchor.constraint(equalTo: grid.trailingAnchor),
            headingOverlay.bottomAnchor.constraint(equalTo: order.bottomAnchor, constant: 8),
            titleTop,
            heading.centerXAnchor.constraint(equalTo: headingOverlay.centerXAnchor),
            heading.widthAnchor.constraint(lessThanOrEqualTo: headingOverlay.widthAnchor, constant: -32),
            headingPlate.centerXAnchor.constraint(equalTo: heading.centerXAnchor),
            headingPlate.centerYAnchor.constraint(equalTo: heading.centerYAnchor),
            headingPlate.widthAnchor.constraint(equalTo: heading.widthAnchor, constant: 24),
            headingPlate.heightAnchor.constraint(equalTo: heading.heightAnchor, constant: 12),
            order.topAnchor.constraint(equalTo: heading.bottomAnchor, constant: 1),
            order.centerXAnchor.constraint(equalTo: headingOverlay.centerXAnchor),
            order.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            compactCenter,
            compactOrder.centerYAnchor.constraint(equalTo: heading.centerYAnchor),
            compactOrder.widthAnchor.constraint(equalToConstant: 44),
            compactOrder.heightAnchor.constraint(equalTo: compactOrder.widthAnchor),
            grid.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor),
            grid.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor),
            empty.medallionCenterY.constraint(equalTo: grid.centerYAnchor, constant: -16),
            empty.centerXAnchor.constraint(equalTo: grid.centerXAnchor),
            empty.widthAnchor.constraint(lessThanOrEqualToConstant: 490), emptyWidth,
            emptyHint.topAnchor.constraint(equalTo: headingOverlay.bottomAnchor, constant: 10),
            emptyHint.leadingAnchor.constraint(equalTo: grid.leadingAnchor, constant: 16),
            emptyHint.trailingAnchor.constraint(equalTo: grid.trailingAnchor, constant: -16),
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

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let next = ReferenceAppearance.pointsPerUnit(width: view.window?.bounds.width ?? view.bounds.width)
        if abs(next - unit) > 0.005 {
            unit = next
            heading.font = ReferenceAppearance.font(56 * unit, weight: 900, textStyle: .largeTitle)
            emptyHint.font = ReferenceAppearance.font(26 * unit, weight: 500, textStyle: .body)
            empty.resize(unit: unit)
            if loaded { refreshFilters() }
        }
        let inset = headingOverlay.bounds.height
        if inset > 0, abs(grid.contentInset.top - inset) > 0.5 {
            let offset = grid.contentOffset.y + grid.contentInset.top
            grid.contentInset.top = inset
            grid.verticalScrollIndicatorInsets.top = inset
            grid.contentOffset.y = offset - inset
        }
        let direction: CGFloat = rtl ? -1 : 1
        let buttonOffset = direction * max(0, min(headingOverlay.bounds.width / 2 - 25,
                                                   heading.bounds.width * (40.0 / 56.0) / 2 + 32 * unit))
        if compactOrderCenter?.constant != buttonOffset { compactOrderCenter?.constant = buttonOffset }
        layoutHero(scroll: grid.contentOffset.y + grid.adjustedContentInset.top)
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        artwork.clear()
        tray.clearArtwork()
    }

    func refresh() {
        let regular = sb_sidebar_available() != 0
        let widthClassChanged = regular != wide
        if widthClassChanged {
            NSLayoutConstraint.deactivate(wide ? regularConstraints : compactConstraints)
            wide = regular
            titleTop?.constant = wide ? 22 : 16
            NSLayoutConstraint.activate(wide ? regularConstraints : compactConstraints)
        }
        chrome.showSidebar(regular)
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
        let controlsChanged = needsReload || widthClassChanged || next.order != state.order ||
            next.signed_in != state.signed_in || next.total != state.total
        state = next
        if layoutChanged { grid.collectionViewLayout.invalidateLayout() }
        if controlsChanged {
            accent = nextAccent
            rtl = nextRTL
            view.tintColor = NativeStyle.color(accent)
            view.semanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
            heading.text = panelText("Library")
            chrome.updateLabels()
            refreshFilters()
            empty.isHidden = !wide || state.count > 0
            emptyHint.isHidden = wide || state.count > 0
            let signIn = panelText("Sign in to keep your Library and where you stopped, the same as on your TV.")
            if state.signed_in == 0 {
                emptyHint.text = signIn
                empty.configure(icon: "ph_user", title: panelText("Library"), message: signIn, accent: accent, unit: unit)
            } else {
                let noItems = panelText("Your library is empty.")
                emptyHint.text = state.total == 0 ? noItems : panelText("Nothing here yet. Try another filter")
                empty.configure(icon: "ph_lib", title: state.total == 0 ? noItems : panelText("Nothing here yet"),
                                message: state.total == 0 ? nil : panelText("Try another filter"), accent: accent, unit: unit)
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
            chip.configuration = ReferenceAppearance.pill("\(name)  \(count)", selected: selected != 0, unit: unit)
            if selected != 0 { chip.accessibilityTraits.insert(.selected) }
            else { chip.accessibilityTraits.remove(.selected) }
        }
        let count = panelCountedText("{n} titles", ("n", Int(state.total)))
        let sort = panelString(sb_library_order_title(state.order))
        let sortIcon = ReferenceAppearance.icon("lib_sort", size: 30 * unit) ?? UIImage(systemName: "line.3.horizontal.decrease")
        var configuration = ReferenceAppearance.pill("\(count)  ·  \(sort)", unit: unit, icon: sortIcon)
        configuration.background.backgroundColor = UIColor.white.withAlphaComponent(0.055)
        configuration.background.backgroundInsets = NSDirectionalEdgeInsets(top: 3, leading: 0, bottom: 3, trailing: 0)
        order.configuration = configuration
        order.accessibilityLabel = panelText("Order")
        order.accessibilityValue = sort
        let menu = UIMenu(title: panelText("Order"), children: (0..<sb_library_order_count()).map { i in
            UIAction(title: panelString(sb_library_order_title(i)), state: state.order == i ? .on : .off) { _ in
                sb_library_activity()
                sb_library_order_select(i)
            }
        })
        order.menu = menu
        for button in [compactOrder, topOrder] {
            var style = ReferenceAppearance.pill("", unit: unit, icon: sortIcon)
            style.contentInsets = .zero
            style.background.backgroundColor = UIColor.black.withAlphaComponent(0.24)
            style.baseForegroundColor = NativeStyle.color(accent)
            button.configuration = style
            button.menu = menu
            button.accessibilityLabel = panelText("Order")
            button.accessibilityValue = sort
        }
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
        grid.setContentOffset(CGPoint(x: 0, y: -grid.adjustedContentInset.top),
                              animated: animated && !UIAccessibility.isReduceMotionEnabled)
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

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        layoutHero(scroll: scrollView.contentOffset.y + scrollView.adjustedContentInset.top)
    }

    private func layoutHero(scroll position: CGFloat) {
        let offset = max(0, position)
        if wide {
            let opacity = 1 - min(1, offset / (120 * unit))
            heading.alpha = opacity
            order.alpha = opacity
            heading.transform = CGAffineTransform(translationX: 0, y: -offset)
            order.transform = heading.transform
            headingPlate.alpha = 0
            compactOrder.alpha = 0
            topOrder.alpha = min(1, max(0, (offset - 70 * unit) / (90 * unit)))
            return
        }
        let progress = min(1, offset / (140 * unit))
        let eased = progress * progress * (3 - 2 * progress)
        let scale = 1 - eased * (1 - 40.0 / 56.0)
        let direction: CGFloat = rtl ? 1 : -1
        let transform = CGAffineTransform(translationX: direction * 44 * unit * eased, y: -10 * unit * eased)
            .scaledBy(x: scale, y: scale)
        heading.alpha = 1
        heading.transform = transform
        headingPlate.transform = transform
        headingPlate.alpha = eased
        compactOrder.transform = CGAffineTransform(translationX: 0, y: -10 * unit * eased)
        compactOrder.alpha = eased
        order.alpha = 1 - eased
        order.transform = CGAffineTransform(translationX: 0, y: -offset * 0.38)
        topOrder.alpha = 0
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
