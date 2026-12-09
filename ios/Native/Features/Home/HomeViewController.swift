import UIKit
import SwiftUI

@MainActor
private final class HomeViewController: UIViewController, UICollectionViewDelegate {
    private struct Shelf: Equatable {
        let slot: Int32
        let title: String
        let revision: UInt32
        let count: Int
        let pending: Bool
        let rate: Bool

        init(_ section: SBHomeSection) {
            slot = section.slot
            title = panelString(section.title)
            revision = section.revision
            count = Int(section.count)
            pending = section.pending != 0
            rate = section.rate != 0
        }
    }

    private enum Content: Hashable {
        case spotlight
        case rate
        case loading(Int)
        case card(Int32, Int)
    }

    private let chrome = NativePageChrome(leadingSymbol: "person.crop.circle", leadingLabel: "Settings", onBack: {
        sb_panel_navigate(Int32(SB_NAV_SETTINGS), 0)
    })
    private let filters = UISegmentedControl()
    private let categories = UIButton(type: .system)
    private let cast = NativeCastTray(frame: .zero)
    private let notice = NativePageNotice()
    private let loading = UIActivityIndicatorView(style: .medium)
    private let artwork = PosterArtwork()
    private let heroArtwork = PosterArtwork()
    private lazy var collection = UICollectionView(frame: .zero, collectionViewLayout: makeLayout())
    private var data: UICollectionViewDiffableDataSource<Int32, Content>!
    private var ordered: [Shelf] = []
    private var shelves: [Int32: Shelf] = [:]
    private var sectionBuffer = [SBHomeSection](repeating: SBHomeSection(), count: 134)
    private var profiles: [PanelSection] = []
    private var categoryTitles: [String] = []
    private var nextRead: CFTimeInterval = 0
    private var lastAccent: UInt32 = 0
    private var heroItems: [HomeSpotlightItem] = []
    private var heroSelected = 0
    private var lastHeroRead: CFTimeInterval = 0
    private var posterURL = [CChar](repeating: 0, count: 1200)
    private var backdropURL = [CChar](repeating: 0, count: 1200)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.overrideUserInterfaceStyle = .dark
        view.backgroundColor = UIColor(red: 15 / 255, green: 12 / 255, blue: 24 / 255, alpha: 1)
        chrome.select(0)
        for (index, title) in ["All", "Series", "Movies"].enumerated() {
            filters.insertSegment(withTitle: panelText(title), at: index, animated: false)
        }
        filters.selectedSegmentIndex = 0
        filters.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            sb_home_filter(Int32(self.filters.selectedSegmentIndex))
            self.nextRead = 0
            self.refresh()
        }, for: .valueChanged)
        var categoryStyle = UIButton.Configuration.tinted()
        categoryStyle.title = panelText("Categories")
        categoryStyle.cornerStyle = .capsule
        categories.configuration = categoryStyle
        categories.showsMenuAsPrimaryAction = true
        let controls = UIStackView(arrangedSubviews: [filters, categories, loading])
        controls.spacing = 8
        controls.alignment = .center
        categories.setContentHuggingPriority(.required, for: .horizontal)
        categories.setContentCompressionResistancePriority(.required, for: .horizontal)
        let footer = UIStackView(arrangedSubviews: [cast, chrome.tabs])
        footer.axis = .vertical
        footer.spacing = 4
        collection.alwaysBounceVertical = true
        collection.contentInsetAdjustmentBehavior = .never
        collection.backgroundColor = .clear
        collection.delegate = self
        collection.allowsFocus = true
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(holdCard(_:)))
        collection.addGestureRecognizer(hold)
        let secondary = UITapGestureRecognizer(target: self, action: #selector(holdCard(_:)))
        secondary.buttonMaskRequired = .secondary
        collection.addGestureRecognizer(secondary)
        setUpDataSource()

        let safe = view.safeAreaLayoutGuide
        for child in [chrome.header, controls, collection, footer, notice] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        let controlsWidth = controls.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -24)
        controlsWidth.priority = .defaultHigh
        let footerWidth = footer.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -24)
        footerWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            chrome.header.topAnchor.constraint(equalTo: safe.topAnchor, constant: 4),
            chrome.header.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 8),
            chrome.header.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -8),
            controls.topAnchor.constraint(equalTo: chrome.header.bottomAnchor, constant: 4),
            controls.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            controls.widthAnchor.constraint(lessThanOrEqualToConstant: 460), controlsWidth,
            controls.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            collection.topAnchor.constraint(equalTo: controls.bottomAnchor, constant: 8),
            collection.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -4),
            collection.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            collection.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -4),
            footer.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            footer.widthAnchor.constraint(lessThanOrEqualToConstant: 610), footerWidth,
            notice.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -5),
            notice.centerXAnchor.constraint(equalTo: footer.centerXAnchor),
            notice.widthAnchor.constraint(equalTo: footer.widthAnchor, multiplier: 0.93),
            notice.heightAnchor.constraint(greaterThanOrEqualToConstant: 38)
        ])
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        artwork.clear()
        heroArtwork.clear()
        cast.clearArtwork()
    }

    func refresh() {
        loadViewIfNeeded()
        chrome.showSidebar(sb_sidebar_available() != 0)
        chrome.updateDownloadActivity()
        cast.update()
        notice.update()
        let now = CACurrentMediaTime()
        guard now >= nextRead else { return }
        nextRead = now + 0.25
        let state = sb_home_state()
        let accent = sb_library_accent()
        if accent != lastAccent {
            lastAccent = accent
            view.tintColor = NativeStyle.color(accent)
        }
        let direction: UISemanticContentAttribute = i18n_rtl() != 0 ? .forceRightToLeft : .forceLeftToRight
        if view.semanticContentAttribute != direction { view.semanticContentAttribute = direction }
        filters.selectedSegmentIndex = Int(state.filter)
        chrome.title.text = panelText("Home")
        chrome.updateLabels()
        refreshMenus()
        let capacity = sectionBuffer.count
        let count = sb_home_sections(&sectionBuffer, capacity)
        let latest = sectionBuffer.prefix(Int(count)).map(Shelf.init)
        let spotlight = latest.first { $0.slot == SB_HOME_SPOTLIGHT }
        heroSelected = Int(state.selected_spotlight)
        if spotlight?.revision != shelves[Int32(SB_HOME_SPOTLIGHT)]?.revision || now >= lastHeroRead + 1 {
            lastHeroRead = now
            heroItems = spotlight.map(readSpotlight) ?? []
        }
        if latest != ordered { apply(latest) }
        if state.pending != 0 {
            if !loading.isAnimating { loading.startAnimating() }
        } else if loading.isAnimating {
            loading.stopAnimating()
        }
        refreshVisible(now)
    }

    func pause() {
        if !isViewLoaded { return }
        nextRead = 0
        lastHeroRead = 0
        for cell in collection.visibleCells {
            (cell as? HomeSpotlightCell)?.suspend()
        }
        sb_home_live_visible(0, nil, 0)
    }

    func scrollTop() -> Bool {
        if let presentedViewController {
            presentedViewController.dismiss(animated: true)
            return true
        }
        guard collection.contentOffset.y > 0 else { return false }
        collection.setContentOffset(.zero, animated: !UIAccessibility.isReduceMotionEnabled)
        return true
    }

    private func refreshMenus() {
        let titles = (0..<sb_home_category_count()).map { panelString(sb_home_category_title($0)) }
        if titles != categoryTitles || categories.menu == nil {
            categoryTitles = titles
            categories.isHidden = titles.isEmpty
            categories.menu = UIMenu(title: panelText("Categories"), children: titles.enumerated().map { index, title in
                UIAction(title: title) { [weak self] _ in self?.showCategory(Int32(index)) }
            })
        }
        let snapshot = PanelSnapshot()
        sb_profiles_snapshot(PanelSnapshot.emit, Unmanaged.passUnretained(snapshot).toOpaque())
        if snapshot.sections != profiles {
            profiles = snapshot.sections
            let actions = profiles.flatMap(\.rows).compactMap { profile -> UIAction? in
                guard let action = profile.action else { return nil }
                return UIAction(title: profile.title, image: UIImage(systemName: profile.symbol),
                                state: profile.has(Int32(SB_PANEL_SELECTED)) ? .on : .off) { _ in
                    sb_panel_activity()
                    action(profile.argument, 0)
                }
            }
            chrome.setLeadingMenu(actions.isEmpty ? nil : UIMenu(title: panelText("Profiles"), children: actions))
        }
    }

    private func showCategory(_ slot: Int32) {
        let snapshot = data.snapshot()
        guard let section = snapshot.sectionIdentifiers.firstIndex(of: slot) else { return }
        let path = IndexPath(item: 0, section: section)
        sb_panel_activity()
        collection.scrollToItem(at: path, at: .top, animated: !UIAccessibility.isReduceMotionEnabled)
    }

    private func apply(_ next: [Shelf]) {
        let old = shelves
        ordered = next
        shelves = Dictionary(uniqueKeysWithValues: next.map { ($0.slot, $0) })
        var snapshot = NSDiffableDataSourceSnapshot<Int32, Content>()
        let visible = collection.indexPathsForVisibleItems.compactMap(data.itemIdentifier(for:))
        for shelf in next {
            snapshot.appendSections([shelf.slot])
            let items: [Content]
            if shelf.slot == SB_HOME_SPOTLIGHT { items = [.spotlight] }
            else if shelf.pending && shelf.count == 0 { items = (0..<4).map(Content.loading) }
            else {
                let cards = (0..<shelf.count).map { Content.card(shelf.slot, $0) }
                items = shelf.rate ? [.rate] + cards : cards
            }
            snapshot.appendItems(items, toSection: shelf.slot)
        }
        let changed = visible.filter { content in
            guard case let .card(slot, index) = content, let shelf = shelves[slot] else { return false }
            return index < shelf.count && old[slot]?.revision != shelf.revision
        }
        snapshot.reconfigureItems(changed)
        data.apply(snapshot, animatingDifferences: false)
        for path in collection.indexPathsForVisibleSupplementaryElements(ofKind: UICollectionView.elementKindSectionHeader) {
            if let header = collection.supplementaryView(forElementKind: UICollectionView.elementKindSectionHeader, at: path) as? HomeShelfHeader {
                configure(header, section: path.section)
            }
        }
    }

    private func makeLayout() -> UICollectionViewLayout {
        UICollectionViewCompositionalLayout { [weak self] index, environment in
            guard let self, self.ordered.indices.contains(index) else { return nil }
            let shelf = self.ordered[index]
            let width = environment.container.effectiveContentSize.width
            let spotlight = shelf.slot == SB_HOME_SPOTLIGHT
            let itemWidth: NSCollectionLayoutDimension
            let height: CGFloat
            if spotlight {
                itemWidth = .fractionalWidth(1)
                height = min(440, max(290, width * 0.54))
            } else if shelf.slot == SB_HOME_CONTINUE || shelf.slot == SB_HOME_UPCOMING {
                itemWidth = .absolute(width > 650 ? 250 : 198)
                height = width > 650 ? 152 : 128
            } else if shelf.slot == SB_HOME_LIVE {
                itemWidth = .absolute(96)
                height = 122
            } else {
                itemWidth = .absolute(width > 650 ? 142 : 112)
                height = width > 650 ? 213 : 168
            }
            let size = NSCollectionLayoutSize(widthDimension: itemWidth, heightDimension: .absolute(height))
            let item = NSCollectionLayoutItem(layoutSize: size)
            let group = NSCollectionLayoutGroup.horizontal(layoutSize: size, subitems: [item])
            let section = NSCollectionLayoutSection(group: group)
            section.orthogonalScrollingBehavior = spotlight ? .none : .continuous
            section.interGroupSpacing = 10
            section.contentInsets = .init(top: 0, leading: 12, bottom: 18, trailing: 12)
            if !spotlight {
                let titleSize = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .estimated(48))
                section.boundarySupplementaryItems = [.init(layoutSize: titleSize,
                                                            elementKind: UICollectionView.elementKindSectionHeader, alignment: .top)]
            }
            return section
        }
    }

    private func setUpDataSource() {
        let posters = UICollectionView.CellRegistration<PosterCell, Content> { [weak self] cell, _, content in
            self?.configure(cell, content: content)
        }
        let hero = UICollectionView.CellRegistration<HomeSpotlightCell, Content> { [weak self] cell, _, _ in
            self?.configure(cell)
        }
        let live = UICollectionView.CellRegistration<HomeChannelCell, Content> { [weak self] cell, _, content in
            guard let self, case let .card(slot, index) = content, let shelf = self.shelves[slot] else { return }
            self.configureChannel(cell, shelf: shelf, index: index)
        }
        let supplementary = UICollectionView.SupplementaryRegistration<HomeShelfHeader>(
            elementKind: UICollectionView.elementKindSectionHeader
        ) { [weak self] header, _, path in self?.configure(header, section: path.section) }
        data = UICollectionViewDiffableDataSource<Int32, Content>(collectionView: collection) { view, path, content in
            if content == .spotlight { return view.dequeueConfiguredReusableCell(using: hero, for: path, item: content) }
            if case let .card(slot, _) = content, slot == SB_HOME_LIVE {
                return view.dequeueConfiguredReusableCell(using: live, for: path, item: content)
            }
            return view.dequeueConfiguredReusableCell(using: posters, for: path, item: content)
        }
        data.supplementaryViewProvider = { view, _, path in
            view.dequeueConfiguredReusableSupplementary(using: supplementary, for: path)
        }
    }

    private func configure(_ header: HomeShelfHeader, section: Int) {
        guard ordered.indices.contains(section) else { return }
        let shelf = ordered[section]
        var choices = [Int32](repeating: 0, count: 20)
        var selected: Int32 = -1
        var moods: [(Int32, String)] = []
        if shelf.slot == SB_HOME_FOR_YOU {
            let capacity = choices.count
            let count = sb_home_moods(&choices, capacity, &selected)
            moods = choices.prefix(Int(count)).map { ($0, panelString(sb_home_mood_title($0))) }
        }
        header.configure(title: shelf.title, moods: moods, selected: selected, arrange: {
            sb_home_arrange(shelf.slot)
        }, pick: { [weak self] mood in
            sb_home_pick_mood(mood)
            self?.nextRead = 0
            self?.refresh()
        })
    }

    private func readSpotlight(_ shelf: Shelf) -> [HomeSpotlightItem] {
        let capacity = backdropURL.count
        return (0..<shelf.count).compactMap { index in
            var item = SBHomeSpotlight()
            guard sb_home_spotlight(shelf.revision, Int32(index), &item, &backdropURL, &posterURL, capacity) != 0 else {
                return nil
            }
            let summary = withUnsafeBytes(of: &item.description) {
                panelString($0.bindMemory(to: CChar.self).baseAddress)
            }
            let category = withUnsafeBytes(of: &item.category) {
                panelString($0.bindMemory(to: CChar.self).baseAddress)
            }
            return HomeSpotlightItem(title: panelString(item.title), category: category, summary: summary,
                                     backdrop: panelString(backdropURL), logo: panelString(posterURL))
        }
    }

    private func configure(_ cell: HomeSpotlightCell) {
        guard let shelf = shelves[Int32(SB_HOME_SPOTLIGHT)] else { return }
        cell.select = { index in sb_home_spotlight_select(shelf.revision, Int32(index)) }
        cell.open = { index in sb_home_open(shelf.slot, shelf.revision, Int32(index), 0, 0, 0, 0, 0) }
        cell.show(heroItems, selected: heroSelected, artwork: heroArtwork)
    }

    private func readCard(shelf: Shelf, index: Int) -> SBHomeCard? {
        var item = SBHomeCard()
        let capacity = posterURL.count
        guard sb_home_card(shelf.slot, shelf.revision, Int32(index), &item, &posterURL, &backdropURL, capacity) != 0 else {
            return nil
        }
        return item
    }

    private func configure(_ cell: PosterCell, content: Content) {
        cell.request?.cancel()
        cell.request = nil
        let accent = view.tintColor ?? .systemPurple
        if content == .rate {
            cell.configure(title: panelText("Rate a few"), card: SBLibraryCard(), accent: accent)
            cell.accessibilityCustomActions = nil
        } else if case let .card(slot, index) = content, let shelf = shelves[slot], let item = readCard(shelf: shelf, index: index) {
            cell.configure(title: panelString(item.card.title), card: item.card, accent: accent)
            let poster = panelString(posterURL)
            let backdrop = panelString(backdropURL)
            let wide = slot == SB_HOME_CONTINUE || slot == SB_HOME_UPCOMING
            cell.request = artwork.request(poster: wide && !backdrop.isEmpty ? "" : poster,
                                           backdrop: backdrop, pixels: wide ? 460 : 340) { [weak cell] in cell?.apply($0) }
            cell.accessibilityCustomActions = item.card.collection != 0 ? nil : [
                UIAccessibilityCustomAction(name: panelText("More options")) { [weak self, weak cell] _ in
                    self?.open(content, menu: true, cell: cell)
                    return self != nil
                }
            ]
        } else {
            cell.configure(title: panelText("Loading…"), card: SBLibraryCard(), accent: accent)
            cell.accessibilityCustomActions = nil
        }
    }

    private func configureChannel(_ cell: HomeChannelCell, shelf: Shelf, index: Int) {
        guard let item = readCard(shelf: shelf, index: index) else { return }
        cell.show(title: panelString(item.card.title), url: panelString(posterURL), state: item.live,
                  allChannels: item.all_channels != 0, artwork: artwork)
        cell.accessibilityCustomActions = item.all_channels != 0 ? nil : [
            UIAccessibilityCustomAction(name: panelText("More options")) { [weak self, weak cell] _ in
                self?.open(.card(shelf.slot, index), menu: true, cell: cell)
                return self != nil
            }
        ]
    }

    private func refreshVisible(_ now: CFTimeInterval) {
        var onScreen: [Int32: [Int32]] = [:]
        for path in collection.indexPathsForVisibleItems {
            guard let content = data.itemIdentifier(for: path), let cell = collection.cellForItem(at: path) else { continue }
            if let hero = cell as? HomeSpotlightCell {
                configure(hero)
                hero.advanceIfReady(now)
            }
            guard case let .card(slot, index) = content, let shelf = shelves[slot] else { continue }
            onScreen[slot, default: []].append(Int32(index))
            if slot == SB_HOME_FOR_YOU { sb_home_recommendation_shown(shelf.revision, Int32(index)) }
            if let channel = cell as? HomeChannelCell { configureChannel(channel, shelf: shelf, index: index) }
        }
        let channels = onScreen[Int32(SB_HOME_LIVE)] ?? []
        sb_home_live_visible(shelves[Int32(SB_HOME_LIVE)]?.revision ?? 0, channels, channels.count)
        for (slot, visible) in onScreen where slot >= 0 {
            guard let shelf = shelves[slot], let last = visible.max() else { continue }
            sb_home_more(slot, shelf.revision, last, Int32(visible.count))
        }
    }

    private func open(_ content: Content, menu: Bool, cell: UIView?) {
        if content == .rate && !menu {
            guard presentedViewController == nil, sb_rate_start() != 0 else { return }
            let controller = UIHostingController(rootView: NavigationView { RateTitlesView() }.navigationViewStyle(.stack))
            controller.modalPresentationStyle = .pageSheet
            controller.sheetPresentationController?.detents = [.large()]
            controller.sheetPresentationController?.prefersGrabberVisible = true
            present(controller, animated: true)
            return
        }
        guard case let .card(slot, index) = content,
              let shelf = shelves[slot], let host = parent?.view, host.bounds.width > 0, host.bounds.height > 0 else { return }
        let rect = cell.map { $0.convert($0.bounds, to: host) } ?? .zero
        sb_home_open(slot, shelf.revision, Int32(index), menu ? 1 : 0,
                     Float(rect.minX / host.bounds.width), Float(rect.minY / host.bounds.height),
                     Float(rect.width / host.bounds.width), Float(rect.height / host.bounds.height))
    }

    @objc private func holdCard(_ gesture: UIGestureRecognizer) {
        let ending = gesture is UITapGestureRecognizer && gesture.state == .ended
        guard gesture.state == .began || ending,
              let path = collection.indexPathForItem(at: gesture.location(in: collection)),
              let content = data.itemIdentifier(for: path) else { return }
        open(content, menu: true, cell: collection.cellForItem(at: path))
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt path: IndexPath) {
        collectionView.deselectItem(at: path, animated: true)
        guard let content = data.itemIdentifier(for: path) else { return }
        open(content, menu: false, cell: collection.cellForItem(at: path))
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { sb_panel_activity() }
}

@_cdecl("sb_native_home_create")
@MainActor
func createHome() -> UnsafeMutableRawPointer { Unmanaged.passRetained(HomeViewController()).toOpaque() }

@_cdecl("sb_native_home_update")
@MainActor
func refreshHome(_ address: UnsafeMutableRawPointer) {
    Unmanaged<HomeViewController>.fromOpaque(address).takeUnretainedValue().refresh()
}

@_cdecl("sb_native_home_pause")
@MainActor
func pauseHome(_ address: UnsafeMutableRawPointer) {
    Unmanaged<HomeViewController>.fromOpaque(address).takeUnretainedValue().pause()
}

@_cdecl("sb_native_home_scroll_top")
@MainActor
func scrollHomeToTop(_ address: UnsafeMutableRawPointer) -> Int32 {
    Unmanaged<HomeViewController>.fromOpaque(address).takeUnretainedValue().scrollTop() ? 1 : 0
}
