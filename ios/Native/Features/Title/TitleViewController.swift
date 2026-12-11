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
    private var episodeColumns = 1
    private var backdrop = ""

    private var layoutUnit: CGFloat {
        ReferenceAppearance.pointsPerUnit(width: view.window?.bounds.width ?? view.bounds.width)
    }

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
        table.register(TitleShelfCell.self, forCellReuseIdentifier: "title-shelf")
        table.register(TitleEpisodeBandCell.self, forCellReuseIdentifier: "title-episodes")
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
        if updateEpisodeColumns() { table.reloadData() }
    }

    private func updateEpisodeColumns() -> Bool {
        let wide = sb_sidebar_available() != 0 && !view.traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        let width = sb_panel_layout_width()
        let available: Float = width.isFinite ? max(0, width - 32) : 0
        let count = wide ? min(4, max(2, Int(available / 524))) : 1
        guard episodeColumns != count else { return false }
        episodeColumns = count
        return true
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
        let columnsChanged = updateEpisodeColumns()
        let changed = columnsChanged || sections.isEmpty || newTitle || newSeason || state.episode_count != model.episode_count ||
            state.cast_count != model.cast_count || reviews.comments != nextReviews.comments ||
            reviews.sources != nextReviews.sources || reviews.revision != nextReviews.revision || reviews.pending != nextReviews.pending ||
            reviews.has_distribution != nextReviews.has_distribution
        state = model
        reviews = nextReviews
        backdrop = panelString(photo)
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
            rating: panelString(state.rating), collection: panelString(state.collection), background: backdrop,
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
                if let cell = table.cellForRow(at: path) { updateMedia(cell, at: path) }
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
        case .cast: return 1
        case .episodes: return 1 + (Int(state.episode_count) + episodeColumns - 1) / episodeColumns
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

    func tableView(_ tableView: UITableView, estimatedHeightForRowAt path: IndexPath) -> CGFloat {
        let unit = layoutUnit
        switch sections[path.section] {
        case .cast:
            return 165 * unit
        case .episodes:
            if path.row == 0 { return state.best != 0 ? 68 : 50 }
            if episodeColumns == 1 { return 188 * unit }
            let count = CGFloat(episodeColumns)
            let width = max(1, (tableView.bounds.width - 72 - (count - 1) * 24 * unit) / count)
            return width * 9 / 16 + 220 * unit
        case .scores, .comments:
            return 78
        }
    }

    private func updateMedia(_ cell: UITableViewCell, at path: IndexPath) {
        guard sections.indices.contains(path.section) else { return }
        let session = state.session
        let season = state.season
        let unit = layoutUnit
        if let shelf = cell as? TitleShelfCell {
            let cast = sections[path.section] == .cast
            let items = cast ? castItems(session: session) : seasonItems(session: session)
            let hint = !cast && state.best != 0 ? panelText("Hold an episode to choose its stream") : nil
            shelf.render(items, session: session, portraits: cast, hint: hint, unit: unit, artwork: artwork) { [weak self] index in
                guard let self, self.state.session == session else { return }
                self.action(cast ? SB_TITLE_CAST_MEMBER : SB_TITLE_SEASON, index: index)
                if !cast { self.refresh(force: true) }
            }
        } else if let band = cell as? TitleEpisodeBandCell {
            let first = (path.row - 1) * episodeColumns
            let end = min(first + episodeColumns, Int(state.episode_count))
            guard first >= 0, first < end else { return }
            let accent = sb_library_accent()
            let episodes = (first..<end).compactMap { episodeModel(at: $0, session: session, season: season, accent: accent) }
            band.render(episodes, columns: episodeColumns, unit: unit, artwork: artwork) { [weak self] command, index in
                guard let self, self.state.session == session, self.state.season == season else { return }
                self.action(command, index: index)
            }
        }
    }

    private func castItems(session: UInt32) -> [TitleShelfCell.Item] {
        (0..<state.cast_count).map { index in
            var member = SBTitleCast()
            _ = sb_title_cast(session, index, &member)
            return .init(title: panelString(member.name), subtitle: panelString(member.role),
                         image: panelString(member.photo), selected: false)
        }
    }

    private func seasonItems(session: UInt32) -> [TitleShelfCell.Item] {
        (0..<state.season_count).map { index in
            var number: Int32 = 0
            _ = sb_title_season(session, index, &number)
            let name = number == 0 ? panelText("Specials") : panelCountedText("Season {n}", ("n", Int(number)))
            return .init(title: name, subtitle: "", image: "", selected: index == state.season)
        }
    }

    private func episodeModel(at index: Int, session: UInt32, season: Int32, accent: UInt32) -> TitleEpisodeCard.Model? {
        var episode = SBTitleEpisode()
        guard sb_title_episode(session, season, Int32(index), &episode) != 0 else { return nil }
        let name = panelString(episode.name)
        return .init(index: index, name: "\(episode.number). \(name.isEmpty ? panelText("Episode") : name)",
                     date: panelString(episode.date), summary: panelString(episode.description),
                     still: panelString(episode.still), fallback: backdrop, hidden: episode.hidden != 0,
                     upcoming: episode.upcoming != 0, watched: episode.watched != 0, chooseStream: state.best != 0,
                     download: episode.download, downloadProgress: episode.download_progress, position: episode.resume,
                     accent: accent)
    }

    private func populateReview(_ cell: TitleRowCell, path: IndexPath) {
        var title = "", detail = "", symbol = ""
        switch sections[path.section] {
        case .cast, .episodes: return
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
        cell.render(title: title, detail: detail, symbol: symbol, unit: layoutUnit)
    }

    private func readComment(_ index: Int) -> SBTitleComment? {
        var comment = SBTitleComment()
        return sb_title_review_comment(state.session, reviews.revision, Int32(index), &comment) != 0 ? comment : nil
    }

    private func commentKey(_ comment: SBTitleComment) -> String {
        [panelString(comment.source), panelString(comment.author), panelString(comment.body)].joined(separator: "|")
    }

    func tableView(_ tableView: UITableView, cellForRowAt path: IndexPath) -> UITableViewCell {
        let cell: UITableViewCell
        switch sections[path.section] {
        case .cast:
            cell = tableView.dequeueReusableCell(withIdentifier: "title-shelf", for: path)
        case .episodes:
            cell = tableView.dequeueReusableCell(withIdentifier: path.row == 0 ? "title-shelf" : "title-episodes", for: path)
        case .scores, .comments:
            let review = tableView.dequeueReusableCell(withIdentifier: "title-row", for: path) as! TitleRowCell
            populateReview(review, path: path)
            return review
        }
        updateMedia(cell, at: path)
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt path: IndexPath) {
        tableView.deselectRow(at: path, animated: true)
        switch sections[path.section] {
        case .cast, .episodes, .scores: break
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
