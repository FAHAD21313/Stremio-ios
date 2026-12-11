import UIKit

private enum SearchSection: Hashable {
    case recent, catalog(Int32), status
}

private struct SearchPoster: Hashable {
    let catalog: Int32
    let revision: UInt32
    let row: Int32
}

private enum SearchRow: Hashable {
    case recent(String, Int)
    case poster(SearchPoster)
    case link(String, String)
    case waiting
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
private final class SearchViewController: UIViewController, UITextFieldDelegate, UICollectionViewDelegate, UIGestureRecognizerDelegate {
    private lazy var chrome = NativePageChrome(onBack: { [weak self] in self?.back() }, onTab: { [weak self] tab in
        if tab != 3 { self?.field.resignFirstResponder() }
        sb_panel_navigate(Int32(SB_NAV_TAB), tab)
    })
    private let field = UITextField()
    private let searchIcon = UIImageView()
    private let titleLabel = UILabel()
    private let suggestions = SearchSuggestionsView()
    private let empty = ReferenceEmptyState()
    private let quietEmpty = UILabel()
    private let quietIcon = UIImageView()
    private var suggestionsHeight: NSLayoutConstraint?
    private var inputHeight: NSLayoutConstraint?
    private var inputMaximum: NSLayoutConstraint?
    private var unit: CGFloat = 0.57
    private var renderWide = false
    private var accent: UInt32 = 0
    private var linkActive = false
    private lazy var clear = panelButton("xmark", label: panelText("Clear")) { [weak self] in self?.clearQuery() }
    private lazy var linkButton = panelButton("link", label: panelText("Paste a link")) { [weak self] in
        guard let self else { return }
        self.view.endEditing(true)
        sb_search_paste(UIPasteboard.general.string)
        self.refresh()
    }
    private lazy var close: UIButton = {
        let control = UIButton(configuration: .plain(), primaryAction: UIAction { [weak self] _ in self?.back() })
        control.accessibilityLabel = panelText("Back")
        return control
    }()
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
        field.delegate = self
        field.returnKeyType = .search
        field.autocapitalizationType = .none
        field.clearButtonMode = .never
        field.adjustsFontForContentSizeCategory = true
        field.accessibilityLabel = panelText("Search")
        field.textColor = ReferenceAppearance.text
        field.backgroundColor = NativeStyle.color(0x221f2c)
        field.layer.borderWidth = 0.75
        field.layer.borderColor = UIColor.white.withAlphaComponent(0.13).cgColor
        field.clipsToBounds = true
        field.leftViewMode = .always
        field.rightViewMode = .always
        searchIcon.contentMode = .center
        searchIcon.tintColor = UIColor.white.withAlphaComponent(0.59)
        field.leftView = searchIcon
        clear.configuration?.contentInsets = .zero
        clear.configuration?.baseForegroundColor = ReferenceAppearance.secondary
        field.rightView = clear
        field.addAction(UIAction { [weak self] _ in self?.queryChanged() }, for: .editingChanged)
        for control in [close, linkButton] {
            control.configuration?.contentInsets = .zero
            control.configuration?.baseForegroundColor = ReferenceAppearance.text
            control.configuration?.background.backgroundColor = NativeStyle.color(0x221f2c)
            control.configuration?.background.strokeColor = UIColor.white.withAlphaComponent(0.14)
            control.configuration?.background.strokeWidth = 0.75
            control.configuration?.cornerStyle = .capsule
        }
        titleLabel.text = panelText("Search")
        titleLabel.textColor = ReferenceAppearance.text
        titleLabel.accessibilityTraits = .header
        quietEmpty.textAlignment = .center
        quietEmpty.textColor = ReferenceAppearance.secondary
        quietEmpty.numberOfLines = 0
        quietEmpty.adjustsFontForContentSizeCategory = true
        quietIcon.contentMode = .center
        quietIcon.tintColor = UIColor.white.withAlphaComponent(0.16)
        let compactEmpty = UIStackView(arrangedSubviews: [quietIcon, quietEmpty])
        compactEmpty.axis = .vertical
        compactEmpty.alignment = .center
        compactEmpty.spacing = 12
        compactEmpty.isUserInteractionEnabled = false
        empty.isUserInteractionEnabled = false
        empty.isHidden = true
        quietEmpty.isHidden = true
        quietIcon.isHidden = true
        suggestions.select = { [weak self] text in
            guard let self else { return }
            self.field.resignFirstResponder()
            sb_search_pick_text(text, 0)
            self.refresh()
        }
        let input = UIStackView(arrangedSubviews: [close, field, linkButton])
        input.spacing = 6
        input.alignment = .fill
        applyFieldScale()
        results.backgroundColor = .clear
        results.contentInsetAdjustmentBehavior = .never
        results.keyboardDismissMode = .interactive
        results.alwaysBounceVertical = true
        results.allowsFocus = true
        results.delegate = self
        configureDataSource()

