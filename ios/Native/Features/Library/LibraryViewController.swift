import UIKit

private func libraryText(_ key: String) -> String { String(cString: T(key)) }

private final class LibraryViewport: UIView {
    var controlsHeight: CGFloat = 0

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        // The shared title and order button underneath this transparent area get the touch.
        point.y >= controlsHeight && super.point(inside: point, with: event)
    }
}

private final class PosterGridLayout: UICollectionViewFlowLayout {
    override var flipsHorizontallyInOppositeLayoutDirection: Bool { true }

    override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool {
        collectionView?.bounds.width != newBounds.width || super.shouldInvalidateLayout(forBoundsChange: newBounds)
    }
}

@MainActor
private final class LibraryViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    private let viewport = LibraryViewport()
    private let viewportMask = UIView()
    private let layout = PosterGridLayout()
    private lazy var grid = UICollectionView(frame: .zero, collectionViewLayout: layout)
    private let artwork = PosterArtwork()
    private var state = SBLibraryState()
    private var loaded = false
    private var needsArtworkRefresh = false
    private var accent: UInt32 = 0
    private var rtl = false
    private var tablet = false
    private var columns = 1
    private var refreshBadgesAt: CFTimeInterval = 0
    private var posterURL = [CChar](repeating: 0, count: 1200)
    private var backdropURL = [CChar](repeating: 0, count: 1200)

    override func loadView() { view = viewport }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.overrideUserInterfaceStyle = .dark
        viewport.isOpaque = false
        viewportMask.backgroundColor = .black
        grid.backgroundColor = .clear
        grid.isOpaque = false
        grid.alwaysBounceVertical = true
        grid.contentInsetAdjustmentBehavior = .never
        grid.allowsFocus = true
        grid.dataSource = self
        grid.delegate = self
        grid.register(PosterCell.self, forCellWithReuseIdentifier: PosterCell.identifier)
        grid.frame = view.bounds
        grid.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(grid)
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

    func refresh(_ geometry: SBLibraryLayout) {
        let top = view.bounds.height * CGFloat(geometry.top_inset) / CGFloat(geometry.bottom - geometry.top)
        let margin = view.bounds.width * CGFloat(geometry.margin)
        let gap = view.bounds.width * CGFloat(geometry.gap)
        let nextColumns = max(1, Int(geometry.columns))
        if layout.sectionInset.left != margin || layout.minimumInteritemSpacing != gap || columns != nextColumns {
            columns = nextColumns
            layout.minimumInteritemSpacing = gap
            layout.minimumLineSpacing = gap
            layout.sectionInset = UIEdgeInsets(top: 0, left: margin, bottom: 0, right: margin)
            layout.invalidateLayout()
        }
        tablet = geometry.tablet != 0
        let inset = UIEdgeInsets(top: top, left: 0, bottom: gap + top * 0.15, right: 0)
        if abs(inset.top - grid.contentInset.top) > 0.25 || inset.bottom != grid.contentInset.bottom {
            let position = scrollPosition
            grid.contentInset = inset
            grid.setContentOffset(CGPoint(x: 0, y: CGFloat(position) * top / 200 - top), animated: false)
        }
        alignViewport()

        let next = sb_library_state()
        let nextAccent = sb_library_accent()
        let nextRTL = i18n_rtl() != 0
        if !loaded || needsArtworkRefresh || next.revision != state.revision || next.count != state.count ||
            nextAccent != accent || nextRTL != rtl {
            let filterChanged = next.filter != state.filter
            state = next
            accent = nextAccent
            rtl = nextRTL
            loaded = true
            needsArtworkRefresh = false
            view.tintColor = NativeStyle.color(accent)
            view.semanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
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

    var scrollPosition: Float {
        let top = grid.contentInset.top
        guard top > 0 else { return 0 }
        let offset = grid.contentOffset.y + top
        let range = max(0, grid.contentSize.height + grid.contentInset.bottom + top - grid.bounds.height)
        return Float(min(max(0, offset), range) * 200 / top)
    }

    private func alignViewport() {
        let top = grid.contentInset.top
        if tablet {
            if viewport.mask != nil { viewport.mask = nil }
            viewport.controlsHeight = max(0, -grid.contentOffset.y)
            return
        }
        // Follow the same collapse as the shared phone header so scrolling posters stay below its controls.
        let progress: CGFloat = min(CGFloat(scrollPosition) / 140, 1)
        let eased = progress * progress * (3 - 2 * progress)
        let height = top * (190 - 100 * eased) / 200
        viewport.controlsHeight = height
        let region = CGRect(x: 0, y: height, width: viewport.bounds.width, height: max(0, viewport.bounds.height - height))
        if viewportMask.frame != region { viewportMask.frame = region }
        if viewport.mask == nil { viewport.mask = viewportMask }
    }

    func scrollToTop(animated: Bool) {
        grid.setContentOffset(CGPoint(x: 0, y: -grid.contentInset.top), animated: animated && !UIAccessibility.isReduceMotionEnabled)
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
    func scrollViewDidScroll(_ scrollView: UIScrollView) { alignViewport() }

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
        let available = width - layout.sectionInset.left - layout.sectionInset.right
        let widthPerColumn = (available - CGFloat(columns - 1) * layout.minimumInteritemSpacing) / CGFloat(columns)
        let scale = max(1, traitCollection.displayScale)
        let side = max(1, floor(widthPerColumn * scale) / scale)
        return CGSize(width: side, height: side * 1.5)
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
func refreshLibrary(_ address: UnsafeMutableRawPointer, _ geometry: UnsafeRawPointer) {
    Unmanaged<LibraryViewController>.fromOpaque(address).takeUnretainedValue().refresh(geometry.load(as: SBLibraryLayout.self))
}

@MainActor @_cdecl("sb_native_library_top")
func scrollLibraryToTop(_ address: UnsafeMutableRawPointer, _ animated: Int32) {
    Unmanaged<LibraryViewController>.fromOpaque(address).takeUnretainedValue().scrollToTop(animated: animated != 0)
}

@MainActor @_cdecl("sb_native_library_position")
func libraryScrollPosition(_ address: UnsafeMutableRawPointer) -> Float {
    Unmanaged<LibraryViewController>.fromOpaque(address).takeUnretainedValue().scrollPosition
}

@MainActor @_cdecl("sb_native_library_pause")
func pauseLibraryArtwork(_ address: UnsafeMutableRawPointer) {
    Unmanaged<LibraryViewController>.fromOpaque(address).takeUnretainedValue().pauseArtwork()
}
