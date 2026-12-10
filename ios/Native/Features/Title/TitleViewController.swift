import UIKit

@MainActor
private final class TitleViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private enum Section { case cast, episodes, scores, comments }
    private let chrome = NativePageChrome()
    private let tray = NativeCastTray(frame: .zero)
    private let notice = NativePageNotice()
    private let table = UITableView(frame: .zero, style: .insetGrouped)
    private let header = TitleHeaderView(frame: .zero)
    private let artwork = PosterArtwork()
    private var state = SBTitleState()
    private var reviews = SBTitleReviews()
    private var sections: [Section] = []
    private var revealed: Set<String> = []
    private var refreshAfter: CFTimeInterval = 0
    private var jumpToReviews = false
    private var restoreOffset: CGFloat?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.overrideUserInterfaceStyle = .dark
        view.backgroundColor = ReferenceAppearance.page
        chrome.title.isHidden = true
        table.backgroundColor = .clear
        table.alwaysBounceVertical = true
        table.contentInsetAdjustmentBehavior = .never
        table.estimatedRowHeight = 78
        table.delegate = self
        table.dataSource = self
        table.allowsFocus = true
        table.register(TitleRowCell.self, forCellReuseIdentifier: "title-row")
        header.layoutChanged = { [weak self] in self?.fitHeader() }
        table.tableHeaderView = header
        let footer = UIStackView(arrangedSubviews: [tray, chrome.tabs])
        footer.axis = .vertical
        footer.spacing = 5
        for child in [chrome.header, table, footer, notice] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        let safe = view.safeAreaLayoutGuide
        let footerWidth = footer.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -24)
        footerWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            chrome.header.topAnchor.constraint(equalTo: safe.topAnchor, constant: 4),
            chrome.header.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 8),
            chrome.header.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -8),
            table.topAnchor.constraint(equalTo: chrome.header.bottomAnchor, constant: 5),
            table.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -4),
            table.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -4),
            footer.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            footer.widthAnchor.constraint(lessThanOrEqualToConstant: 610), footerWidth,
            notice.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -5),
            notice.centerXAnchor.constraint(equalTo: footer.centerXAnchor),
            notice.widthAnchor.constraint(equalTo: footer.widthAnchor, multiplier: 0.92),
            notice.heightAnchor.constraint(greaterThanOrEqualToConstant: 38)
        ])
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        fitHeader()
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        artwork.clear()
        tray.clearArtwork()
    }

    private func fitHeader() {
        let width = table.bounds.width
        guard width > 0 else { return }
        header.prepareLayout(width: width, height: view.bounds.height, navigationTop: table.frame.minY)
        let height = header.systemLayoutSizeFitting(CGSize(width: width, height: 0),
            withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel).height.rounded(.up)
        let size = CGSize(width: width, height: height)
        guard header.frame.size != size else { return }
        header.frame.size = size
        table.tableHeaderView = header
    }

    func refresh(force: Bool = false) {
        loadViewIfNeeded()
        chrome.showSidebar(sb_sidebar_available() != 0)
        chrome.updateDownloadActivity()
        tray.update()
        notice.update()
        let now = CACurrentMediaTime()
        guard force || now >= refreshAfter else { return }
        refreshAfter = now + 0.3
        var photo = [CChar](repeating: 0, count: 1200)
        var mark = photo
        let model = sb_title_state(&photo, &mark, 1200)
        let nextReviews = sb_title_reviews(model.session)
        let newTitle = state.session != model.session
        let newSeason = state.season != model.season
        let changed = sections.isEmpty || newTitle || newSeason || state.episode_count != model.episode_count ||
            state.cast_count != model.cast_count || reviews.comments != nextReviews.comments ||
            reviews.sources != nextReviews.sources || reviews.revision != nextReviews.revision || reviews.pending != nextReviews.pending ||
            reviews.has_distribution != nextReviews.has_distribution
        state = model
        reviews = nextReviews
        if newTitle {
            view.semanticContentAttribute = i18n_rtl() != 0 ? .forceRightToLeft : .forceLeftToRight
            chrome.updateLabels()
            revealed.removeAll()
            jumpToReviews = false
            restoreOffset = CGFloat(state.scroll_offset)
        }
        view.tintColor = NativeStyle.color(sb_library_accent())
        let time = state.minutes_left.isFinite ? Int(max(1, min(state.minutes_left, 99999))) : 1
        let left = time >= 60 ? "\(time / 60)h\(String(format: "%02d", time % 60))" : panelCountedText("{m} min left", ("m", time))
        let primary = state.resume != 0 ? "\(panelText("Resume")) · \(left)" : panelText("Play")
        let content = TitleHeaderView.Model(
            title: panelString(state.title), summary: panelString(state.description), facts: panelString(state.facts),
            genres: panelString(state.genres), awards: panelString(state.award), country: panelString(state.country),
            rating: panelString(state.rating), collection: panelString(state.collection), background: panelString(photo),
            logo: panelString(mark), mark: panelString(state.mark), play: primary,
            ready: state.ready != 0, best: state.best != 0, trailer: state.trailer != 0, inLibrary: state.in_library != 0,
            watched: state.watched != 0, showMark: state.show_mark != 0, marked: state.marked != 0, progress: state.progress
        )
        header.show(content, newTitle: newTitle, artwork: artwork) { [weak self] command in self?.action(command) }
        fitHeader()
        if changed {
            sections = []
            if state.cast_count > 0 { sections.append(.cast) }
            if state.season_count > 0 { sections.append(.episodes) }
            sections.append(.scores)
            if reviews.comments > 0 || state.imdb != 0 { sections.append(.comments) }
            table.reloadData()
            if newTitle { table.setContentOffset(.zero, animated: false) }
        } else {
            for path in table.indexPathsForVisibleRows ?? [] {
                guard sections.indices.contains(path.section), let cell = table.cellForRow(at: path) as? TitleRowCell else { continue }
                if sections[path.section] == .cast || sections[path.section] == .episodes {
                    populate(cell, path: path)
                }
            }
        }
        if let offset = restoreOffset, state.ready != 0 {
            table.layoutIfNeeded()
            let maximum = max(0, table.contentSize.height - table.bounds.height)
            table.setContentOffset(CGPoint(x: 0, y: min(offset, maximum)), animated: false)
            restoreOffset = nil
        }
        if sb_title_take_reviews_jump(state.session) != 0 { jumpToReviews = true }
        if jumpToReviews, let index = sections.firstIndex(of: .scores), table.numberOfRows(inSection: index) > 0 {
            jumpToReviews = false
            table.scrollToRow(at: IndexPath(row: 0, section: index), at: .top, animated: !UIAccessibility.isReduceMotionEnabled)
        }
    }

    func pause() { refreshAfter = 0 }

    func scrollTop() { table.setContentOffset(.zero, animated: !UIAccessibility.isReduceMotionEnabled) }

    private func action(_ command: Int, index: Int = -1) {
        sb_title_action(state.session, state.season, Int32(index), Int32(command))
        refreshAfter = 0
    }

    func numberOfSections(in tableView: UITableView) -> Int { sections.count }

    func tableView(_ tableView: UITableView, numberOfRowsInSection position: Int) -> Int {
        switch sections[position] {
        case .cast: return Int(state.cast_count)
        case .episodes: return 1 + Int(state.episode_count)
        case .scores: return 1 + Int(reviews.sources) + (reviews.has_distribution != 0 ? 1 : 0)
        case .comments: return Int(reviews.comments) + (state.imdb != 0 ? 1 : 0)
        }
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection position: Int) -> String? {
        switch sections[position] {
        case .cast: return panelText("Cast")
        case .episodes: return panelText("Episodes")
        case .scores: return panelText("Ratings and reviews")
        case .comments: return reviews.comments > 0 ? panelText("Reviews") : nil
        }
    }

    private func seasonMenu() -> UIMenu {
        let session = state.session
        return UIMenu(children: (0..<state.season_count).compactMap { index -> UIAction? in
            var number: Int32 = 0
            guard sb_title_season(session, index, &number) != 0 else { return nil }
            let title = number == 0 ? panelText("Specials") : panelCountedText("Season {n}", ("n", Int(number)))
            return UIAction(title: title, state: index == state.season ? .on : .off) { [weak self] _ in
                guard let self, self.state.session == session else { return }
                self.action(SB_TITLE_SEASON, index: Int(index))
                self.refresh(force: true)
            }
        })
    }

    private func populate(_ cell: TitleRowCell, path: IndexPath) {
        var title = "", detail = "", picture = "", symbol = ""
        var progress: Float = 0
        var obscured = false
        var rowAction: TitleRowCell.Action?
        switch sections[path.section] {
        case .cast:
            var cast = SBTitleCast()
            guard sb_title_cast(state.session, Int32(path.row), &cast) != 0 else { return }
            title = panelString(cast.name)
            detail = panelString(cast.role)
            picture = panelString(cast.photo)
            symbol = "person.crop.circle"
        case .episodes:
            if path.row == 0 {
                var number: Int32 = 0
                _ = sb_title_season(state.session, state.season, &number)
                title = number == 0 ? panelText("Specials") : panelCountedText("Season {n}", ("n", Int(number)))
                if state.best != 0 { detail = panelText("Hold an episode to choose its stream") }
                rowAction = .init(icon: "chevron.up.chevron.down", label: title, enabled: true, progress: 0,
                                  menu: seasonMenu(), handler: nil)
            } else {
                var episode = SBTitleEpisode()
                let index = path.row - 1
                guard sb_title_episode(state.session, state.season, Int32(index), &episode) != 0 else { return }
                let epName = panelString(episode.name)
                title = "\(episode.number). \(epName.isEmpty ? panelText("Episode") : epName)"
                detail = [panelString(episode.date), episode.upcoming != 0 ? panelText("Upcoming") : "",
                          episode.watched != 0 ? panelText("Watched") : "", panelString(episode.description)]
                    .filter { !$0.isEmpty }.joined(separator: "\n")
                picture = panelString(episode.still)
                obscured = episode.hidden != 0
                symbol = obscured ? "eye.slash" : "film"
                progress = episode.resume
                let complete = episode.download == SB_DL_DONE || episode.download == SB_DL_INPACK
                let canDownload = episode.download < 0 || episode.download == SB_DL_FAILED || episode.download == SB_DL_NOSTREAM
                let session = state.session
                let season = state.season
                rowAction = .init(icon: complete ? "checkmark.circle.fill" : canDownload ? "arrow.down.to.line" : "arrow.down.circle",
                                  label: panelText(complete ? "Downloaded" : canDownload ? "Download" : "Downloading"),
                                  enabled: canDownload, progress: episode.download_progress, menu: nil, handler: { [weak self] in
                    guard let self, self.state.session == session, self.state.season == season else { return }
                    self.action(SB_TITLE_EPISODE_DOWNLOAD, index: index)
                })
            }
        case .scores:
            if path.row == 0 {
                title = reviews.score > 0
                    ? "\(Double(reviews.score).formatted(.number.precision(.fractionLength(1)))) / 10"
                    : panelText(reviews.pending > 0 ? "Loading…" : "No reviews for this title")
                detail = panelString(reviews.source)
                if reviews.votes > 0 {
                    detail = panelText("{n} votes on {src}").replacingOccurrences(of: "{n}", with: reviews.votes.formatted())
                        .replacingOccurrences(of: "{src}", with: detail)
                }
                symbol = "star"
            } else if path.row <= reviews.sources {
                var source = SBTitleReviewSource()
                if sb_title_review_source(state.session, reviews.revision, Int32(path.row - 1), &source) != 0 {
                    title = panelString(source.source)
                    detail = panelString(source.value)
                }
            } else {
                title = panelText("Votes")
                var distribution = reviews.distribution
                detail = withUnsafeBytes(of: &distribution) { bytes in
                    bytes.bindMemory(to: Int32.self).enumerated().map { value in
                        "\(value.offset + 1)  \(String(repeating: "▉", count: Int(max(0, min(10, value.element / max(1, reviews.votes / 20))))))  \(value.element.formatted())"
                    }.joined(separator: "\n")
                }
            }
        case .comments:
            if path.row == reviews.comments {
                title = panelText("Read the reviews on IMDb")
                symbol = "arrow.up.right.square"
            } else if let comment = readComment(path.row) {
                title = panelString(comment.author)
                let hidden = comment.spoiler != 0 && !revealed.contains(commentKey(comment))
                detail = [panelString(comment.source), comment.score > 0 ? "\(comment.score) / 10" : "",
                          hidden ? panelText("Spoiler: tap to read") : panelString(comment.body)]
                    .filter { !$0.isEmpty }.joined(separator: "\n")
                symbol = hidden ? "eye.slash" : "text.bubble"
            }
        }
        cell.setContent(title: title, detail: detail, artworkURL: picture, symbol: symbol, obscured: obscured,
                        progressValue: progress, action: rowAction, artwork: artwork)
    }

    private func readComment(_ index: Int) -> SBTitleComment? {
        var comment = SBTitleComment()
        return sb_title_review_comment(state.session, reviews.revision, Int32(index), &comment) != 0 ? comment : nil
    }

    private func commentKey(_ comment: SBTitleComment) -> String {
        [panelString(comment.source), panelString(comment.author), panelString(comment.body)].joined(separator: "|")
    }

    func tableView(_ tableView: UITableView, cellForRowAt path: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "title-row", for: path)
        if let cell = cell as? TitleRowCell { populate(cell, path: path) }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt path: IndexPath) {
        tableView.deselectRow(at: path, animated: true)
        switch sections[path.section] {
        case .cast: action(SB_TITLE_CAST_MEMBER, index: path.row)
        case .episodes: if path.row > 0 { action(SB_TITLE_EPISODE, index: path.row - 1) }
        case .scores: break
        case .comments:
            if path.row == reviews.comments { action(SB_TITLE_IMDB); return }
            guard let comment = readComment(path.row) else { return }
            let key = commentKey(comment)
            if comment.spoiler != 0 && revealed.insert(key).inserted {
                tableView.reloadRows(at: [path], with: .none)
                return
            }
            let body = [panelString(comment.source), panelString(comment.body)].joined(separator: "\n\n")
            let reader = UIAlertController(title: panelString(comment.author), message: body, preferredStyle: .alert)
            reader.addAction(UIAlertAction(title: panelText("Close"), style: .cancel))
            present(reader, animated: true)
        }
    }

    func tableView(_ tableView: UITableView, contextMenuConfigurationForRowAt path: IndexPath,
                   point: CGPoint) -> UIContextMenuConfiguration? {
        guard sections[path.section] == .episodes, path.row > 0, state.best != 0 else { return nil }
        let session = state.session
        let season = state.season
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in
            UIMenu(children: [UIAction(title: panelText("Choose a stream"), image: UIImage(systemName: "list.bullet")) { _ in
                sb_title_action(session, season, Int32(path.row - 1), Int32(SB_TITLE_EPISODE_STREAMS))
            }])
        }
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { sb_panel_activity() }
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        if restoreOffset == nil { sb_title_set_scroll(state.session, Float(scrollView.contentOffset.y)) }
    }
}

@MainActor @_cdecl("sb_native_title_create")
func createTitle() -> UnsafeMutableRawPointer { Unmanaged.passRetained(TitleViewController()).toOpaque() }

@MainActor @_cdecl("sb_native_title_update")
func updateTitle(_ address: UnsafeMutableRawPointer) {
    Unmanaged<TitleViewController>.fromOpaque(address).takeUnretainedValue().refresh()
}

@MainActor @_cdecl("sb_native_title_pause")
func pauseTitle(_ address: UnsafeMutableRawPointer) {
    Unmanaged<TitleViewController>.fromOpaque(address).takeUnretainedValue().pause()
}

@MainActor @_cdecl("sb_native_title_scroll_top")
func scrollTitleToTop(_ address: UnsafeMutableRawPointer) {
    Unmanaged<TitleViewController>.fromOpaque(address).takeUnretainedValue().scrollTop()
}