        for child in [results, titleLabel, empty, compactEmpty, chrome.header, input, suggestions, chrome.tabs, notice] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        let safe = view.safeAreaLayoutGuide
        let inputWidth = input.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -24)
        inputWidth.priority = .defaultHigh
        let height = input.heightAnchor.constraint(equalToConstant: max(44, 88 * unit))
        inputHeight = height
        let maxWidth = input.widthAnchor.constraint(lessThanOrEqualToConstant: 1100 * unit)
        inputMaximum = maxWidth
        let closeWidth = close.widthAnchor.constraint(equalTo: input.heightAnchor)
        closeWidth.priority = .required - 1
        let suggestionsFit = suggestions.heightAnchor.constraint(equalToConstant: 0)
        suggestionsFit.priority = .defaultHigh
        suggestionsHeight = suggestionsFit
        let emptyWidth = empty.widthAnchor.constraint(equalTo: safe.widthAnchor, multiplier: 0.84)
        emptyWidth.priority = .defaultHigh
        let resultsToTabs = results.bottomAnchor.constraint(equalTo: chrome.tabs.topAnchor, constant: -4)
        resultsToTabs.priority = .defaultHigh
        placement = [
            input.topAnchor.constraint(equalTo: chrome.header.bottomAnchor, constant: 8),
            results.topAnchor.constraint(equalTo: input.bottomAnchor, constant: 10),
            results.bottomAnchor.constraint(lessThanOrEqualTo: view.keyboardLayoutGuide.topAnchor),
            resultsToTabs,
            suggestions.topAnchor.constraint(equalTo: input.bottomAnchor, constant: 7),
            suggestions.bottomAnchor.constraint(lessThanOrEqualTo: results.bottomAnchor, constant: -2)
        ]
        compact = [
            input.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: -10),
            results.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            results.bottomAnchor.constraint(equalTo: input.topAnchor, constant: -8),
            suggestions.bottomAnchor.constraint(equalTo: input.topAnchor, constant: -8),
            suggestions.topAnchor.constraint(greaterThanOrEqualTo: results.topAnchor)
        ]
        NSLayoutConstraint.activate(compact)
        let tabsWidth = chrome.tabs.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -24)
        tabsWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            chrome.header.topAnchor.constraint(equalTo: safe.topAnchor, constant: 4),
            chrome.header.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 8),
            chrome.header.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -8),
            input.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            maxWidth, inputWidth, height,
            titleLabel.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 16),
            titleLabel.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -16),
            titleLabel.topAnchor.constraint(equalTo: safe.topAnchor, constant: 8),
            closeWidth,
            linkButton.widthAnchor.constraint(equalTo: input.heightAnchor),
            suggestions.leadingAnchor.constraint(equalTo: input.leadingAnchor),
            suggestions.trailingAnchor.constraint(equalTo: input.trailingAnchor),
            suggestionsFit,
            empty.medallionCenterY.constraint(equalTo: results.centerYAnchor, constant: -24),
            empty.centerXAnchor.constraint(equalTo: results.centerXAnchor),
            empty.widthAnchor.constraint(lessThanOrEqualToConstant: 480), emptyWidth,
            compactEmpty.centerYAnchor.constraint(equalTo: results.centerYAnchor),
            compactEmpty.centerXAnchor.constraint(equalTo: results.centerXAnchor),
            compactEmpty.widthAnchor.constraint(lessThanOrEqualTo: results.widthAnchor, multiplier: 0.82),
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

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let scale = ReferenceAppearance.pointsPerUnit(width: view.window?.bounds.width ?? view.bounds.width)
        guard abs(unit - scale) > 0.005 else { return }
        unit = scale
        applyFieldScale()
        empty.resize(unit: unit)
        results.collectionViewLayout.invalidateLayout()
        renderedRevision = nil
    }

    private func applyFieldScale() {
        let height = max(44, 88 * unit)
        inputHeight?.constant = height
        inputMaximum?.constant = 1100 * unit
        field.layer.cornerRadius = height / 2
        field.font = ReferenceAppearance.font(30 * unit, weight: 500, textStyle: .body)
        titleLabel.font = ReferenceAppearance.font(38 * unit, weight: 800, textStyle: .title2)
        titleLabel.adjustsFontForContentSizeCategory = true
        quietEmpty.font = ReferenceAppearance.font(27 * unit, weight: 500, textStyle: .body)
        quietIcon.image = ReferenceAppearance.icon("ph_search", size: 96 * unit)
        searchIcon.image = ReferenceAppearance.icon("ph_search", size: 40 * unit)
        searchIcon.frame.size = CGSize(width: 68 * unit, height: height)
        clear.configuration?.image = ReferenceAppearance.icon("ph_x", size: 34 * unit)
        clear.frame.size = CGSize(width: max(44, 72 * unit), height: height)
        close.configuration?.image = ReferenceAppearance.icon("ph_back", size: 44 * unit, mirrored: true)
        linkButton.configuration?.image = ReferenceAppearance.icon("ph_link", size: 44 * unit)
    }

    private func clearQuery() {
        field.text = ""
        field.becomeFirstResponder()
        queryChanged()
    }

    private func queryChanged() {
        guard field.markedTextRange == nil else { return }
        sb_search_change(field.text ?? "")
        refresh()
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
            titleLabel.isHidden = wide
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
            field.accessibilityLabel = panelText("Search")
            titleLabel.text = panelText("Search")
        }
        // Leaving marked text alone keeps candidate selection and IME composition in UIKit.
        if field.markedTextRange == nil, (field.text ?? "") != query {
            field.text = query
        }
        let placeholder = panelText(state.link_hint != 0 ? "Paste a link" : "Titles, people, genres")
        if field.placeholder != placeholder { field.placeholder = placeholder }
        if consumedFocus != state.focus_request {
            let shouldFocus = consumedFocus != nil || state.focus_request != 0
            consumedFocus = state.focus_request
            if shouldFocus { field.becomeFirstResponder() }
        }

        let editing = field.isFirstResponder
        let nextAccent = sb_panel_accent()
        let activeLink = state.link != 0 || state.link_hint != 0
        let rightViewMode: UITextField.ViewMode = query.isEmpty ? .never : .always
        if field.rightViewMode != rightViewMode { field.rightViewMode = rightViewMode }
        if editing != renderedEditing || accent != nextAccent || linkActive != activeLink || renderedRevision == nil {
            let border = editing ? ReferenceAppearance.tint(nextAccent, alpha: 0.8) : UIColor.white.withAlphaComponent(0.13)
            field.layer.borderColor = border.cgColor
            linkButton.configuration?.background.strokeColor = activeLink
                ? ReferenceAppearance.tint(nextAccent, alpha: 0.8) : UIColor.white.withAlphaComponent(0.14)
            linkButton.configuration?.baseForegroundColor = activeLink ? NativeStyle.color(nextAccent) : ReferenceAppearance.text
        }
        let changedAccent = accent != nextAccent
        let changedMode = renderWide != wide
        let updateStyle = renderedRevision == nil || changedAccent || changedMode || renderedRTL != rtl
        accent = nextAccent
        if changedAccent { view.tintColor = NativeStyle.color(nextAccent) }
        linkActive = activeLink
        guard renderedRevision != state.revision || renderedEditing != editing || updateStyle || needsArtwork else { return }
        renderWide = wide
        let words: [String]
        if editing && !query.isEmpty && state.link == 0 {
            words = (0..<state.suggestions).map { panelString(sb_search_suggestion($0)) }.filter { !$0.isEmpty }
        } else {
            words = []
        }
        suggestionsHeight?.constant = suggestions.show(words, compact: !wide, unit: unit)
        renderedRevision = state.revision
        renderedEditing = editing
        renderedRTL = rtl
        var snapshot = NSDiffableDataSourceSnapshot<SearchSection, SearchRow>()
        var emptyTitle: String?
        var emptyMessage: String?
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
                return term.isEmpty ? nil : .recent(term, row)
            }
            if !recent.isEmpty {
                snapshot.appendSections([.recent])
                snapshot.appendItems(recent)
                sectionNames[.recent] = panelText("Recent")
            } else {
                emptyTitle = panelText("Search")
                emptyMessage = panelText("Films, series and people, from your addons.")
            }
        } else {
            appendCatalogs(to: &snapshot)
            if state.pending != 0 {
                snapshot.appendSections([.status])
                snapshot.appendItems([.waiting])
            } else if snapshot.sectionIdentifiers.isEmpty {
                emptyTitle = panelText("None found")
            }
        }
        let showsEmpty = emptyTitle != nil
        empty.isHidden = !wide || !showsEmpty
        quietIcon.isHidden = wide || !showsEmpty || !query.isEmpty
        quietEmpty.isHidden = wide || !showsEmpty
        quietEmpty.text = emptyMessage ?? emptyTitle
        if let emptyTitle, wide {
            empty.configure(icon: "ph_search", title: emptyTitle, message: emptyMessage, accent: accent, unit: unit)
        }
        let count = snapshot.sectionIdentifiers.filter {
            if case .catalog = $0 { return true }
            return false
        }.count
        let old = data.snapshot()
        let resetLayout = changedMode || (catalogCount > 1) != (count > 1) || old.sectionIdentifiers != snapshot.sectionIdentifiers
        catalogCount = count
        if needsArtwork || updateStyle {
            let shown = Set(old.itemIdentifiers)
            snapshot.reloadItems(snapshot.itemIdentifiers.filter { shown.contains($0) })
            needsArtwork = false
        }
        let queryChanged = previousQuery != query
        previousQuery = query
        layoutSections = snapshot.sectionIdentifiers
        if old.sectionIdentifiers != snapshot.sectionIdentifiers || old.itemIdentifiers != snapshot.itemIdentifiers || updateStyle || !snapshot.reloadedItemIdentifiers.isEmpty {
            data.apply(snapshot, animatingDifferences: false)
        }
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
        let recent = UICollectionView.CellRegistration<UICollectionViewListCell, SearchRow> { [weak self] cell, _, row in
            guard let self, case let .recent(term, _) = row else { return }
            var content = UIListContentConfiguration.cell()
            content.text = term
            content.image = ReferenceAppearance.icon("ph_search", size: 36 * self.unit)
            content.textProperties.numberOfLines = 0
            content.textProperties.font = ReferenceAppearance.font(28 * self.unit, weight: 500, textStyle: .body)
            content.imageProperties.tintColor = ReferenceAppearance.secondary
            cell.contentConfiguration = content
            cell.backgroundConfiguration = .clear()
            cell.accessibilityTraits = .button
            let remove = panelButton("xmark", label: panelText("Delete")) { [weak self] in
                sb_search_remove_recent(term)
                self?.refresh()
            }
            remove.configuration?.image = ReferenceAppearance.icon("ph_x", size: 32 * self.unit)
            remove.configuration?.baseForegroundColor = ReferenceAppearance.secondary
            cell.accessories = [.customView(configuration: .init(customView: remove, placement: .trailing()))]
        }
        let link = UICollectionView.CellRegistration<SearchLinkCell, SearchRow> { [weak self] cell, _, row in
            guard let self, case let .link(title, host) = row else { return }
            cell.render(title: title, host: host, unit: self.unit, accent: self.accent)
        }
        let waiting = UICollectionView.CellRegistration<SearchWaitingCell, SearchRow> { _, _, _ in }
        let poster = UICollectionView.CellRegistration<PosterCell, SearchPoster> { [weak self] cell, _, item in
            self?.configure(cell, poster: item)
        }
        results.register(SearchSectionHeader.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
                         withReuseIdentifier: SearchSectionHeader.identifier)
        data = UICollectionViewDiffableDataSource<SearchSection, SearchRow>(collectionView: results) {
            collection, index, row in
            switch row {
            case let .poster(item): return collection.dequeueConfiguredReusableCell(using: poster, for: index, item: item)
            case .recent: return collection.dequeueConfiguredReusableCell(using: recent, for: index, item: row)
            case .link: return collection.dequeueConfiguredReusableCell(using: link, for: index, item: row)
            case .waiting: return collection.dequeueConfiguredReusableCell(using: waiting, for: index, item: row)
            }
        }
        data.supplementaryViewProvider = { [weak self] collection, kind, index in
            guard let self, let section = self.section(at: index.section) else { return nil }
            let header = collection.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: SearchSectionHeader.identifier,
                                                                     for: index) as! SearchSectionHeader
            header.title.text = self.sectionNames[section]
            header.title.font = ReferenceAppearance.font(36 * self.unit, weight: 800, textStyle: .title2)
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
            if section == .status {
                let size = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .estimated(72))
                let item = NSCollectionLayoutItem(layoutSize: size)
                let group = NSCollectionLayoutGroup.vertical(layoutSize: size, subitems: [item])
                let section = NSCollectionLayoutSection(group: group)
                let width = environment.container.effectiveContentSize.width
                let margin = max(16, (width - 1100 * self.unit) / 2)
                section.contentInsets = .init(top: 8, leading: margin, bottom: 12, trailing: margin)
                return section
            }
            var configuration = UICollectionLayoutListConfiguration(appearance: .plain)
            configuration.backgroundColor = .clear
            if section == .recent {
                configuration.headerMode = .supplementary
                configuration.trailingSwipeActionsConfigurationProvider = { [weak self] path in
                    guard let self, case let .recent(term, _) = self.data.itemIdentifier(for: path) else { return nil }
                    let action = UIContextualAction(style: .destructive, title: panelText("Delete")) { [weak self] _, _, complete in
                        sb_search_remove_recent(term)
                        complete(true)
                        self?.refresh()
                    }
                    return UISwipeActionsConfiguration(actions: [action])
                }
            }
            let layout = NSCollectionLayoutSection.list(using: configuration, layoutEnvironment: environment)
            let width = environment.container.effectiveContentSize.width
            let margin = max(16, (width - 1100 * self.unit) / 2)
            layout.contentInsets = .init(top: 3, leading: margin, bottom: 12, trailing: margin)
            return layout
        }
    }

    private func posterSection(_ environment: NSCollectionLayoutEnvironment) -> NSCollectionLayoutSection {
        let width = environment.container.effectiveContentSize.width
        let useShelf = wide && catalogCount > 1
        let side = 200 * unit
        let margin = 28 * unit
        let gap = 14 * unit
        let section: NSCollectionLayoutSection
        if useShelf {
            let size = NSCollectionLayoutSize(widthDimension: .absolute(side), heightDimension: .absolute(side * 1.5))
            let item = NSCollectionLayoutItem(layoutSize: size)
            let group = NSCollectionLayoutGroup.horizontal(layoutSize: size, subitems: [item])
            section = NSCollectionLayoutSection(group: group)
            section.orthogonalScrollingBehavior = .continuous
            section.interGroupSpacing = gap
        } else {
            let columns = Int(max(2, ph_grid_cols()))
            let height = (width - 2 * margin - CGFloat(columns - 1) * gap) / CGFloat(columns) * 1.5
            let item = NSCollectionLayoutItem(layoutSize: .init(widthDimension: .fractionalWidth(1 / CGFloat(columns)),
                                                                heightDimension: .fractionalHeight(1)))
            let group = NSCollectionLayoutGroup.horizontal(layoutSize: .init(widthDimension: .fractionalWidth(1),
                                                                              heightDimension: .absolute(max(60, height))),
                                                            subitem: item, count: columns)
            group.interItemSpacing = .fixed(gap)
            section = NSCollectionLayoutSection(group: group)
            section.interGroupSpacing = gap
        }
        section.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: margin, bottom: 36 * unit, trailing: margin)
        section.boundarySupplementaryItems = [
            NSCollectionLayoutBoundarySupplementaryItem(layoutSize: .init(widthDimension: .fractionalWidth(1),
                                                                            heightDimension: .estimated(46)),
                                                         elementKind: UICollectionView.elementKindSectionHeader, alignment: .top)
        ]
        return section
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        sb_search_change(textField.text ?? "")
        textField.resignFirstResponder()
        sb_search_submit()
        refresh()
        return true
    }

    func textFieldDidBeginEditing(_ textField: UITextField) { refresh() }
    func textFieldDidEndEditing(_ textField: UITextField) {
        if sb_search_active() != 0 { refresh() }
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { sb_panel_activity() }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt index: IndexPath) {
        collectionView.deselectItem(at: index, animated: false)
        guard let item = data.itemIdentifier(for: index) else { return }
        switch item {
        case let .recent(text, _):
            field.resignFirstResponder()
            sb_search_pick_text(text, 1)
            refresh()
        case let .poster(poster):
            _ = open(poster, menu: false, cell: collectionView.cellForItem(at: index))
        case .link:
            field.resignFirstResponder()
            sb_search_submit()
        case .waiting:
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
