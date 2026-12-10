import UIKit

private enum SearchSection: Hashable {
    case recent, suggestions, catalog(Int32), status
}

private struct SearchPoster: Hashable {
    let catalog: Int32
    let revision: UInt32
    let row: Int32
}

private enum SearchRow: Hashable {
    case term(String, Int, Bool)
    case poster(SearchPoster)
    case link(String, String)
    case information(String, String, String)
}

private final class SearchSectionHeader: UICollectionReusableView {
    static let identifier = "Search heading"
    let title = UILabel()
    let action = UIButton(type: .system)

    override init(frame: CGRect) {
        super.init(frame: frame)
        title.font = .preferredFont(forTextStyle: .title3)
        title.adjustsFontForContentSizeCategory = true
        title.accessibilityTraits.insert(.header)
        let content = UIStackView(arrangedSubviews: [title, action])
        content.alignment = .center
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        title.setContentHuggingPriority(.defaultLow, for: .horizontal)
        action.titleLabel?.font = .preferredFont(forTextStyle: .subheadline)
        action.titleLabel?.adjustsFontForContentSizeCategory = true
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            content.topAnchor.constraint(equalTo: topAnchor, constant: 3),
            content.bottomAnchor.constraint(equalTo: bottomAnchor),
            action.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
    }

    required init?(coder: NSCoder) { nil }
}

@MainActor
private final class SearchViewController: UIViewController, UISearchBarDelegate, UICollectionViewDelegate, UIGestureRecognizerDelegate {
    private lazy var chrome = NativePageChrome(onBack: { [weak self] in self?.back() }, onTab: { [weak self] tab in
        if tab != 3 { self?.field.resignFirstResponder() }
        sb_panel_navigate(Int32(SB_NAV_TAB), tab)
    })
    private let field = UISearchBar()
    private lazy var close = panelButton("chevron.backward", label: panelText("Back")) { [weak self] in self?.back() }
    private var placement: [NSLayoutConstraint] = []
    private var compact: [NSLayoutConstraint] = []
    private var wide = false
    private let notice = NativePageNotice()
    private let artwork = PosterArtwork()
    private lazy var results = UICollectionView(frame: .zero, collectionViewLayout: makeLayout())
    private var data: UICollectionViewDiffableDataSource<SearchSection, SearchRow>!
    private var consumedFocus: UInt32?
    private var renderedRevision: UInt32?
    private var renderedEditing = false
    private var renderedRTL = false
    private var previousQuery = ""
    private var sectionNames: [SearchSection: String] = [:]
    private var layoutSections: [SearchSection] = []
    private var catalogCount = 0
    private var needsArtwork = false
    private var posterURL = [CChar](repeating: 0, count: 1200)
    private var backdropURL = [CChar](repeating: 0, count: 1200)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.overrideUserInterfaceStyle = .dark
        view.backgroundColor = ReferenceAppearance.page
        view.tintColor = UIColor(red: 0.77, green: 0.69, blue: 1, alpha: 1)
        chrome.select(3)
        chrome.title.isHidden = true
        chrome.tabs.isHidden = true
        field.searchBarStyle = .minimal
        field.delegate = self
        field.returnKeyType = .search
        field.autocapitalizationType = .none
        field.searchTextField.clearButtonMode = .always
        field.searchTextField.accessibilityLabel = panelText("Search")
        field.setImage(ReferenceAppearance.icon("ph_search", size: 22), for: .search, state: .normal)
        field.setImage(ReferenceAppearance.icon("ph_x", size: 21), for: .clear, state: .normal)
        field.searchTextField.font = ReferenceAppearance.font(16, weight: 500, textStyle: .body)
        field.searchTextField.backgroundColor = NativeStyle.color(0x221f2c)
        field.searchTextField.layer.cornerRadius = 20
        field.searchTextField.layer.borderColor = UIColor.white.withAlphaComponent(0.13).cgColor
        field.searchTextField.layer.borderWidth = 0.75
        field.searchTextField.clipsToBounds = true

