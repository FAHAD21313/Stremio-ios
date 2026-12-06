import UIKit

private func libraryText(_ key: String) -> String { String(cString: T(key)) }

private final class PosterGridLayout: UICollectionViewFlowLayout {
    override var flipsHorizontallyInOppositeLayoutDirection: Bool { true }

    override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool {
        collectionView?.bounds.width != newBounds.width || super.shouldInvalidateLayout(forBoundsChange: newBounds)
    }
}

@MainActor
private final class LibraryViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    private let titleLabel = UILabel()
    private let filterButton = UIButton(type: .system)
    private let sortButton = UIButton(type: .system)
    private let emptyLabel = UILabel()
    private let grid = UICollectionView(frame: .zero, collectionViewLayout: PosterGridLayout())
    private let artwork = PosterArtwork()
    private var state = SBLibraryState()
    private var loaded = false
    private var needsArtworkRefresh = false
    private var accent: UInt32 = 0
    private var rtl = false
    private var refreshBadgesAt: CFTimeInterval = 0
    private var posterURL = [CChar](repeating: 0, count: 1200)
    private var backdropURL = [CChar](repeating: 0, count: 1200)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = NativeStyle.page
        view.overrideUserInterfaceStyle = .dark
        view.layoutMargins = UIEdgeInsets(top: 10, left: 16, bottom: 0, right: 16)

        titleLabel.text = libraryText("Library")
        titleLabel.font = .preferredFont(forTextStyle: .largeTitle)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.numberOfLines = 0
        titleLabel.accessibilityTraits.insert(.header)

        for button in [filterButton, sortButton] {
            button.configuration = .tinted()
            button.showsMenuAsPrimaryAction = true
            button.configuration?.titleLineBreakMode = .byTruncatingTail
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        }
        sortButton.accessibilityLabel = libraryText("Order")
        sortButton.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let controls = UIStackView(arrangedSubviews: [filterButton, sortButton])
        controls.spacing = NativeStyle.spacing
        let header = UIStackView(arrangedSubviews: [titleLabel, controls])
        header.axis = .vertical
        header.spacing = NativeStyle.spacing

        emptyLabel.font = .preferredFont(forTextStyle: .body)
        emptyLabel.adjustsFontForContentSizeCategory = true
        emptyLabel.numberOfLines = 0
        emptyLabel.textAlignment = .center
        emptyLabel.textColor = .secondaryLabel

        grid.backgroundColor = NativeStyle.page
        grid.alwaysBounceVertical = true
        grid.contentInsetAdjustmentBehavior = .never
        grid.allowsFocus = true
        grid.dataSource = self
        grid.delegate = self
        grid.register(PosterCell.self, forCellWithReuseIdentifier: PosterCell.identifier)

        for child in [header, grid, emptyLabel] as [UIView] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        let margins = view.layoutMarginsGuide
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: margins.topAnchor),
            header.leadingAnchor.constraint(equalTo: margins.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: margins.trailingAnchor),
            grid.topAnchor.constraint(equalTo: header.bottomAnchor, constant: NativeStyle.spacing),
            grid.leadingAnchor.constraint(equalTo: margins.leadingAnchor),
            grid.trailingAnchor.constraint(equalTo: margins.trailingAnchor),
            grid.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: grid.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(equalTo: margins.leadingAnchor),
            emptyLabel.trailingAnchor.constraint(equalTo: margins.trailingAnchor)
        ])
        let swipe = UIPanGestureRecognizer(target: self, action: #selector(swipe(_:)))
        swipe.delegate = self
        grid.addGestureRecognizer(swipe)
        grid.panGestureRecognizer.require(toFail: swipe)
        grid.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(hold(_:))))
        let rightClick = UITapGestureRecognizer(target: self, action: #selector(openCardActions(_:)))
        rightClick.buttonMaskRequired = .secondary
        grid.addGestureRecognizer(rightClick)
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        grid.collectionViewLayout.invalidateLayout()
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        artwork.clear()
    }

    func refresh() {
        let next = sb_library_state()
        let nextAccent = sb_library_accent()
        let nextRTL = i18n_rtl() != 0
        if !loaded || needsArtworkRefresh || next.revision != state.revision || next.signed_in != state.signed_in ||
            nextAccent != accent || nextRTL != rtl {
            let filterChanged = next.filter != state.filter
            state = next
            accent = nextAccent
            rtl = nextRTL
            loaded = true
            needsArtworkRefresh = false
            refreshHeader()
            grid.reloadData()
            if filterChanged { scrollToTop(animated: false) }
        } else if CACurrentMediaTime() >= refreshBadgesAt {
            refreshBadgesAt = CACurrentMediaTime() + 1
            for item in grid.indexPathsForVisibleItems {
                if let cell = grid.cellForItem(at: item) as? PosterCell, let card = readCard(at: item) {
                    cell.updateBadges(card, accent: view.tintColor)
                }
            }
        }
    }

    private func refreshHeader() {
        view.tintColor = NativeStyle.color(accent)
        view.semanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
        let sections = (0..<sb_library_filter_count()).map { index -> UIAction in
            var count: Int32 = 0
            let name = String(cString: sb_library_filter_label(index, &count))
            let label = "\(name) · \(count)"
            if index == state.filter {
                filterButton.configuration?.title = label
            }
            return UIAction(title: label, state: index == state.filter ? .on : .off) { _ in sb_library_filter(index) }
        }
        filterButton.menu = UIMenu(children: sections)
        let orders = (0..<Int32(4)).map { index -> UIAction in
            let name = String(cString: sb_library_sort_label(index))
            if index == state.sort {
                sortButton.configuration?.title = name
                sortButton.accessibilityValue = name
            }
            return UIAction(title: name, state: index == state.sort ? .on : .off) { _ in sb_library_sort(index) }
        }
        sortButton.menu = UIMenu(children: orders)
        emptyLabel.text = String(cString: sb_library_empty())
        emptyLabel.isHidden = state.count != 0
    }

    func scrollToTop(animated: Bool = true) {
        grid.setContentOffset(.zero, animated: animated && !UIAccessibility.isReduceMotionEnabled)
    }

    func pauseArtwork() {
        artwork.cancelPending()
        needsArtworkRefresh = true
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

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        Int(state.count)
    }

    private func readCard(at indexPath: IndexPath) -> SBLibraryCard? {
        var card = SBLibraryCard()
        let capacity = posterURL.count
        guard sb_library_card(state.revision, Int32(indexPath.item), &card, &posterURL, &backdropURL, capacity) != 0 else { return nil }
        return card
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: PosterCell.identifier, for: indexPath) as! PosterCell
        guard let card = readCard(at: indexPath) else { return cell }
        cell.configure(title: String(cString: card.title), card: card, accent: view.tintColor)
        let size = cellSize(in: collectionView)
        let pixels = min(640, max(96, Int(ceil(size.height * traitCollection.displayScale / 32)) * 32))
        cell.request = artwork.request(poster: String(cString: posterURL), backdrop: String(cString: backdropURL), pixels: pixels) { [weak cell] result in
            cell?.apply(result)
        }
        if card.collection == 0 {
            let revision = state.revision
            cell.accessibilityCustomActions = [UIAccessibilityCustomAction(name: libraryText("Hold to open its menu")) { [weak self, weak cell] _ in
                self?.open(indexPath, revision: revision, menu: true, cell: cell)
                return true
            }]
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didEndDisplaying cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
        (cell as? PosterCell)?.request?.cancel()
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: false)
        open(indexPath, revision: state.revision, menu: false, cell: collectionView.cellForItem(at: indexPath))
    }

    @objc private func hold(_ gesture: UILongPressGestureRecognizer) {
        if gesture.state == .began { openCardActions(gesture) }
    }

    @objc private func openCardActions(_ gesture: UIGestureRecognizer) {
        guard let indexPath = grid.indexPathForItem(at: gesture.location(in: grid)),
              let card = readCard(at: indexPath),
              let cell = grid.cellForItem(at: indexPath) as? PosterCell else { return }
        if card.collection != 0 { cell.acknowledgeHold() }
        open(indexPath, revision: state.revision, menu: true, cell: cell)
    }

    private func open(_ indexPath: IndexPath, revision: UInt32, menu: Bool, cell: UIView?) {
        guard !view.isHidden, let host = parent?.view, host.bounds.width > 0, host.bounds.height > 0 else { return }
        let rect = cell.map { $0.convert($0.bounds, to: host) } ?? .zero
        sb_library_activity()
        sb_library_open(revision, Int32(indexPath.item), menu ? 1 : 0,
                        Float(rect.minX / host.bounds.width), Float(rect.minY / host.bounds.height),
                        Float(rect.width / host.bounds.width), Float(rect.height / host.bounds.height))
    }

    private func cellSize(in collectionView: UICollectionView) -> CGSize {
        let width = collectionView.bounds.width
        let ideal: CGFloat = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? 152 : 108
        let columns = max(1, Int((width + NativeStyle.spacing) / (ideal + NativeStyle.spacing)))
        let side = max(1, floor((width - CGFloat(columns - 1) * NativeStyle.spacing) / CGFloat(columns)))
        return CGSize(width: side, height: floor(side * 1.5))
    }

    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        cellSize(in: collectionView)
    }
}

extension LibraryViewController: UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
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
func scrollLibraryToTop(_ address: UnsafeMutableRawPointer) {
    Unmanaged<LibraryViewController>.fromOpaque(address).takeUnretainedValue().scrollToTop()
}

@MainActor @_cdecl("sb_native_library_pause")
func pauseLibraryArtwork(_ address: UnsafeMutableRawPointer) {
    Unmanaged<LibraryViewController>.fromOpaque(address).takeUnretainedValue().pauseArtwork()
}
