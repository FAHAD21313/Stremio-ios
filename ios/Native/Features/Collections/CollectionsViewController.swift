import UIKit

private final class CollectionPageLayout: UICollectionViewFlowLayout {
    override var flipsHorizontallyInOppositeLayoutDirection: Bool { true }

    override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool {
        collectionView?.bounds.width != newBounds.width
    }
}

@MainActor
private final class CollectionPartCell: ArtworkListCell {
    struct Actions: Equatable {
        let watched: Bool
        let canDownload: Bool
        let downloadReady: Bool
        let stored: Bool
    }

    var actions: Actions?
}

@MainActor
private final class CollectionsViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    private let chrome = NativePageChrome()
    private let tray = NativeCastTray(frame: .zero)
    private let notice = NativePageNotice()
    private let status = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let artwork = PosterArtwork()
    private let layout = CollectionPageLayout()
    private lazy var grid = UICollectionView(frame: .zero, collectionViewLayout: layout)
    private var state = SBCollectionsState()
    private var header = CollectionPageHeader.Model()
    private let sizingHeader = CollectionPageHeader(frame: .zero)
    private var expanded = false
    private var nextRead: CFTimeInterval = 0
    private var posterURL = [CChar](repeating: 0, count: 1200)
    private var backdropURL = [CChar](repeating: 0, count: 1200)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.overrideUserInterfaceStyle = .dark
        view.backgroundColor = ReferenceAppearance.page
        grid.backgroundColor = .clear
        grid.contentInsetAdjustmentBehavior = .never
        grid.alwaysBounceVertical = true
        grid.allowsFocus = true
        grid.delegate = self
        grid.dataSource = self
        grid.register(PosterCell.self, forCellWithReuseIdentifier: PosterCell.identifier)
        grid.register(CollectionPartCell.self, forCellWithReuseIdentifier: "collection-part")
        grid.register(CollectionPageHeader.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
                      withReuseIdentifier: "collection-header")
        grid.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(hold(_:))))
        let secondary = UITapGestureRecognizer(target: self, action: #selector(hold(_:)))
        secondary.buttonMaskRequired = .secondary
        grid.addGestureRecognizer(secondary)

        status.textColor = .secondaryLabel
        status.textAlignment = .center
        status.font = .preferredFont(forTextStyle: .footnote)
        status.adjustsFontForContentSizeCategory = true
        status.numberOfLines = 0
        let feedback = UIStackView(arrangedSubviews: [spinner, status])
        feedback.axis = .vertical
        feedback.spacing = 4
        let footer = UIStackView(arrangedSubviews: [tray, chrome.tabs])
        footer.axis = .vertical
        footer.spacing = 5
        let safe = view.safeAreaLayoutGuide
        for child in [chrome.header, feedback, grid, footer, notice] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        let footerWidth = footer.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -24)
        footerWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            chrome.header.topAnchor.constraint(equalTo: safe.topAnchor, constant: 4),
            chrome.header.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 8),
            chrome.header.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -8),
            feedback.topAnchor.constraint(equalTo: chrome.header.bottomAnchor, constant: 3),
            feedback.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            feedback.widthAnchor.constraint(lessThanOrEqualTo: safe.widthAnchor, multiplier: 0.85),
            grid.topAnchor.constraint(equalTo: feedback.bottomAnchor, constant: 4),
            grid.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            grid.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            grid.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -4),
            footer.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -4),
            footer.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            footer.widthAnchor.constraint(lessThanOrEqualToConstant: 610), footerWidth,
            notice.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -5),
            notice.centerXAnchor.constraint(equalTo: footer.centerXAnchor),
            notice.widthAnchor.constraint(equalTo: footer.widthAnchor, multiplier: 0.92),
            notice.heightAnchor.constraint(greaterThanOrEqualToConstant: 38)
        ])
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        artwork.clear()
        tray.clearArtwork()
    }

    func refresh(force: Bool = false) {
        loadViewIfNeeded()
        chrome.showSidebar(sb_sidebar_available() != 0)
        chrome.updateDownloadActivity()
        tray.update()
        notice.update()
        let now = CACurrentMediaTime()
        guard force || now >= nextRead else { return }
        nextRead = now + 0.35
        var url = [CChar](repeating: 0, count: 1200)
        let snapshot = sb_collections_state(&url, 1200)
        let opened = state.session != snapshot.session
        let changed = state.revision != snapshot.revision
        state = snapshot
        if opened {
            expanded = false
            view.semanticContentAttribute = i18n_rtl() != 0 ? .forceRightToLeft : .forceLeftToRight
            chrome.updateLabels()
        }
        chrome.title.text = panelString(state.title)
        chrome.title.isHidden = state.collection != 0
        let pending = state.pending != 0 || state.pending_open != 0
        if pending { if !spinner.isAnimating { spinner.startAnimating() } }
        else if spinner.isAnimating { spinner.stopAnimating() }
        status.text = !pending && state.count == 0 ? panelText(state.person != 0 ? "No films found for this person" : "None found") : nil
        status.isHidden = status.text == nil
        let model = CollectionPageHeader.Model(
            title: panelString(state.title), imageURL: panelString(url), summary: panelString(state.subtitle), overview: panelString(state.overview),
            watched: state.watched == 0 ? "" : panelCountedText("{n} of {m} watched", ("n", Int(state.watched)), ("m", Int(state.count))),
            play: panelString(state.play_title), progress: state.play_progress,
            collection: state.collection != 0, person: state.person != 0, expanded: expanded,
            inLibrary: state.all_library != 0, allWatched: state.all_watched != 0, downloaded: state.all_downloaded != 0
        )
        if header != model {
            let needsLayout = header.layoutChanged(comparedTo: model)
            header = model
            for case let view as CollectionPageHeader in grid.visibleSupplementaryViews(ofKind: UICollectionView.elementKindSectionHeader) {
                configure(view)
            }
            if needsLayout { layout.invalidateLayout() }
        }
        if changed || opened {
            grid.reloadData()
            if opened { grid.setContentOffset(.zero, animated: false) }
        } else {
            for path in grid.indexPathsForVisibleItems {
                if let row = grid.cellForItem(at: path) as? CollectionPartCell { configure(row, at: path, contentOnly: true) }
                if let card = grid.cellForItem(at: path) as? PosterCell, let model = readCard(at: path) {
                    card.updateBadges(model.card, accent: view.tintColor)
                }
            }
        }
    }

    func pause() { nextRead = 0 }

    func scrollTop() {
        grid.setContentOffset(.zero, animated: !UIAccessibility.isReduceMotionEnabled)
    }

    private func configure(_ view: CollectionPageHeader) {
        view.prepareLayout(width: grid.bounds.width, viewport: self.view.bounds.size)
        view.show(header, artwork: artwork) { [weak self] command in
            guard let self else { return }
            if let command { self.perform(command, at: nil) }
            else { self.expanded.toggle(); self.refresh(force: true) }
        }
    }

    private func readCard(at index: IndexPath) -> SBCollectionsCard? {
        var card = SBCollectionsCard()
        let capacity = posterURL.count
        guard sb_collections_card(state.revision, Int32(index.item), &card, &posterURL, &backdropURL, capacity) != 0 else { return nil }
        return card
    }

    private func configure(_ cell: CollectionPartCell, at index: IndexPath, contentOnly: Bool = false) {
        guard let card = readCard(at: index) else { return }
        var content = UIListContentConfiguration.subtitleCell()
        content.text = panelString(card.card.title)
        content.textProperties.font = .preferredFont(forTextStyle: .headline)
        content.textProperties.numberOfLines = 0
        let part = panelCountedText("Part {n}", ("n", index.item + 1))
        let year = panelString(card.year)
        let left = card.minutes_left.isFinite && card.minutes_left > 0 && card.card.watched == 0 && card.card.progress > 0.01
            ? panelCountedText("{m} min left", ("m", max(1, Int(min(99_999, card.minutes_left).rounded())))) : ""
        let stats = [part, year, left, card.from != 0 ? panelString(card.source_label) : ""].filter { !$0.isEmpty }
        content.secondaryText = stats.joined(separator: " · ")
        content.secondaryTextProperties.numberOfLines = 0
        content.secondaryTextProperties.font = .preferredFont(forTextStyle: .footnote)
        content.imageProperties.maximumSize = CGSize(width: 52, height: 72)
        content.imageProperties.reservedLayoutSize = CGSize(width: 52, height: 72)
        content.imageProperties.cornerRadius = 6
        content.image = UIImage(systemName: "film")
        cell.show(panelString(posterURL), in: content, using: artwork)
        let progress = card.card.watched == 0 && card.card.progress > 0.01 && card.card.progress < 0.97 ? card.card.progress : nil
        cell.showProgress(progress)
        let downloadReady = card.download_state < 0 || card.download_state == SB_DL_FAILED || card.download_state == SB_DL_NOSTREAM
        let stored = card.download_state == SB_DL_DONE || card.download_state == SB_DL_INPACK
        let actions = CollectionPartCell.Actions(watched: card.card.watched != 0, canDownload: card.can_download != 0,
                                                  downloadReady: downloadReady, stored: stored)
        if contentOnly && cell.actions == actions { return }
        cell.actions = actions
        var buttons: [UIView] = []
        if actions.canDownload {
            let label = stored ? panelText("Downloaded") : downloadReady ? panelText("Download") : panelText("Downloading")
            let button = panelButton(stored ? "checkmark.circle" : downloadReady ? "arrow.down.to.line" : "arrow.down.circle",
                                     label: label) { [weak self] in self?.perform(SB_COLLECTION_ROW_DOWNLOAD, at: index) }
            button.isEnabled = downloadReady
            buttons.append(button)
        }
        let viewed = actions.watched
        buttons.append(panelButton(viewed ? "checkmark.circle.fill" : "eye", label: panelText(viewed ? "Watched" : "Mark as watched")) {
            [weak self] in self?.perform(SB_COLLECTION_ROW_WATCHED, at: index)
        })
        let controls = UIStackView(arrangedSubviews: buttons)
        controls.alignment = .center
        cell.accessories = [.customView(configuration: .init(customView: controls, placement: .trailing()))]
        cell.accessibilityCustomActions = [UIAccessibilityCustomAction(name: panelText("More options")) { [weak self] _ in
            self?.perform(SB_COLLECTION_MENU, at: index)
            return self != nil
        }]
    }

    private func perform(_ command: Int, at index: IndexPath?) {
        guard let host = parent?.view, host.bounds.width > 0, host.bounds.height > 0 else { return }
        let cell = index.flatMap { grid.cellForItem(at: $0) }
        let rect = cell.map { $0.convert($0.bounds, to: host) } ?? .zero
        sb_collections_action(state.revision, Int32(index?.item ?? -1), Int32(command),
                              Float(rect.minX / host.bounds.width), Float(rect.minY / host.bounds.height),
                              Float(rect.width / host.bounds.width), Float(rect.height / host.bounds.height))
        nextRead = 0
    }

    @objc private func hold(_ gesture: UIGestureRecognizer) {
        guard gesture.state == .began || (gesture is UITapGestureRecognizer && gesture.state == .ended),
              let path = grid.indexPathForItem(at: gesture.location(in: grid)) else { return }
        perform(SB_COLLECTION_MENU, at: path)
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { Int(state.count) }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt index: IndexPath) -> UICollectionViewCell {
        if state.collection != 0 {
            let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "collection-part", for: index)
            if let cell = cell as? CollectionPartCell { configure(cell, at: index) }
            return cell
        }
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: PosterCell.identifier, for: index)
        if let cell = cell as? PosterCell, let card = readCard(at: index) {
            cell.configure(title: panelString(card.card.title), card: card.card, accent: view.tintColor)
            cell.request = artwork.request(poster: panelString(posterURL), backdrop: panelString(backdropURL), pixels: 340) {
                [weak cell] result in cell?.apply(result)
            }
            cell.accessibilityCustomActions = [UIAccessibilityCustomAction(name: panelText("More options")) { [weak self] _ in
                self?.perform(SB_COLLECTION_MENU, at: index)
                return self != nil
            }]
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt index: IndexPath) {
        collectionView.deselectItem(at: index, animated: true)
        perform(SB_COLLECTION_OPEN, at: index)
    }

    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String,
                        at index: IndexPath) -> UICollectionReusableView {
        let view = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "collection-header", for: index)
        if let view = view as? CollectionPageHeader { configure(view) }
        return view
    }

    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout, sizeForItemAt index: IndexPath) -> CGSize {
        let width = collectionView.bounds.width
        let text = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        let count = state.collection != 0 ? (width >= 740 && !text ? 2 : 1) : max(2, Int(width / 135))
        let side = max(1, floor((width - 20 - CGFloat(count - 1) * 10) / CGFloat(count)))
        return CGSize(width: side, height: state.collection != 0 ? (text ? 172 : 102) : side * 1.5)
    }

    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout,
                        referenceSizeForHeaderInSection section: Int) -> CGSize {
        guard header.collection || header.person && !header.imageURL.isEmpty else { return .zero }
        let width = collectionView.bounds.width
        guard width > 0 else { return .zero }
        sizingHeader.prepareLayout(width: width, viewport: view.bounds.size)
        sizingHeader.show(header, artwork: nil, action: nil)
        let size = sizingHeader.systemLayoutSizeFitting(CGSize(width: width, height: 0),
            withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
        return CGSize(width: width, height: ceil(size.height))
    }

    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout, insetForSectionAt section: Int)
        -> UIEdgeInsets { UIEdgeInsets(top: 4, left: 10, bottom: 20, right: 10) }

    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout,
                        minimumLineSpacingForSectionAt section: Int) -> CGFloat { 10 }
    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout,
                        minimumInteritemSpacingForSectionAt section: Int) -> CGFloat { 10 }
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { sb_panel_activity() }
}

@MainActor @_cdecl("sb_native_collections_create")
func createCollections() -> UnsafeMutableRawPointer { Unmanaged.passRetained(CollectionsViewController()).toOpaque() }

@MainActor @_cdecl("sb_native_collections_update")
func updateCollections(_ address: UnsafeMutableRawPointer) {
    Unmanaged<CollectionsViewController>.fromOpaque(address).takeUnretainedValue().refresh()
}

@MainActor @_cdecl("sb_native_collections_pause")
func pauseCollections(_ address: UnsafeMutableRawPointer) {
    Unmanaged<CollectionsViewController>.fromOpaque(address).takeUnretainedValue().pause()
}

@MainActor @_cdecl("sb_native_collections_scroll_top")
func collectionsScrollTop(_ address: UnsafeMutableRawPointer) {
    Unmanaged<CollectionsViewController>.fromOpaque(address).takeUnretainedValue().scrollTop()
}
