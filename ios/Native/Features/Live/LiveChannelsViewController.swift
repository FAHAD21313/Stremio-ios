import UIKit

@MainActor
private final class LiveChannelsViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    private let chrome = NativePageChrome()
    private let notice = NativePageNotice()
    private let castTray = NativeCastTray()
    private let stage = UIStackView()
    private let previewStack = UIStackView()
    private let channelsStack = UIStackView()
    private let video = UIView()
    private let still = UIImageView()
    private let selectedTitle = UILabel()
    private let selectedDetail = UILabel()
    private let wordmark = UILabel()
    private let channelStatus = UILabel()
    private let ambient = CAGradientLayer()
    private let favorite = panelButton("star", label: "") {}
    private let catalogs = UIScrollView()
    private let catalogPills = UIStackView()
    private var layoutUnit: CGFloat = 0.57
    private var backdropColor: UInt32?
    private let loading = UIActivityIndicatorView(style: .medium)
    private let artwork = PosterArtwork()
    private let grid = UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewFlowLayout())
    private var previewHeight: NSLayoutConstraint?
    private var splitWidth: NSLayoutConstraint?
    private var splitHeight: NSLayoutConstraint?
    private var revision: UInt32 = 0
    private var count = 0
    private var selectedIndex: Int32 = -1
    private var currentTab: Int32 = -1
    private var nextUpdate: CFTimeInterval = 0
    private var previewArt = ""
    private var artRequest: Operation?
    private var split = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.overrideUserInterfaceStyle = .dark
        view.backgroundColor = NativeStyle.color(0x0a090f)
        chrome.title.isHidden = true
        ambient.startPoint = CGPoint(x: 0.5, y: 0)
        ambient.endPoint = CGPoint(x: 0.5, y: 0.72)
        view.layer.insertSublayer(ambient, at: 0)
        wordmark.font = ReferenceAppearance.font(30, weight: 900, textStyle: .largeTitle)
        wordmark.adjustsFontSizeToFitWidth = true
        wordmark.minimumScaleFactor = 0.5
        wordmark.accessibilityTraits = .header
        wordmark.textColor = .white
        channelStatus.font = ReferenceAppearance.font(10, weight: 800, textStyle: .caption2)
        channelStatus.textAlignment = .center
        channelStatus.textColor = .white
        channelStatus.clipsToBounds = true
        channelStatus.isHidden = true
        channelStatus.layer.cornerRadius = 9
        channelStatus.heightAnchor.constraint(greaterThanOrEqualToConstant: 18).isActive = true
        channelStatus.setContentCompressionResistancePriority(.required, for: .horizontal)
        view.tintColor = UIColor(red: 0.77, green: 0.69, blue: 1, alpha: 1)

        video.backgroundColor = .black
        video.clipsToBounds = true
        video.layer.cornerRadius = 14
        video.layer.cornerCurve = .continuous
        still.contentMode = .scaleAspectFit
        still.translatesAutoresizingMaskIntoConstraints = false
        still.isAccessibilityElement = false
        video.addSubview(still)
        let watch = UIControl()
        watch.translatesAutoresizingMaskIntoConstraints = false
        watch.accessibilityTraits = .button
        watch.accessibilityLabel = panelText("Play")
        watch.addAction(UIAction { [weak self] _ in self?.action(SB_LIVE_WATCH) }, for: .touchUpInside)
        video.addSubview(watch)
        NSLayoutConstraint.activate([
            still.widthAnchor.constraint(equalTo: video.widthAnchor, multiplier: 0.59),
            still.heightAnchor.constraint(equalTo: video.heightAnchor, multiplier: 0.60),
            still.centerXAnchor.constraint(equalTo: video.centerXAnchor),
            still.centerYAnchor.constraint(equalTo: video.centerYAnchor),
            watch.leadingAnchor.constraint(equalTo: video.leadingAnchor),
            watch.trailingAnchor.constraint(equalTo: video.trailingAnchor),
            watch.topAnchor.constraint(equalTo: video.topAnchor),
            watch.bottomAnchor.constraint(equalTo: video.bottomAnchor)
        ])
        for (label, style) in [(selectedTitle, UIFont.TextStyle.headline), (selectedDetail, UIFont.TextStyle.footnote)] {
            label.font = .preferredFont(forTextStyle: style)
            label.adjustsFontForContentSizeCategory = true
            label.numberOfLines = 2
        }
        selectedDetail.textColor = .secondaryLabel
        let name = UIStackView(arrangedSubviews: [selectedTitle, channelStatus])
        name.spacing = 6
        name.alignment = .center
        let text = UIStackView(arrangedSubviews: [name, selectedDetail])
        text.axis = .vertical
        text.spacing = 3
        favorite.addAction(UIAction { [weak self] _ in self?.action(SB_LIVE_FAVORITE) }, for: .touchUpInside)
        let play = panelButton("play.fill", label: panelText("Play")) { [weak self] in self?.action(SB_LIVE_WATCH) }
        play.configuration?.image = ReferenceAppearance.icon("p_play", size: 25)
        play.configuration?.background.backgroundColor = ReferenceAppearance.text
        play.configuration?.baseForegroundColor = ReferenceAppearance.page
        play.configuration?.cornerStyle = .capsule
        let actions = UIStackView(arrangedSubviews: [text, favorite, play])
        actions.alignment = .center
        actions.spacing = 4

        previewStack.axis = .vertical
        previewStack.spacing = 7
        previewStack.addArrangedSubview(wordmark)
        previewStack.addArrangedSubview(video)
        previewStack.addArrangedSubview(actions)
        channelsStack.axis = .vertical
        channelsStack.spacing = 8
        channelsStack.addArrangedSubview(catalogs)
        channelsStack.addArrangedSubview(grid)
        catalogs.showsHorizontalScrollIndicator = false
        catalogs.contentInsetAdjustmentBehavior = .never
        catalogPills.spacing = 6
        catalogPills.translatesAutoresizingMaskIntoConstraints = false
        catalogs.addSubview(catalogPills)
        let pillsHeight = catalogPills.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        pillsHeight.priority = .defaultHigh
        NSLayoutConstraint.activate([
            pillsHeight,
            catalogPills.heightAnchor.constraint(equalTo: catalogs.frameLayoutGuide.heightAnchor),
            catalogPills.topAnchor.constraint(equalTo: catalogs.contentLayoutGuide.topAnchor),
            catalogPills.bottomAnchor.constraint(equalTo: catalogs.contentLayoutGuide.bottomAnchor),
            catalogPills.leadingAnchor.constraint(equalTo: catalogs.contentLayoutGuide.leadingAnchor),
            catalogPills.trailingAnchor.constraint(equalTo: catalogs.contentLayoutGuide.trailingAnchor)
        ])
        stage.axis = .vertical
        stage.spacing = 10
        stage.addArrangedSubview(previewStack)
        stage.addArrangedSubview(channelsStack)
        previewHeight = video.heightAnchor.constraint(equalToConstant: 120)
        previewHeight?.isActive = true
        splitWidth = previewStack.widthAnchor.constraint(equalTo: stage.widthAnchor, multiplier: 0.44)
        splitHeight = channelsStack.heightAnchor.constraint(equalTo: stage.heightAnchor)
        grid.backgroundColor = .clear
        grid.contentInsetAdjustmentBehavior = .never
        grid.allowsFocus = true
        grid.dataSource = self
        grid.delegate = self
        grid.register(LiveChannelCell.self, forCellWithReuseIdentifier: LiveChannelCell.identifier)
        grid.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(holdChannel(_:))))

        for child in [chrome.header, stage, chrome.tabs, loading, notice, castTray] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        let safe = view.safeAreaLayoutGuide
        let tabWidth = chrome.tabs.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -16)
        tabWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            chrome.header.topAnchor.constraint(equalTo: safe.topAnchor, constant: 3),
            chrome.header.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 8),
            chrome.header.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -8),
            stage.topAnchor.constraint(equalTo: chrome.header.bottomAnchor, constant: 4),
            stage.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 12),
            stage.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -12),
            stage.bottomAnchor.constraint(equalTo: chrome.tabs.topAnchor, constant: -8),
            chrome.tabs.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -4),
            chrome.tabs.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            chrome.tabs.widthAnchor.constraint(lessThanOrEqualToConstant: 630),
            tabWidth,
            loading.centerXAnchor.constraint(equalTo: grid.centerXAnchor),
            loading.centerYAnchor.constraint(equalTo: grid.centerYAnchor),
            notice.leadingAnchor.constraint(equalTo: chrome.tabs.leadingAnchor),
            notice.trailingAnchor.constraint(equalTo: chrome.tabs.trailingAnchor),
            notice.bottomAnchor.constraint(equalTo: castTray.topAnchor, constant: -6),
            notice.heightAnchor.constraint(greaterThanOrEqualToConstant: 38),
            castTray.leadingAnchor.constraint(equalTo: chrome.tabs.leadingAnchor),
            castTray.trailingAnchor.constraint(equalTo: chrome.tabs.trailingAnchor),
            castTray.bottomAnchor.constraint(equalTo: chrome.tabs.topAnchor, constant: -7)
        ])
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let frame = view.safeAreaLayoutGuide.layoutFrame
        let nextUnit = ReferenceAppearance.pointsPerUnit(width: view.window?.bounds.width ?? view.bounds.width)
        if abs(nextUnit - layoutUnit) > 0.005 {
            layoutUnit = nextUnit
            wordmark.font = ReferenceAppearance.font(54 * nextUnit, weight: 900, textStyle: .largeTitle)
            selectedTitle.font = ReferenceAppearance.font(42 * nextUnit, weight: 800, textStyle: .title2)
            selectedDetail.font = ReferenceAppearance.font(22 * nextUnit, weight: 600, textStyle: .footnote)
            if let layout = grid.collectionViewLayout as? UICollectionViewFlowLayout {
                layout.minimumInteritemSpacing = 14 * nextUnit
                layout.minimumLineSpacing = 14 * nextUnit
            }
            grid.collectionViewLayout.invalidateLayout()
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ambient.frame = view.bounds
        CATransaction.commit()
        let nextSplit = frame.width >= 680 && frame.width > frame.height * 1.15
        if split != nextSplit {
            split = nextSplit
            stage.axis = split ? .horizontal : .vertical
            stage.alignment = split ? .top : .fill
            splitHeight?.isActive = split
            splitWidth?.isActive = split
            grid.collectionViewLayout.invalidateLayout()
        }
        let width = max(0, (frame.width - 24) * (split ? 0.44 : 1))
        let height = max(54, min(width * 9 / 16, frame.height * (split ? 0.45 : 0.40)))
        if previewHeight?.constant != height { previewHeight?.constant = height }
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        let expand = view.bounds.height > view.bounds.width && size.width > size.height
        super.viewWillTransition(to: size, with: coordinator)
        grid.collectionViewLayout.invalidateLayout()
        if expand && sb_live_preview_should_expand() != 0 { action(SB_LIVE_WATCH) }
    }

    override func accessibilityPerformEscape() -> Bool {
        sb_panel_navigate(Int32(SB_NAV_BACK), 0)
        return true
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        artwork.clear()
    }

    func update() {
        chrome.showSidebar(sb_sidebar_available() != 0)
        chrome.updateDownloadActivity()
        let frame = relative(video)
        if frame.width > 0 && frame.height > 0 {
            sb_live_preview(Float(frame.minX), Float(frame.minY), Float(frame.width), Float(frame.height))
        }
        let now = CACurrentMediaTime()
        guard now >= nextUpdate else { return }
        nextUpdate = now + 0.25
        let state = sb_live_grid(0)
        let listChanged = state.revision != revision || Int(state.count) != count
        let tabChanged = state.tab != currentTab
        revision = state.revision
        count = Int(state.count)
        selectedIndex = state.selected
        currentTab = state.tab

        if listChanged || tabChanged {
            view.semanticContentAttribute = i18n_rtl() != 0 ? .forceRightToLeft : .forceLeftToRight
            chrome.updateLabels()
            let translated = panelText("All channels")
            wordmark.text = translated.utf8.allSatisfy { $0 < 128 } ? translated.uppercased() : translated
            showCatalogs(state.tabs)
            grid.reloadData()
            if tabChanged { scrollTop(animated: false) }
        }
        if count == 0 { loading.startAnimating() } else { loading.stopAnimating() }
        let tint = sb_panel_accent()
        if backdropColor != tint {
            backdropColor = tint
            ambient.colors = [ReferenceAppearance.tint(tint, alpha: 0.40).cgColor, ReferenceAppearance.tint(tint, alpha: 0).cgColor]
        }
        showSelected(sb_live_channel(revision, 0, -1), preview: state.preview != 0)
        if state.preview != 0 && video.window != nil { sb_live_preview_host(Unmanaged.passUnretained(video).toOpaque()) }
        else { sb_live_preview_host(nil) }
        let visible = grid.indexPathsForVisibleItems.map { Int32($0.item) }
        for index in grid.indexPathsForVisibleItems {
            if let cell = grid.cellForItem(at: index) as? LiveChannelCell { configure(cell, index: Int32(index.item)) }
        }
        visible.withUnsafeBufferPointer { sb_live_probe(revision, 0, $0.baseAddress, $0.count) }
        castTray.update()
        notice.update()
    }

    private func showCatalogs(_ tabCount: Int32) {
        let displayedRevision = revision
        let before = catalogs.contentOffset
        catalogPills.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for index in 0..<max(0, tabCount) {
            let tab = sb_live_tab(displayedRevision, index)
            let title = "\(panelString(tab.name))  \(Int(tab.count).formatted())"
            let selected = index == currentTab
            var configuration = ReferenceAppearance.pill(title, unit: layoutUnit)
            if selected { configuration.background.backgroundColor = ReferenceAppearance.tint(sb_panel_accent(), alpha: 0.74) }
            let button = UIButton(configuration: configuration, primaryAction: UIAction { [weak self] _ in
                sb_live_select_tab(displayedRevision, 0, index)
                self?.nextUpdate = 0
                self?.update()
            })
            if selected { button.accessibilityTraits.insert(.selected) }
            catalogPills.addArrangedSubview(button)
        }
        catalogs.isHidden = tabCount <= 0
        catalogs.setContentOffset(before, animated: false)
    }

    private func showSelected(_ channel: SBChannelTile, preview: Bool) {
        let title = panelString(channel.name)
        let status = channel.reach > 0 ? panelText("LIVE") : channel.reach < 0 ? panelText("Off air") : ""
        let detail = panelString(channel.catalog)
        let badge = status.isEmpty ? "" : "  \(status)  "
        if channelStatus.text != badge {
            channelStatus.text = badge
            channelStatus.accessibilityLabel = status
            channelStatus.isHidden = status.isEmpty
            channelStatus.backgroundColor = channel.reach > 0 ? NativeStyle.color(0xd52a2a)
                : UIColor.white.withAlphaComponent(0.13)
        }
        if selectedTitle.text != title { selectedTitle.text = title }
        if selectedDetail.text != detail { selectedDetail.text = detail }
        let pinned = channel.favorite != 0
        let symbol = pinned ? "star.fill" : "star"
        let name = panelText(pinned ? "Remove from favorites" : "Add to favorites")
        if favorite.accessibilityLabel != name {
            favorite.accessibilityLabel = name
            favorite.configuration?.image = UIImage(systemName: symbol)
        }
        favorite.isEnabled = !title.isEmpty
        still.isHidden = preview
        let url = panelString(channel.artwork)
        if previewArt != url {
            previewArt = url
            still.image = nil
            artRequest?.cancel()
            artRequest = artwork.request(poster: url, backdrop: "", pixels: 320) { [weak self] result in
                if self?.previewArt == url { self?.still.image = result?.image }
            }
        }
    }

    private func configure(_ cell: LiveChannelCell, index: Int32) {
        let channel = sb_live_channel(revision, 0, index)
        let status = channel.reach > 0 ? panelText("LIVE") : channel.reach < 0 ? panelText("Off air") : ""
        cell.update(name: panelString(channel.name), url: panelString(channel.artwork), status: status,
                    selected: selectedIndex == index, favorite: channel.favorite != 0, artwork: artwork)
        let shownRevision = revision
        cell.accessibilityCustomActions = [UIAccessibilityCustomAction(name: panelText("Menu")) { [weak self, weak cell] _ in
            guard let self, let cell, self.revision == shownRevision else { return false }
            self.action(SB_LIVE_MENU, index, relative: self.relative(cell))
            return true
        }]
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: LiveChannelCell.identifier, for: indexPath) as! LiveChannelCell
        configure(cell, index: Int32(indexPath.item))
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        action(SB_LIVE_SELECT, Int32(indexPath.item))
    }

    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        let available = max(64, collectionView.bounds.width)
        let units = available / layoutUnit
        let columns = units >= 1300 ? 6 : units >= 1050 ? 5 : units >= 860 ? 4 : units >= 520 ? 3 : 2
        let width = floor((available - CGFloat(columns - 1) * 14 * layoutUnit) / CGFloat(columns))
        return CGSize(width: width, height: floor(width * 0.56) + UIFont.preferredFont(forTextStyle: .footnote).lineHeight * 2 + 9)
    }

    @objc private func holdChannel(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, let path = grid.indexPathForItem(at: gesture.location(in: grid)),
              let cell = grid.cellForItem(at: path) else { return }
        action(SB_LIVE_MENU, Int32(path.item), relative: relative(cell))
    }

    private func action(_ action: Int, _ index: Int32 = -1, relative frame: CGRect = .zero) {
        sb_live_action(revision, 0, Int32(action), index, Float(frame.minX), Float(frame.minY), Float(frame.width), Float(frame.height))
        nextUpdate = 0
        if sb_live_grid_active() != 0 { update() }
    }

    private func relative(_ item: UIView) -> CGRect {
        guard let root = parent?.view, root.bounds.width > 0, root.bounds.height > 0 else { return .zero }
        let rect = item.convert(item.bounds, to: root)
        return CGRect(x: rect.minX / root.bounds.width, y: rect.minY / root.bounds.height,
                      width: rect.width / root.bounds.width, height: rect.height / root.bounds.height)
    }

    func scrollTop(animated: Bool) { grid.setContentOffset(.zero, animated: animated) }

    func pause() {
        sb_live_preview_host(nil)
        artRequest?.cancel()
        previewArt = ""
        still.image = nil
        grid.visibleCells.compactMap { $0 as? LiveChannelCell }.forEach { $0.stopArtwork() }
        castTray.pause()
        nextUpdate = 0
    }
}