        let linkButton = panelButton("link", label: panelText("Paste a link")) { [weak self] in
            guard let self else { return }
            self.view.endEditing(true)
            sb_search_paste(UIPasteboard.general.string)
            self.refresh()
        }
        for (control, icon) in [(close, "ph_back"), (linkButton, "ph_link")] {
            control.configuration?.image = ReferenceAppearance.icon(icon, size: 25, mirrored: icon == "ph_back")
            control.configuration?.baseForegroundColor = ReferenceAppearance.text
            control.configuration?.background.backgroundColor = NativeStyle.color(0x221f2c)
            control.configuration?.background.strokeColor = UIColor.white.withAlphaComponent(0.14)
            control.configuration?.background.strokeWidth = 0.75
            control.configuration?.cornerStyle = .capsule
        }
        let input = UIStackView(arrangedSubviews: [close, field, linkButton])
        input.spacing = 6
        input.alignment = .center
        results.backgroundColor = .clear
        results.contentInsetAdjustmentBehavior = .never
        results.keyboardDismissMode = .interactive
        results.alwaysBounceVertical = true
        results.allowsFocus = true
        results.delegate = self
        configureDataSource()

        for child in [chrome.header, input, results, chrome.tabs, notice] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        let safe = view.safeAreaLayoutGuide
        let inputWidth = input.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -24)
        inputWidth.priority = .defaultHigh
        let resultsToTabs = results.bottomAnchor.constraint(equalTo: chrome.tabs.topAnchor, constant: -4)
        resultsToTabs.priority = .defaultHigh
        placement = [
            input.topAnchor.constraint(equalTo: chrome.header.bottomAnchor, constant: 8),
            results.topAnchor.constraint(equalTo: input.bottomAnchor, constant: 10),
            results.bottomAnchor.constraint(lessThanOrEqualTo: view.keyboardLayoutGuide.topAnchor),
            resultsToTabs
        ]
        compact = [
            input.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: -10),
            results.topAnchor.constraint(equalTo: safe.topAnchor, constant: 12),
            results.bottomAnchor.constraint(equalTo: input.topAnchor, constant: -8)
        ]
        NSLayoutConstraint.activate(compact)
        let tabsWidth = chrome.tabs.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -24)
        tabsWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            chrome.header.topAnchor.constraint(equalTo: safe.topAnchor, constant: 4),
            chrome.header.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 8),
            chrome.header.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -8),
            input.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            input.widthAnchor.constraint(lessThanOrEqualToConstant: 720),
            inputWidth,
            results.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            results.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            chrome.tabs.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -4),
            chrome.tabs.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            chrome.tabs.widthAnchor.constraint(lessThanOrEqualToConstant: 610),
            tabsWidth,
            notice.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            notice.widthAnchor.constraint(equalTo: chrome.tabs.widthAnchor, multiplier: 0.93),
            notice.bottomAnchor.constraint(equalTo: results.bottomAnchor, constant: -6),
            notice.heightAnchor.constraint(greaterThanOrEqualToConstant: 38)
        ])
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(holdPoster(_:)))
        hold.delegate = self
        results.addGestureRecognizer(hold)
        let rightClick = UITapGestureRecognizer(target: self, action: #selector(holdPoster(_:)))
        rightClick.buttonMaskRequired = .secondary
        rightClick.delegate = self
        results.addGestureRecognizer(rightClick)
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        artwork.clear()
    }

    private func back() {
        view.endEditing(true)
        sb_search_back()
    }

    override func accessibilityPerformEscape() -> Bool {
        back()
        return true
    }

    func pause() {
        view.endEditing(true)
        artwork.cancelPending()
        needsArtwork = true
        renderedRevision = nil
    }

    func refresh() {
        let regular = sb_sidebar_available() != 0
        if regular != wide {
            NSLayoutConstraint.deactivate(wide ? placement : compact)
            wide = regular
            close.isHidden = wide
            NSLayoutConstraint.activate(wide ? placement : compact)
        }
        chrome.showSidebar(regular)
        chrome.updateDownloadActivity()
        notice.update()
        let state = sb_search_state()
        let query = panelString(state.query)
        let rtl = i18n_rtl() != 0
        if renderedRevision == nil || renderedRTL != rtl {
            view.semanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
            chrome.updateLabels()
            field.searchTextField.accessibilityLabel = panelText("Search")
        }
        // Leaving marked text alone keeps candidate selection and IME composition in UIKit.
        if field.searchTextField.markedTextRange == nil, (field.text ?? "") != query {
            field.text = query
        }
        let placeholder = panelText(state.link_hint != 0 ? "Paste a link" : "Titles, people, genres")
        if field.placeholder != placeholder { field.placeholder = placeholder }
        if consumedFocus != state.focus_request {
            let shouldFocus = consumedFocus != nil || state.focus_request != 0
            consumedFocus = state.focus_request
            if shouldFocus { field.becomeFirstResponder() }
        }

        let editing = field.searchTextField.isFirstResponder
        if editing != renderedEditing {
            let border = editing ? NativeStyle.color(sb_library_accent()).withAlphaComponent(0.8)
                : UIColor.white.withAlphaComponent(0.13)
            field.searchTextField.layer.borderColor = border.cgColor
        }
        guard renderedRevision != state.revision || renderedEditing != editing || renderedRTL != rtl || needsArtwork else { return }
        renderedRevision = state.revision
        renderedEditing = editing
        renderedRTL = rtl
        var snapshot = NSDiffableDataSourceSnapshot<SearchSection, SearchRow>()
        sectionNames.removeAll(keepingCapacity: true)
        if state.link != 0 {
            var title = [CChar](repeating: 0, count: 200)
            var host = [CChar](repeating: 0, count: 96)
            let titleCapacity = title.count
            let hostCapacity = host.count
            sb_search_link_label(&title, titleCapacity, &host, hostCapacity)
            snapshot.appendSections([.status])
            snapshot.appendItems([.link(String(cString: title), String(cString: host))])
        } else if query.isEmpty {
            let recent = (0..<Int(state.recent)).compactMap { row -> SearchRow? in
                let term = panelString(sb_search_recent(Int32(row)))
                return term.isEmpty ? nil : .term(term, row, true)
            }
            if !recent.isEmpty {
                snapshot.appendSections([.recent])
                snapshot.appendItems(recent)
                sectionNames[.recent] = panelText("Recent")
            } else {
                snapshot.appendSections([.status])
                snapshot.appendItems([.information(panelText("Search"), panelText("Films, series and people, from your addons."), "magnifyingglass")])
            }
        } else {
            if editing && state.suggestions > 0 {
                let suggestions = (0..<Int(state.suggestions)).compactMap { row -> SearchRow? in
                    let term = panelString(sb_search_suggestion(Int32(row)))
                    return term.isEmpty ? nil : .term(term, row, false)
                }
                if !suggestions.isEmpty {
                    snapshot.appendSections([.suggestions])
                    snapshot.appendItems(suggestions)
                }
            }
            appendCatalogs(to: &snapshot)
            if state.pending != 0 || !snapshot.sectionIdentifiers.contains(where: {
                if case .catalog = $0 { return true }
                return false
            }) {
                snapshot.appendSections([.status])
                let pending = state.pending != 0
                snapshot.appendItems([.information(panelText(pending ? "Searching…" : "None found"), "",
                                                    pending ? "hourglass" : "magnifyingglass")])
            }
        }
        let count = snapshot.sectionIdentifiers.filter {
            if case .catalog = $0 { return true }
            return false
        }.count
        let resetLayout = (catalogCount > 1) != (count > 1)
        catalogCount = count
        if needsArtwork {
            let shown = Set(data.snapshot().itemIdentifiers)
            snapshot.reloadItems(snapshot.itemIdentifiers.filter { shown.contains($0) })
            needsArtwork = false
        }
        let queryChanged = previousQuery != query
        previousQuery = query
        layoutSections = snapshot.sectionIdentifiers
        data.apply(snapshot, animatingDifferences: false)
        if resetLayout { results.collectionViewLayout.invalidateLayout() }
        if queryChanged { results.setContentOffset(.zero, animated: false) }
    }

    private func appendCatalogs(to snapshot: inout NSDiffableDataSourceSnapshot<SearchSection, SearchRow>) {
        var catalogs = [SBSearchSection](repeating: SBSearchSection(), count: 12)
        let capacity = catalogs.count
        let count = Int(sb_search_sections(&catalogs, capacity))
        var name = [CChar](repeating: 0, count: 200)
        let nameCapacity = name.count
        for catalog in catalogs.prefix(count) {
            let section = SearchSection.catalog(catalog.slot)
            sb_search_section_title(catalog.slot, &name, nameCapacity)
            sectionNames[section] = String(cString: name)
            snapshot.appendSections([section])
            snapshot.appendItems((0..<catalog.count).map { row in
                .poster(SearchPoster(catalog: catalog.slot, revision: catalog.revision, row: row))
            }, toSection: section)
        }
    }

    private func configureDataSource() {
        let action = UICollectionView.CellRegistration<UICollectionViewListCell, SearchRow> { [weak self] cell, _, row in
            var content = UIListContentConfiguration.subtitleCell()
            cell.accessibilityTraits = .button
            switch row {
            case let .term(term, _, recent):
                content.text = term
                content.image = ReferenceAppearance.icon("ph_search", size: 20) ?? UIImage(systemName: "magnifyingglass")
                cell.accessories = []
                if recent {
                    let remove = panelButton("xmark", label: panelText("Delete")) { [weak self] in
                        sb_search_remove_recent(term)
                        self?.refresh()
                    }
                    remove.configuration?.image = ReferenceAppearance.icon("ph_x", size: 18)
                    remove.configuration?.baseForegroundColor = ReferenceAppearance.secondary
                    cell.accessories = [.customView(configuration: .init(customView: remove, placement: .trailing()))]
                }
            case let .link(title, host):
                content.text = title
                content.secondaryText = host.isEmpty ? panelText("Play link") : "\(panelText("Play link")) · \(host)"
                content.image = ReferenceAppearance.icon("p_play", size: 27) ?? UIImage(systemName: "play.circle.fill")
                cell.accessories = [.disclosureIndicator()]
            case let .information(title, detail, symbol):
                content.text = title
                content.secondaryText = detail
                content.image = UIImage(systemName: symbol)
                cell.accessories = []
                cell.accessibilityTraits = .staticText
            case .poster:
                break
            }
            content.textProperties.numberOfLines = 0
            content.secondaryTextProperties.numberOfLines = 0
            content.textProperties.font = ReferenceAppearance.font(16, weight: 600, textStyle: .body)
            content.secondaryTextProperties.font = ReferenceAppearance.font(13, weight: 500, textStyle: .footnote)
            content.imageProperties.tintColor = ReferenceAppearance.secondary
            cell.contentConfiguration = content
        }
        let poster = UICollectionView.CellRegistration<PosterCell, SearchPoster> { [weak self] cell, _, item in
            self?.configure(cell, poster: item)
        }
        results.register(SearchSectionHeader.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
                         withReuseIdentifier: SearchSectionHeader.identifier)
        data = UICollectionViewDiffableDataSource<SearchSection, SearchRow>(collectionView: results) {
            collection, index, row in
            if case let .poster(item) = row { return collection.dequeueConfiguredReusableCell(using: poster, for: index, item: item) }
            return collection.dequeueConfiguredReusableCell(using: action, for: index, item: row)
        }
        data.supplementaryViewProvider = { [weak self] collection, kind, index in
            guard let self, let section = self.section(at: index.section) else { return nil }
            let header = collection.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: SearchSectionHeader.identifier,
                                                                     for: index) as! SearchSectionHeader
            header.title.text = self.sectionNames[section]
            let identifier = UIAction.Identifier("clear-recents")
            header.action.removeAction(identifiedBy: identifier, for: .touchUpInside)
            header.action.isHidden = section != .recent
            if section == .recent {
                header.action.setTitle(panelText("Clear"), for: .normal)
                header.action.addAction(UIAction(identifier: identifier) { [weak self] _ in
                    sb_search_clear_recent()
                    self?.refresh()
                }, for: .touchUpInside)
            }
            return header
        }
    }

    private func configure(_ cell: PosterCell, poster: SearchPoster) {
        var card = SBLibraryCard()
        let capacity = posterURL.count
        guard sb_search_card(poster.catalog, poster.revision, poster.row, &card, &posterURL, &backdropURL, capacity) != 0 else { return }
        cell.request?.cancel()
        cell.configure(title: panelString(card.title), card: card, accent: view.tintColor)
        let target = min(640, max(240, Int(cell.bounds.height * traitCollection.displayScale)))
        cell.request = artwork.request(poster: String(cString: posterURL), backdrop: String(cString: backdropURL),
                                       pixels: target) { [weak cell] in cell?.apply($0) }
        cell.accessibilityCustomActions = card.collection == 0 ? [
            UIAccessibilityCustomAction(name: panelText("Hold to open its menu")) { [weak self, weak cell] _ in
                self?.open(poster, menu: true, cell: cell) ?? false
            }
        ] : nil
    }

    private func section(at index: Int) -> SearchSection? {
        layoutSections.indices.contains(index) ? layoutSections[index] : nil
    }

    private func makeLayout() -> UICollectionViewLayout {
        UICollectionViewCompositionalLayout { [weak self] index, environment in
            guard let self, let section = self.section(at: index) else { return nil }
            if case .catalog = section { return self.posterSection(environment) }
            var configuration = UICollectionLayoutListConfiguration(appearance: .insetGrouped)
            configuration.backgroundColor = .clear
            if section == .recent {
                configuration.headerMode = .supplementary
                configuration.trailingSwipeActionsConfigurationProvider = { [weak self] path in
                    guard let self, case let .term(term, _, true) = self.data.itemIdentifier(for: path) else { return nil }
                    let action = UIContextualAction(style: .destructive, title: panelText("Delete")) { [weak self] _, _, complete in
                        sb_search_remove_recent(term)
                        complete(true)
                        self?.refresh()
                    }
                    return UISwipeActionsConfiguration(actions: [action])
                }
            }
            return NSCollectionLayoutSection.list(using: configuration, layoutEnvironment: environment)
        }
    }

    private func posterSection(_ environment: NSCollectionLayoutEnvironment) -> NSCollectionLayoutSection {
        let width = environment.container.effectiveContentSize.width
        let useShelf = width >= 600 && catalogCount > 1
        let side = min(148, width * 0.34)
        let section: NSCollectionLayoutSection
        if useShelf {
            let size = NSCollectionLayoutSize(widthDimension: .absolute(side), heightDimension: .absolute(side * 1.5))
            let item = NSCollectionLayoutItem(layoutSize: size)
            let group = NSCollectionLayoutGroup.horizontal(layoutSize: size, subitems: [item])
            section = NSCollectionLayoutSection(group: group)
            section.orthogonalScrollingBehavior = .continuous
            section.interGroupSpacing = 10
        } else {
            let columns = max(2, Int(width / 121))
            let height = (width - 32 - CGFloat(columns - 1) * 10) / CGFloat(columns) * 1.5
            let item = NSCollectionLayoutItem(layoutSize: .init(widthDimension: .fractionalWidth(1 / CGFloat(columns)),
                                                                heightDimension: .fractionalHeight(1)))
            let group = NSCollectionLayoutGroup.horizontal(layoutSize: .init(widthDimension: .fractionalWidth(1),
                                                                              heightDimension: .absolute(max(60, height))),
                                                            subitem: item, count: columns)
            group.interItemSpacing = .fixed(10)
            section = NSCollectionLayoutSection(group: group)
            section.interGroupSpacing = 10
        }
        section.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 16, bottom: 18, trailing: 16)
        section.boundarySupplementaryItems = [
            NSCollectionLayoutBoundarySupplementaryItem(layoutSize: .init(widthDimension: .fractionalWidth(1),
                                                                            heightDimension: .estimated(46)),
                                                         elementKind: UICollectionView.elementKindSectionHeader, alignment: .top)
        ]
        return section
    }

    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        guard searchBar.searchTextField.markedTextRange == nil else { return }
        sb_search_change(searchText)
        refresh()
    }

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        sb_search_change(searchBar.text ?? "")
        searchBar.resignFirstResponder()
        sb_search_submit()
        refresh()
    }

    func searchBarTextDidBeginEditing(_ searchBar: UISearchBar) { refresh() }
    func searchBarTextDidEndEditing(_ searchBar: UISearchBar) {
        // A canceled composition can finish after the controller has left its route.
        if sb_search_active() != 0 { refresh() }
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { sb_panel_activity() }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt index: IndexPath) {
        collectionView.deselectItem(at: index, animated: false)
        guard let item = data.itemIdentifier(for: index) else { return }
        switch item {
        case let .term(text, _, recent):
            field.resignFirstResponder()
            sb_search_pick_text(text, recent ? 1 : 0)
            refresh()
        case let .poster(poster):
            _ = open(poster, menu: false, cell: collectionView.cellForItem(at: index))
        case .link:
            field.resignFirstResponder()
            sb_search_submit()
        case .information:
            break
        }
    }

    func collectionView(_ collectionView: UICollectionView, didEndDisplaying cell: UICollectionViewCell, forItemAt index: IndexPath) {
        (cell as? PosterCell)?.request?.cancel()
    }

    func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard let index = results.indexPathForItem(at: gesture.location(in: results)),
              case .poster = data.itemIdentifier(for: index) else { return false }
        return true
    }

    @objc private func holdPoster(_ gesture: UIGestureRecognizer) {
        guard gesture.state == .began || (gesture is UITapGestureRecognizer && gesture.state == .ended),
              let index = results.indexPathForItem(at: gesture.location(in: results)),
              case let .poster(poster) = data.itemIdentifier(for: index) else { return }
        if (results.cellForItem(at: index) as? PosterCell)?.accessibilityCustomActions == nil {
            (results.cellForItem(at: index) as? PosterCell)?.acknowledgeHold()
            return
        }
        _ = open(poster, menu: true, cell: results.cellForItem(at: index))
    }

    private func open(_ poster: SearchPoster, menu: Bool, cell: UIView?) -> Bool {
        guard let host = parent?.view, host.bounds.width > 0, host.bounds.height > 0 else { return false }
        let rect = cell.map { $0.convert($0.bounds, to: host) } ?? .zero
        field.resignFirstResponder()
        sb_search_open(poster.catalog, poster.revision, poster.row, menu ? 1 : 0,
                       Float(rect.minX / host.bounds.width), Float(rect.minY / host.bounds.height),
                       Float(rect.width / host.bounds.width), Float(rect.height / host.bounds.height))
        return true
    }
}

@MainActor @_cdecl("sb_native_search_create")
func createNativeSearch() -> UnsafeMutableRawPointer {
    Unmanaged.passRetained(SearchViewController()).toOpaque()
}

@MainActor @_cdecl("sb_native_search_update")
func updateNativeSearch(_ address: UnsafeMutableRawPointer) {
    Unmanaged<SearchViewController>.fromOpaque(address).takeUnretainedValue().refresh()
}

@MainActor @_cdecl("sb_native_search_pause")
func pauseNativeSearch(_ address: UnsafeMutableRawPointer) {
    Unmanaged<SearchViewController>.fromOpaque(address).takeUnretainedValue().pause()
}
