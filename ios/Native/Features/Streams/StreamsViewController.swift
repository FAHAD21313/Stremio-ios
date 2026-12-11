import UIKit

@MainActor
private final class StreamsViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private struct Addon: Equatable {
        let name: String
        let count: Int
        let selected: Bool
    }

    private let shade = UIControl()
    private let panel = ReferenceGlass.sheet()
    private let heading = UILabel()
    private let episode = UILabel()
    private let status = UILabel()
    private let logo = UIImageView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let watched = UIButton(type: .system)
    private let cast = UIButton(type: .system)
    private let addons = UIStackView()
    private let tabs = UIScrollView()
    private let results = UITableView(frame: .zero, style: .plain)
    private let empty = UILabel()
    private let placeholders = UIStackView()
    private var headerTop: NSLayoutConstraint?
    private var panelBottom: NSLayoutConstraint?
    private var logoHeight: NSLayoutConstraint?
    private var unit: CGFloat = 0.57
    private let notice = NativePageNotice()
    private let artwork = PosterArtwork()
    private var artRequest: Operation?
    private var artURL = ""
    private var state = SBStreamsState()
    private var addonModels: [Addon] = []
    private var rows: [Int32] = []
    private var nextRead: CFTimeInterval = 0
    private var beganAt: CFTimeInterval = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        view.overrideUserInterfaceStyle = .dark
        view.accessibilityViewIsModal = true
        shade.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        shade.isAccessibilityElement = false
        shade.addAction(UIAction { _ in sb_native_sheet_close() }, for: .touchUpInside)
        panel.isUserInteractionEnabled = true
        let close = panelButton("xmark.circle.fill", label: panelText("Close")) { sb_native_sheet_close() }
        close.configuration?.image = ReferenceAppearance.icon("ph_x", size: 24)
        close.configuration?.baseForegroundColor = ReferenceAppearance.text
        cast.setImage(ReferenceAppearance.icon("ph_cast", size: 26) ?? UIImage(systemName: "airplay.video"), for: .normal)
        cast.tintColor = ReferenceAppearance.text
        cast.backgroundColor = UIColor.white.withAlphaComponent(0.065)
        cast.layer.borderWidth = 0.75
        cast.layer.borderColor = UIColor.white.withAlphaComponent(0.115).cgColor
        cast.layer.cornerRadius = 22
        cast.heightAnchor.constraint(equalToConstant: 44).isActive = true
        cast.accessibilityLabel = panelText("Cast to TV")
        cast.widthAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        cast.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            sb_streams_native_cast(self.state.session)
        }, for: .touchUpInside)
        watched.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            sb_streams_native_watched(self.state.session)
            self.refresh(opened: false, force: true)
        }, for: .touchUpInside)
        watched.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        configure(heading, font: .title2, color: .label)
        heading.accessibilityTraits = .header
        configure(episode, font: .subheadline, color: .secondaryLabel)
        configure(status, font: .footnote, color: .secondaryLabel)
        logo.contentMode = .scaleAspectFit
        logo.isAccessibilityElement = true
        logo.accessibilityTraits = .header
        let logoHeight = logo.heightAnchor.constraint(equalToConstant: 58)
        logoHeight.priority = .defaultHigh
        logoHeight.isActive = true
        self.logoHeight = logoHeight
        logo.isHidden = true

        let name = UIStackView(arrangedSubviews: [heading, logo])
        name.axis = .vertical
        name.distribution = .fill
        heading.textAlignment = .center
        let top = UIStackView(arrangedSubviews: [close, name, cast])
        top.alignment = .center
        heading.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let metadata = UIStackView(arrangedSubviews: [episode, watched])
        metadata.alignment = .center
        metadata.spacing = 8
        episode.setContentHuggingPriority(.defaultLow, for: .horizontal)
        watched.setContentCompressionResistancePriority(.required, for: .horizontal)
        let statusLine = UIStackView(arrangedSubviews: [spinner, status])
        statusLine.alignment = .center
        statusLine.spacing = 6
        let header = UIStackView(arrangedSubviews: [top, metadata, statusLine, tabs])
        header.axis = .vertical
        header.spacing = 6
        header.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(swipedHeader(_:))))

        tabs.showsHorizontalScrollIndicator = false
        addons.spacing = 6
        addons.translatesAutoresizingMaskIntoConstraints = false
        tabs.addSubview(addons)
        NSLayoutConstraint.activate([
            tabs.heightAnchor.constraint(equalToConstant: 44),
            addons.leadingAnchor.constraint(equalTo: tabs.contentLayoutGuide.leadingAnchor),
            addons.trailingAnchor.constraint(equalTo: tabs.contentLayoutGuide.trailingAnchor),
            addons.topAnchor.constraint(equalTo: tabs.contentLayoutGuide.topAnchor),
            addons.bottomAnchor.constraint(equalTo: tabs.contentLayoutGuide.bottomAnchor),
            addons.heightAnchor.constraint(equalTo: tabs.frameLayoutGuide.heightAnchor)
        ])

        results.estimatedRowHeight = 110
        results.backgroundColor = .clear
        results.separatorStyle = .none
        results.contentInset.bottom = 10
        configure(empty, font: .body, color: .secondaryLabel)
        empty.textAlignment = .natural
        empty.text = panelText("Nothing from this addon.")
        empty.isHidden = true
        placeholders.axis = .vertical
        placeholders.spacing = 6
        placeholders.isAccessibilityElement = false
        for _ in 0..<3 {
            let card = UIView()
            card.layer.cornerRadius = 12
            card.backgroundColor = UIColor.white.withAlphaComponent(0.045)
            card.heightAnchor.constraint(equalToConstant: 62).isActive = true
            placeholders.addArrangedSubview(card)
        }
        results.dataSource = self
        results.delegate = self
        results.allowsFocus = true
        results.register(StreamCardCell.self, forCellReuseIdentifier: "stream")
        for child in [shade, panel] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        for child in [header, results, placeholders, empty, notice] {
            child.translatesAutoresizingMaskIntoConstraints = false
            panel.addSubview(child)
        }
        let safe = view.safeAreaLayoutGuide
        let fitWidth = panel.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -12)
        fitWidth.priority = .defaultHigh
        let topConstraint = panel.topAnchor.constraint(equalTo: safe.topAnchor, constant: 16)
        let bottomConstraint = panel.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -8)
        headerTop = topConstraint
        panelBottom = bottomConstraint
        NSLayoutConstraint.activate([
            shade.leadingAnchor.constraint(equalTo: view.leadingAnchor), shade.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            shade.topAnchor.constraint(equalTo: view.topAnchor), shade.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            panel.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            topConstraint, bottomConstraint,
            panel.widthAnchor.constraint(lessThanOrEqualToConstant: 740), fitWidth,
            header.topAnchor.constraint(equalTo: panel.topAnchor, constant: 4),
            header.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 12),
            header.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -12),
            results.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 5),
            results.leadingAnchor.constraint(equalTo: panel.leadingAnchor),
            results.trailingAnchor.constraint(equalTo: panel.trailingAnchor),
            results.bottomAnchor.constraint(equalTo: panel.bottomAnchor),
            results.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            placeholders.topAnchor.constraint(equalTo: results.topAnchor, constant: 3),
            placeholders.leadingAnchor.constraint(equalTo: results.leadingAnchor, constant: 12),
            placeholders.trailingAnchor.constraint(equalTo: results.trailingAnchor, constant: -12),
            empty.topAnchor.constraint(equalTo: results.topAnchor, constant: 15),
            empty.leadingAnchor.constraint(equalTo: results.leadingAnchor, constant: 16),
            empty.trailingAnchor.constraint(equalTo: results.trailingAnchor, constant: -16),
            notice.centerXAnchor.constraint(equalTo: panel.centerXAnchor),
            notice.widthAnchor.constraint(equalTo: panel.widthAnchor, multiplier: 0.8),
            notice.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -8),
            notice.heightAnchor.constraint(greaterThanOrEqualToConstant: 38)
        ])
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let scale = ReferenceAppearance.pointsPerUnit(width: view.window?.bounds.width ?? view.bounds.width)
        let top = view.bounds.height < 420 ? 9 : max(16, 60 * scale)
        if headerTop?.constant != top { headerTop?.constant = top }
        let bottom: CGFloat = view.traitCollection.horizontalSizeClass == .regular ? -14 : -7
        if panelBottom?.constant != bottom { panelBottom?.constant = bottom }
        guard abs(unit - scale) > 0.005 else { return }
        unit = scale
        applyTypography()
        addonModels = []
        updateAddons()
        results.reloadData()
    }

    override func accessibilityPerformEscape() -> Bool {
        sb_native_sheet_close()
        return true
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        artwork.clear()
    }

    func refresh(opened: Bool, force: Bool = false) {
        loadViewIfNeeded()
        notice.update()
        let now = CACurrentMediaTime()
        guard opened || force || now >= nextRead else { return }
        nextRead = now + 0.18
        var url = [CChar](repeating: 0, count: 1200)
        let next = sb_streams_native_state(&url, 1200)
        let isNew = opened || state.session != next.session
        let moved = state.selected != next.selected
        let oldSelected = state.selected
        let refreshControls = isNew || state.watched != next.watched || state.cast != next.cast
        let changedRows = isNew || moved || state.revision != next.revision
        state = next
        if isNew {
            beganAt = now
            view.semanticContentAttribute = i18n_rtl() != 0 ? .forceRightToLeft : .forceLeftToRight
            tabs.setContentOffset(.zero, animated: false)
            if opened && !UIAccessibility.isReduceMotionEnabled {
                panel.transform = CGAffineTransform(translationX: 0, y: 26)
                UIView.animate(withDuration: 0.22, delay: 0, options: .curveEaseOut) { self.panel.transform = .identity }
            }
        }
        heading.text = panelString(state.title)
        let lines = [state.download != 0 ? panelText("Choose what to download") : "", panelString(state.episode)]
        let subtitle = lines.filter { !$0.isEmpty }.joined(separator: " · ")
        episode.text = subtitle
        episode.isHidden = subtitle.isEmpty
        if refreshControls { applyTypography() }
        updateLogo(panelString(url))
        updateAddons()
        if changedRows {
            var indices = [Int32](repeating: 0, count: 400)
            let count = sb_streams_native_rows(&indices, 400)
            rows = Array(indices.prefix(Int(count)))
            results.reloadData()
            if isNew || moved { results.setContentOffset(.zero, animated: false) }
            if moved && !isNew && !UIAccessibility.isReduceMotionEnabled {
                let rtl = view.effectiveUserInterfaceLayoutDirection == .rightToLeft
                let sign: CGFloat = (state.selected > oldSelected) != rtl ? 1 : -1
                results.transform = CGAffineTransform(translationX: sign * 32 * unit, y: 0)
                results.alpha = 0.42
                UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) { [self] in
                    results.transform = .identity
                    results.alpha = 1
                }
            }
        }
        if state.done == 0 {
            if !spinner.isAnimating { spinner.startAnimating() }
            if now - beganAt >= 1.2 && state.pending > 0 {
                status.text = state.pending == 1 ? panelText("1 add-on left")
                    : panelText("{n} add-ons left").replacingOccurrences(of: "{n}", with: state.pending.formatted())
            } else {
                status.text = nil
            }
        } else {
            spinner.stopAnimating()
            status.text = nil
        }
        status.isHidden = status.text == nil
        empty.isHidden = !rows.isEmpty || state.done == 0
        placeholders.isHidden = !rows.isEmpty || state.done != 0
        if opened { UIAccessibility.post(notification: .screenChanged, argument: heading) }
    }

    func pause() {
        nextRead = 0
        artRequest?.cancel()
        artRequest = nil
        artURL = ""
        logo.image = nil
        logo.isHidden = true
        heading.isHidden = false
        panel.transform = .identity
        results.transform = .identity
        results.alpha = 1
    }

    private func applyTypography() {
        heading.font = ReferenceAppearance.font(46 * unit, weight: 800, textStyle: .title2)
        episode.font = ReferenceAppearance.font(23 * unit, weight: 600, textStyle: .subheadline)
        status.font = ReferenceAppearance.font(21 * unit, weight: 600, textStyle: .footnote)
        logoHeight?.constant = (state.watched >= 0 ? 92.0 : 120.0) * unit
        watched.isHidden = state.watched < 0
        if state.watched >= 0 {
            let marked = state.watched > 0
            var appearance = ReferenceAppearance.pill(panelText(marked ? "Watched" : "Mark as watched"), unit: unit,
                icon: ReferenceAppearance.icon(marked ? "ph_check" : "eye", size: 28 * unit))
            appearance.background.backgroundColor = marked ? NativeStyle.color(sb_panel_accent()) : UIColor.white.withAlphaComponent(0.09)
            watched.configuration = appearance
        }
        let connected = state.cast == 3
        cast.setImage(ReferenceAppearance.icon(connected ? "ph_cast_on" : "ph_cast", size: 36 * unit), for: .normal)
        cast.alpha = state.cast == 0 ? 0.5 : 1
        cast.accessibilityValue = connected ? panelText("Connected") : nil
    }

    private func configure(_ label: UILabel, font: UIFont.TextStyle, color: UIColor) {
        label.font = .preferredFont(forTextStyle: font)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = color
        label.numberOfLines = 0
    }

    private func updateLogo(_ url: String) {
        guard url != artURL else { return }
        artURL = url
        artRequest?.cancel()
        logo.isHidden = true
        heading.isHidden = false
        artRequest = artwork.request(poster: url, backdrop: "", pixels: 360) { [weak self] result in
            guard let self, self.artURL == url else { return }
            self.logo.image = result?.image
            self.logo.accessibilityLabel = self.heading.text
            self.logo.isHidden = result == nil
            self.heading.isHidden = result != nil
        }
    }

    private func updateAddons() {
        var sources = [SBStreamAddon](repeating: SBStreamAddon(), count: 12)
        let count = sb_streams_native_addons(&sources, 12)
        let models = sources.prefix(Int(count)).map {
            Addon(name: panelString($0.name), count: Int($0.count), selected: $0.selected != 0)
        }
        tabs.isHidden = models.isEmpty
        guard addonModels != models else { return }
        addonModels = models
        addons.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (index, addon) in models.enumerated() {
            let unit = ReferenceAppearance.pointsPerUnit(width: view.window?.bounds.width ?? view.bounds.width)
            var config = ReferenceAppearance.pill("\(addon.name)  \(addon.count.formatted())", selected: addon.selected, unit: unit)
            if addon.selected {
                config.background.backgroundColor = ReferenceAppearance.tint(sb_panel_accent(), alpha: 0.85)
                config.baseForegroundColor = ReferenceAppearance.text
            }
            let button = UIButton(configuration: config, primaryAction: UIAction { [weak self] _ in
                guard let self else { return }
                sb_streams_native_select(self.state.session, Int32(index))
                self.refresh(opened: false, force: true)
            })
            if addon.selected { button.accessibilityTraits.insert(.selected) }
            addons.addArrangedSubview(button)
        }
    }

    @objc private func swipedHeader(_ gesture: UIPanGestureRecognizer) {
        guard gesture.state == .ended else { return }
        let shift = gesture.translation(in: panel)
        if shift.y > 75 && shift.y > abs(shift.x) { sb_native_sheet_close() }
    }

    private func stream(at index: IndexPath) -> SBStreamRow? {
        guard rows.indices.contains(index.row) else { return nil }
        var stream = SBStreamRow()
        guard sb_streams_native_row(state.session, rows[index.row], &stream) != 0 else { return nil }
        return stream
    }

    private func externalTitle() -> String {
        panelText(state.external_player != 0 ? "Play in your player" : "Play in another app")
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows.count }

    func tableView(_ tableView: UITableView, cellForRowAt index: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "stream", for: index) as! StreamCardCell
        guard var stream = stream(at: index) else { return cell }
        let name = withUnsafeBytes(of: &stream.name) { panelString($0.bindMemory(to: CChar.self).baseAddress) }
        let detail = withUnsafeBytes(of: &stream.title) { panelString($0.bindMemory(to: CChar.self).baseAddress) }
        let stats = withUnsafeBytes(of: &stream.stats) { panelString($0.bindMemory(to: CChar.self).baseAddress) }
        let session = state.session
        let row = stream.row
        cell.render(title: name, description: detail, metrics: stats, p2p: stream.p2p != 0,
                    best: stream.best != 0, accent: sb_panel_accent(), unit: unit, externalTitle: externalTitle()) {
            sb_streams_native_action(session, row, Int32(SB_STREAM_EXTERNAL))
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt index: IndexPath) {
        tableView.deselectRow(at: index, animated: true)
        if rows.indices.contains(index.row) { sb_streams_native_action(state.session, rows[index.row], Int32(SB_STREAM_PLAY)) }
    }

    func tableView(_ tableView: UITableView, contextMenuConfigurationForRowAt index: IndexPath,
                   point: CGPoint) -> UIContextMenuConfiguration? {
        guard let stream = stream(at: index) else { return nil }
        let session = state.session
        let downloadMode = state.download != 0
        let external = externalTitle()
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in
            func item(_ title: String, _ symbol: String, _ command: Int) -> UIAction {
                UIAction(title: title, image: UIImage(systemName: symbol)) { _ in
                    sb_streams_native_action(session, stream.row, Int32(command))
                }
            }
            var actions = [
                item(panelText(downloadMode ? "Download" : "Play"), downloadMode ? "arrow.down.to.line" : "play",
                     SB_STREAM_PLAY),
                item(external, "arrow.up.right.square", SB_STREAM_EXTERNAL),
                UIAction(title: panelText(stream.p2p != 0 ? "Copy magnet link" : "Copy link"),
                         image: UIImage(systemName: "link")) { _ in
                    var link = [CChar](repeating: 0, count: 3000)
                    if sb_streams_native_link(session, stream.row, &link, 3000) != 0 {
                        UIPasteboard.general.string = panelString(link)
                        sb_streams_native_copied()
                    }
                }
            ]
            if !downloadMode { actions.append(item(panelText("Download"), "arrow.down.to.line", SB_STREAM_DOWNLOAD)) }
            return UIMenu(children: actions)
        }
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { sb_panel_activity() }
}

@MainActor @_cdecl("sb_native_streams_create")
func createStreams() -> UnsafeMutableRawPointer {
    Unmanaged.passRetained(StreamsViewController()).toOpaque()
}

@MainActor @_cdecl("sb_native_streams_update")
func updateStreams(_ address: UnsafeMutableRawPointer, _ opened: Int32) {
    Unmanaged<StreamsViewController>.fromOpaque(address).takeUnretainedValue().refresh(opened: opened != 0)
}

@MainActor @_cdecl("sb_native_streams_pause")
func pauseStreams(_ address: UnsafeMutableRawPointer) {
    Unmanaged<StreamsViewController>.fromOpaque(address).takeUnretainedValue().pause()
}