@MainActor
private final class LiveChannelCell: UICollectionViewCell {
    static let identifier = "Live channel"
    private let artworkView = UIImageView()
    private let title = UILabel()
    private let badge = UILabel()
    private var artRequest: Operation?
    private var url = ""

    override init(frame: CGRect) {
        super.init(frame: frame)
        artworkView.backgroundColor = NativeStyle.surface
        artworkView.contentMode = .scaleAspectFit
        artworkView.layer.cornerRadius = 10
        artworkView.clipsToBounds = true
        title.font = .preferredFont(forTextStyle: .footnote)
        title.numberOfLines = 2
        title.adjustsFontForContentSizeCategory = true
        badge.font = .preferredFont(forTextStyle: .caption2)
        badge.adjustsFontForContentSizeCategory = true
        badge.textColor = .white
        badge.backgroundColor = UIColor.black.withAlphaComponent(0.8)
        badge.layer.cornerRadius = 5
        badge.clipsToBounds = true
        isAccessibilityElement = true
        for child in [artworkView, title, badge] {
            child.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(child)
        }
        NSLayoutConstraint.activate([
            artworkView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            artworkView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            artworkView.topAnchor.constraint(equalTo: contentView.topAnchor),
            artworkView.heightAnchor.constraint(equalTo: artworkView.widthAnchor, multiplier: 0.56),
            title.topAnchor.constraint(equalTo: artworkView.bottomAnchor, constant: 4),
            title.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 2),
            title.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -2),
            badge.leadingAnchor.constraint(equalTo: artworkView.leadingAnchor, constant: 4),
            badge.topAnchor.constraint(equalTo: artworkView.topAnchor, constant: 4),
            badge.trailingAnchor.constraint(lessThanOrEqualTo: artworkView.trailingAnchor, constant: -4)
        ])
    }

    required init?(coder: NSCoder) { nil }

    override func prepareForReuse() {
        super.prepareForReuse()
        stopArtwork()
        accessibilityCustomActions = nil
    }

    func stopArtwork() {
        artRequest?.cancel()
        artRequest = nil
        url = ""
        artworkView.image = nil
    }

    func update(name: String, url next: String, status: String, selected: Bool, favorite: Bool, artwork: PosterArtwork) {
        if title.text != name { title.text = name }
        let tag = [status, favorite ? "★" : ""].filter { !$0.isEmpty }.joined(separator: " · ")
        if badge.text != tag { badge.text = tag; badge.isHidden = tag.isEmpty }
        if artworkView.layer.borderWidth != (selected ? 2 : 0) {
            artworkView.layer.borderWidth = selected ? 2 : 0
            artworkView.layer.borderColor = tintColor.cgColor
        }
        accessibilityLabel = name
        accessibilityValue = [status, favorite ? panelText("Favorites") : ""].filter { !$0.isEmpty }.joined(separator: " · ")
        accessibilityTraits = selected ? [.button, .selected] : .button
        guard url != next else { return }
        stopArtwork()
        url = next
        artRequest = artwork.request(poster: next, backdrop: "", pixels: 256) { [weak self] result in
            if self?.url == next { self?.artworkView.image = result?.image }
        }
    }
}

@MainActor @_cdecl("sb_native_live_create")
func createNativeLive() -> UnsafeMutableRawPointer {
    Unmanaged.passRetained(LiveChannelsViewController()).toOpaque()
}

@MainActor @_cdecl("sb_native_live_update")
func updateNativeLive(_ view: UnsafeMutableRawPointer) {
    Unmanaged<LiveChannelsViewController>.fromOpaque(view).takeUnretainedValue().update()
}

@MainActor @_cdecl("sb_native_live_pause")
func pauseNativeLive(_ view: UnsafeMutableRawPointer) {
    Unmanaged<LiveChannelsViewController>.fromOpaque(view).takeUnretainedValue().pause()
}

@MainActor @_cdecl("sb_native_live_scroll_top")
func scrollTopNativeLive(_ view: UnsafeMutableRawPointer) {
    Unmanaged<LiveChannelsViewController>.fromOpaque(view).takeUnretainedValue().scrollTop(animated: true)
}
