import UIKit

@MainActor
private final class LiveChannelsViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    private let chrome = NativePageChrome()
    private let notice = NativePageNotice()
    private let castTray = NativeCastTray()
    private let stage = UIStackView()
    private let previewStack = UIStackView()
    private let actions = UIStackView()
    private let compactHeader = PageHeaderOverlay()
    private let compactShade = UIView()
    private var compactConstraints: [NSLayoutConstraint] = []
    private var stageMaximum: NSLayoutConstraint?
    private var coveredHeight: CGFloat = 0
    private let channelsStack = UIStackView()
    private let video = UIView()
    private let still = UIImageView()
    private let stillName = UILabel()
    private let selectedTitle = UILabel()
    private let selectedDetail = UILabel()
    private let wordmark = UILabel()
    private let channelStatus = UILabel()
    private let ambient = CAGradientLayer()
    private let previewGradient = CAGradientLayer()
    private let checking = UIActivityIndicatorView(style: .medium)
    private let previewSpinner = UIActivityIndicatorView(style: .medium)
    private let favorite = panelButton("star", label: "") {}
    private let catalogs = UIScrollView()
    private let catalogPills = UIStackView()
    private var layoutUnit: CGFloat = 0.57
    private var previewTones: PosterArtwork.Tones?
    private let defaultTones = PosterArtwork.Tones(top: 0x2a243e, bottom: 0x100e18)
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
    private var previewChannel = ""
    private var catalogCount: Int32 = 0
    private var catalogButtons: [UIButton] = []
    private var visibleCatalog: Int32 = -1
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
        video.layer.addSublayer(previewGradient)
        previewGradient.startPoint = CGPoint(x: 0.5, y: 0)
        previewGradient.endPoint = CGPoint(x: 0.5, y: 1)
        applyPreviewTones(defaultTones)
        checking.isAccessibilityElement = false
        checking.hidesWhenStopped = true
        previewSpinner.translatesAutoresizingMaskIntoConstraints = false
        previewSpinner.hidesWhenStopped = true
        previewSpinner.isAccessibilityElement = false
        video.addSubview(previewSpinner)
        video.layer.cornerCurve = .continuous
        still.contentMode = .scaleAspectFit
        still.translatesAutoresizingMaskIntoConstraints = false
        still.isAccessibilityElement = false
        video.addSubview(still)
        stillName.translatesAutoresizingMaskIntoConstraints = false
        stillName.font = ReferenceAppearance.font(26, weight: 800, textStyle: .title2)
        stillName.textAlignment = .center
        stillName.textColor = ReferenceAppearance.text
        stillName.numberOfLines = 2
        stillName.isAccessibilityElement = false
        video.addSubview(stillName)
        let watch = UIControl()
        watch.translatesAutoresizingMaskIntoConstraints = false
        watch.isAccessibilityElement = true
        watch.accessibilityTraits = .button
        watch.accessibilityLabel = panelText("Play")
        watch.addAction(UIAction { [weak self] _ in self?.action(SB_LIVE_WATCH) }, for: .touchUpInside)
        video.addSubview(watch)
        NSLayoutConstraint.activate([
            still.widthAnchor.constraint(equalTo: video.widthAnchor, multiplier: 0.59),
            still.heightAnchor.constraint(equalTo: video.heightAnchor, multiplier: 0.60),
            still.centerXAnchor.constraint(equalTo: video.centerXAnchor),
            still.centerYAnchor.constraint(equalTo: video.centerYAnchor),
            stillName.leadingAnchor.constraint(equalTo: video.leadingAnchor, constant: 18),
            stillName.trailingAnchor.constraint(equalTo: video.trailingAnchor, constant: -18),
            stillName.centerYAnchor.constraint(equalTo: video.centerYAnchor),
            previewSpinner.centerXAnchor.constraint(equalTo: video.centerXAnchor),
            previewSpinner.bottomAnchor.constraint(equalTo: video.bottomAnchor, constant: -16),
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
        let name = UIStackView(arrangedSubviews: [selectedTitle, channelStatus, checking])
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
        [text, play, favorite].forEach(actions.addArrangedSubview)
        actions.alignment = .center
        actions.spacing = 6
        for button in [play, favorite] {
            button.configuration?.contentInsets = .zero
            button.widthAnchor.constraint(equalTo: button.heightAnchor).isActive = true
            button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        }
        favorite.configuration?.background.backgroundColor = UIColor.white.withAlphaComponent(0.07)
        favorite.configuration?.background.strokeColor = UIColor.white.withAlphaComponent(0.11)
        favorite.configuration?.background.strokeWidth = 0.75
        favorite.configuration?.cornerStyle = .capsule

        previewStack.axis = .vertical
        previewStack.spacing = 7
        previewStack.addArrangedSubview(wordmark)
        previewStack.addArrangedSubview(video)
        previewStack.addArrangedSubview(actions)
        channelsStack.axis = .vertical
        channelsStack.spacing = 8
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
        stage.addArrangedSubview(channelsStack)
        compactHeader.clipsToBounds = true
        compactShade.isUserInteractionEnabled = false
        compactShade.backgroundColor = NativeStyle.color(0x0a090f)
        compactShade.alpha = 0
        compactHeader.addSubview(compactShade)
        compactHeader.addSubview(previewStack)
        compactHeader.addSubview(catalogs)
        for item in [previewStack, catalogs] { item.translatesAutoresizingMaskIntoConstraints = false }
        compactConstraints = [
            previewStack.topAnchor.constraint(equalTo: compactHeader.topAnchor),
            previewStack.leadingAnchor.constraint(equalTo: compactHeader.leadingAnchor),
            previewStack.trailingAnchor.constraint(equalTo: compactHeader.trailingAnchor),
            catalogs.topAnchor.constraint(equalTo: previewStack.bottomAnchor, constant: 9),
            catalogs.leadingAnchor.constraint(equalTo: compactHeader.leadingAnchor),
            catalogs.trailingAnchor.constraint(equalTo: compactHeader.trailingAnchor)
        ]
        NSLayoutConstraint.activate(compactConstraints)
        previewStack.bringSubviewToFront(video)
        previewHeight = video.heightAnchor.constraint(equalToConstant: 120)
        previewHeight?.isActive = true
        splitWidth = previewStack.widthAnchor.constraint(equalTo: stage.widthAnchor, multiplier: 0.46)
        splitHeight = channelsStack.heightAnchor.constraint(equalTo: stage.heightAnchor)
        grid.backgroundColor = .clear
        grid.contentInsetAdjustmentBehavior = .never
        grid.allowsFocus = true
        grid.dataSource = self
        grid.delegate = self
        grid.register(LiveChannelCell.self, forCellWithReuseIdentifier: LiveChannelCell.identifier)
        grid.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(holdChannel(_:))))

        for child in [stage, compactHeader, chrome.header, chrome.tabs, loading, notice, castTray] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        let safe = view.safeAreaLayoutGuide
        let tabWidth = chrome.tabs.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -16)
        tabWidth.priority = .defaultHigh
        let fullWidth = stage.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -24)
        fullWidth.priority = .defaultHigh
        let stageMaximum = stage.widthAnchor.constraint(lessThanOrEqualToConstant: 1800 * layoutUnit)
        self.stageMaximum = stageMaximum
        NSLayoutConstraint.activate([
            chrome.header.topAnchor.constraint(equalTo: safe.topAnchor, constant: 3),
            chrome.header.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 8),
            chrome.header.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -8),
            stage.topAnchor.constraint(equalTo: chrome.header.bottomAnchor, constant: 4),
            stage.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            stageMaximum, fullWidth,
            compactHeader.topAnchor.constraint(equalTo: stage.topAnchor),
            compactHeader.bottomAnchor.constraint(equalTo: stage.bottomAnchor),
            compactHeader.leadingAnchor.constraint(equalTo: stage.leadingAnchor),
            compactHeader.trailingAnchor.constraint(equalTo: stage.trailingAnchor),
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
            stageMaximum?.constant = 1800 * nextUnit
            wordmark.font = ReferenceAppearance.font(54 * nextUnit, weight: 900, textStyle: .largeTitle)
            selectedTitle.font = ReferenceAppearance.font(42 * nextUnit, weight: 800, textStyle: .title2)
            selectedDetail.font = ReferenceAppearance.font(22 * nextUnit, weight: 600, textStyle: .footnote)
            if let layout = grid.collectionViewLayout as? UICollectionViewFlowLayout {
                layout.minimumInteritemSpacing = 14 * nextUnit
                layout.minimumLineSpacing = 14 * nextUnit
            }
            grid.collectionViewLayout.invalidateLayout()
            if catalogCount > 0 { showCatalogs(catalogCount) }
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ambient.frame = view.bounds
        previewGradient.frame = video.bounds
        CATransaction.commit()
        let nextSplit = frame.width >= 680 && frame.width > frame.height * 1.15
        if split != nextSplit { rearrange(split: nextSplit) }
        let contentWidth = max(0, min(frame.width - 24, 1800 * layoutUnit))
        let width = contentWidth * (split ? 0.46 : 1)
        let height = max(54, min(width * 9 / 16, frame.height * (split ? 0.45 : 0.40)))
        if previewHeight?.constant != height { previewHeight?.constant = height }
        if !split {
            let inset = catalogs.center.y + catalogs.bounds.height / 2 + 8
            if inset > 0, abs(grid.contentInset.top - inset) > 0.5 {
                let offset = grid.contentOffset.y + grid.contentInset.top
                grid.contentInset.top = inset
                grid.verticalScrollIndicatorInsets.top = inset
                grid.contentOffset.y = offset - inset
            }
            positionCompactHeader()
        }
    }

    private func rearrange(split: Bool) {
        let visibleOffset = max(0, grid.contentOffset.y + grid.adjustedContentInset.top)
        self.split = split
        compactHeader.isHidden = split
        NSLayoutConstraint.deactivate(compactConstraints)
        splitHeight?.isActive = false
        splitWidth?.isActive = false
        previewStack.removeFromSuperview()
        catalogs.removeFromSuperview()
        previewStack.transform = .identity
        actions.transform = .identity
        actions.alpha = 1
        catalogs.transform = .identity
        if split {
            stage.axis = .horizontal
            stage.alignment = .top
            stage.insertArrangedSubview(previewStack, at: 0)
            channelsStack.insertArrangedSubview(catalogs, at: 0)
            splitHeight?.isActive = true
            splitWidth?.isActive = true
            grid.contentInset.top = 0
            grid.verticalScrollIndicatorInsets.top = 0
        } else {
            stage.axis = .vertical
            stage.alignment = .fill
            compactHeader.addSubview(previewStack)
            compactHeader.addSubview(catalogs)
            NSLayoutConstraint.activate(compactConstraints)
        }
        grid.setContentOffset(CGPoint(x: 0, y: visibleOffset - grid.adjustedContentInset.top), animated: false)
        grid.collectionViewLayout.invalidateLayout()
    }

    private func positionCompactHeader() {
        let position = max(0, grid.contentOffset.y + grid.adjustedContentInset.top)
        let titleHeight = wordmark.bounds.height + previewStack.spacing
        let infoHeight = actions.bounds.height + previewStack.spacing
        let titleMove = min(titleHeight, position)
        let infoMove = min(infoHeight, max(0, position - titleHeight))
        previewStack.transform = CGAffineTransform(translationX: 0, y: -titleMove)
        actions.transform = CGAffineTransform(translationX: 0, y: -infoMove)
        actions.alpha = 1 - min(1, infoMove / max(1, infoHeight))
        catalogs.transform = CGAffineTransform(translationX: 0, y: -(titleMove + infoMove))
        coveredHeight = catalogs.center.y + catalogs.bounds.height / 2 + 3 - titleMove - infoMove
        compactShade.frame = CGRect(x: 0, y: 0, width: compactHeader.bounds.width, height: max(0, coveredHeight))
        compactShade.alpha = min(0.96, infoMove / max(1, infoHeight))
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        if scrollView === grid && !split { positionCompactHeader() }
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { sb_panel_activity() }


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
        catalogCount = state.tabs
        let listChanged = state.revision != revision || Int(state.count) != count
        let tabChanged = state.tab != currentTab
        let hasPreviousTab = currentTab >= 0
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
            if tabChanged {
                let offset = max(0, grid.contentOffset.y + grid.adjustedContentInset.top)
                let prefix = wordmark.bounds.height + actions.bounds.height + 2 * previewStack.spacing
                let pinned = !split && hasPreviousTab ? min(offset, prefix) : 0
                grid.setContentOffset(CGPoint(x: 0, y: pinned - grid.adjustedContentInset.top), animated: false)
            }
        }
        if count == 0 { loading.startAnimating() } else { loading.stopAnimating() }
        showSelected(sb_live_channel(revision, 0, -1), preview: state.preview != 0)
        if state.preview != 0 && video.window != nil { sb_live_preview_host(Unmanaged.passUnretained(video).toOpaque()) }
        else { sb_live_preview_host(nil) }
        let top = grid.contentOffset.y + (split ? 0 : coveredHeight)
        let visible = grid.indexPathsForVisibleItems.compactMap { index -> Int32? in
            guard let cell = grid.cellForItem(at: index), cell.frame.maxY > top else { return nil }
            if let cell = cell as? LiveChannelCell { configure(cell, index: Int32(index.item)) }
            return Int32(index.item)
        }
        visible.withUnsafeBufferPointer { sb_live_probe(revision, 0, $0.baseAddress, $0.count) }
        castTray.update()
        notice.update()
    }

    private func showCatalogs(_ tabCount: Int32) {
        let count = max(0, Int(tabCount))
        while catalogButtons.count > count { catalogButtons.removeLast().removeFromSuperview() }
        while catalogButtons.count < count {
            let index = Int32(catalogButtons.count)
            let button = UIButton(configuration: .plain(), primaryAction: UIAction { [weak self] _ in
                guard let self else { return }
                sb_live_select_tab(self.revision, 0, index)
                self.nextUpdate = 0
                self.update()
            })
            catalogButtons.append(button)
            catalogPills.addArrangedSubview(button)
        }
        for (position, button) in catalogButtons.enumerated() {
            let index = Int32(position)
            let tab = sb_live_tab(revision, index)
            let title = "\(panelString(tab.name))  \(Int(tab.count).formatted())"
            let selected = index == currentTab
            var configuration = ReferenceAppearance.pill(title, unit: layoutUnit)
            configuration.background.backgroundColor = selected ? ReferenceAppearance.tint(sb_panel_accent(), alpha: 0.48)
                : UIColor.white.withAlphaComponent(0.052)
            button.configuration = configuration
            if selected { button.accessibilityTraits.insert(.selected) }
            else { button.accessibilityTraits.remove(.selected) }
        }
        catalogs.isHidden = tabCount <= 0
        if visibleCatalog != currentTab, catalogButtons.indices.contains(Int(currentTab)) {
            visibleCatalog = currentTab
            catalogs.layoutIfNeeded()
            let button = catalogButtons[Int(currentTab)]
            catalogs.scrollRectToVisible(button.convert(button.bounds, to: catalogs).insetBy(dx: -12, dy: 0),
                                         animated: !UIAccessibility.isReduceMotionEnabled)
        }
    }

    private func showSelected(_ channel: SBChannelTile, preview: Bool) {
        let title = panelString(channel.name)
        let id = panelString(channel.id)
        let onAir = channel.reach > 0 || channel.playing != 0
        let status = onAir ? panelText("LIVE") : channel.reach < 0 ? panelText("Off air") : ""
        let detail = panelString(channel.catalog)
        let badge = status.isEmpty ? "" : "  \(status)  "
        if channelStatus.text != badge {
            channelStatus.text = badge
            channelStatus.accessibilityLabel = status
            channelStatus.isHidden = status.isEmpty
            channelStatus.backgroundColor = onAir ? NativeStyle.color(0xd52a2a)
                : UIColor.white.withAlphaComponent(0.10)
        }
        if !id.isEmpty && channel.reach == 0 && !onAir {
            if !checking.isAnimating { checking.startAnimating() }
        } else { checking.stopAnimating() }
        if channel.tuning != 0 && !preview {
            if !previewSpinner.isAnimating { previewSpinner.startAnimating() }
        } else { previewSpinner.stopAnimating() }
        if selectedTitle.text != title { selectedTitle.text = title }
        if selectedDetail.text != detail { selectedDetail.text = detail }
        let pinned = channel.favorite != 0
        let name = panelText(pinned ? "Remove from favorites" : "Add to favorites")
        if favorite.accessibilityLabel != name {
            favorite.accessibilityLabel = name
            favorite.configuration?.image = ReferenceAppearance.icon("star", size: 23)
            favorite.configuration?.baseForegroundColor = pinned ? NativeStyle.color(sb_panel_accent()) : ReferenceAppearance.text
            favorite.configuration?.background.backgroundColor = pinned
                ? ReferenceAppearance.tint(sb_panel_accent(), alpha: 0.36) : UIColor.white.withAlphaComponent(0.07)
        }
        favorite.isEnabled = !title.isEmpty
        still.isHidden = preview
        if stillName.text != title { stillName.text = title }
        stillName.isHidden = preview || still.image != nil
        previewGradient.isHidden = preview
        let url = panelString(channel.artwork)
        if previewArt != url || previewChannel != id {
            previewArt = url
            previewChannel = id
            still.image = nil
            applyPreviewTones(defaultTones)
            artRequest?.cancel()
            artRequest = artwork.request(poster: url, backdrop: "", pixels: 320, channelTones: true) { [weak self] result in
                guard let self, self.previewArt == url, self.previewChannel == id else { return }
                self.still.image = result?.image
                self.stillName.isHidden = self.previewGradient.isHidden || result != nil
                self.applyPreviewTones(result?.tones ?? self.defaultTones)
            }
        }
    }

    private func applyPreviewTones(_ tones: PosterArtwork.Tones) {
        guard previewTones != tones else { return }
        previewTones = tones
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ambient.colors = [ReferenceAppearance.tint(tones.top, alpha: 0.45).cgColor,
                          ReferenceAppearance.tint(tones.top, alpha: 0).cgColor]
        previewGradient.colors = [NativeStyle.color(tones.top).cgColor, NativeStyle.color(tones.bottom).cgColor]
        CATransaction.commit()
    }

    private func configure(_ cell: LiveChannelCell, index: Int32) {
        let channel = sb_live_channel(revision, 0, index)
        let model = LiveChannelCell.Model(name: panelString(channel.name), artwork: panelString(channel.artwork),
                                         reach: channel.reach, selected: selectedIndex == index,
                                         favorite: channel.favorite != 0, playing: channel.playing != 0,
                                         accent: sb_panel_accent())
        cell.render(model, unit: layoutUnit, artwork: artwork)
        let shownRevision = revision
        if cell.accessibilityCustomActions == nil || cell.accessibilityIdentifier != "\(shownRevision)/\(index)" {
            cell.accessibilityIdentifier = "\(shownRevision)/\(index)"
            cell.accessibilityCustomActions = [UIAccessibilityCustomAction(name: panelText("Menu")) { [weak self, weak cell] _ in
                guard let self, let cell, self.revision == shownRevision else { return false }
                self.action(SB_LIVE_MENU, index, relative: self.relative(cell))
                return true
            }]
        }
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: LiveChannelCell.identifier, for: indexPath) as! LiveChannelCell
        configure(cell, index: Int32(indexPath.item))
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didEndDisplaying cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
        (cell as? LiveChannelCell)?.stopArtwork()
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
        let line = ReferenceAppearance.font(23 * layoutUnit, weight: 700, textStyle: .footnote).lineHeight
        return CGSize(width: width, height: floor(width * 9.0 / 16.0) + line + 10)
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

    func scrollTop(animated: Bool) {
        grid.setContentOffset(CGPoint(x: 0, y: -grid.adjustedContentInset.top),
                              animated: animated && !UIAccessibility.isReduceMotionEnabled)
    }

    func pause() {
        sb_live_preview_host(nil)
        artRequest?.cancel()
        previewArt = ""
        previewChannel = ""
        still.image = nil
        grid.visibleCells.compactMap { $0 as? LiveChannelCell }.forEach { $0.stopArtwork() }
        castTray.pause()
        nextUpdate = 0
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
