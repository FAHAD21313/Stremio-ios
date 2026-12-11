import SwiftUI
import UIKit

@MainActor
private final class TitleViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private enum Section { case cast, episodes, scores, comments }
    private let chrome = NativePageChrome()
    private let tray = NativeCastTray(frame: .zero)
    private let notice = NativePageNotice()
    private let table = UITableView(frame: .zero, style: .insetGrouped)
    private let header = TitleHeaderView(frame: .zero)
    private let dock = ReferenceGlass.control()
    private let dockImage = UIImageView()
    private let dockName = UILabel()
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
    private var reviewLayoutWidth: CGFloat = 0
    private var dockUnit: CGFloat = 0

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
        table.register(TitleRatingsCell.self, forCellReuseIdentifier: "title-ratings")
        table.register(TitleReviewShelfCell.self, forCellReuseIdentifier: "title-reviews")
        table.register(TitleShelfCell.self, forCellReuseIdentifier: "title-shelf")
        table.register(TitleEpisodeBandCell.self, forCellReuseIdentifier: "title-episodes")
        header.layoutChanged = { [weak self] in self?.fitHeader() }
        table.tableHeaderView = header
        let footer = UIStackView(arrangedSubviews: [tray, chrome.tabs])
        footer.axis = .vertical
        footer.spacing = 5
        for child in [table, chrome.header, dock, footer, notice] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        dock.alpha = 0
        dock.accessibilityElementsHidden = true
        dockImage.isHidden = true
        dockImage.contentMode = .scaleAspectFit
        dockName.textColor = ReferenceAppearance.text
        dockName.textAlignment = .center
        dockName.lineBreakMode = .byTruncatingTail
        let dockContents = UIStackView(arrangedSubviews: [dockImage, dockName])
        dockContents.translatesAutoresizingMaskIntoConstraints = false
        dock.addSubview(dockContents)
        let safe = view.safeAreaLayoutGuide
        let footerWidth = footer.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -24)
        footerWidth.priority = .defaultHigh
        let imageHeight = dockImage.heightAnchor.constraint(equalToConstant: 36)
        let imageWidth = dockImage.widthAnchor.constraint(equalToConstant: 136)
        imageHeight.priority = .required - 1
        imageWidth.priority = .required - 1
        NSLayoutConstraint.activate([
            chrome.header.topAnchor.constraint(equalTo: safe.topAnchor, constant: 4),
            chrome.header.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 8),
            chrome.header.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -8),
            table.topAnchor.constraint(equalTo: chrome.header.bottomAnchor, constant: 5),
            table.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -4),
            table.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            dock.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            dock.topAnchor.constraint(equalTo: chrome.header.bottomAnchor, constant: 6),
            dock.widthAnchor.constraint(lessThanOrEqualTo: safe.widthAnchor, multiplier: 0.72),
            dockContents.leadingAnchor.constraint(equalTo: dock.leadingAnchor, constant: 14),
            dockContents.trailingAnchor.constraint(equalTo: dock.trailingAnchor, constant: -14),
            dockContents.topAnchor.constraint(equalTo: dock.topAnchor, constant: 4),
            dockContents.bottomAnchor.constraint(equalTo: dock.bottomAnchor, constant: -4),
            imageHeight, imageWidth,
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
        updateDock()
        if updateEpisodeColumns() { table.reloadData() }
        if abs(reviewLayoutWidth - table.bounds.width) > 0.5 {
            reviewLayoutWidth = table.bounds.width
            for path in table.indexPathsForVisibleRows ?? [] {
                if let cell = table.cellForRow(at: path) as? TitleReviewShelfCell { updateReviews(cell) }
                if let cell = table.cellForRow(at: path) as? TitleRatingsCell { updateRatings(cell) }
            }
        }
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

    private func updateDock() {
        let unit = layoutUnit
        if abs(dockUnit - unit) > 0.005 {
            dockUnit = unit
            dockName.font = ReferenceAppearance.font(33 * unit, weight: 900, textStyle: .headline)
        }
        let image = header.navigationArtwork
        if dockImage.image !== image {
            dockImage.image = image
            dockImage.isHidden = image == nil
            dockName.isHidden = image != nil
        }
        let middle = chrome.header.frame.maxY + 26 * unit
        let distance = header.titleCenter(in: view) - middle
        let progress = min(1, max(0, 1 - distance / (160 * unit)))
        let eased = progress * progress * (3 - 2 * progress)
        let gate = min(1, max(0, table.contentOffset.y / (60 * unit)))
        dock.alpha = min(gate, max(0, (eased - 0.55) / 0.45))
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
        let changed = columnsChanged || sections.isEmpty || newTitle || newSeason || state.imdb != model.imdb ||
            state.episode_count != model.episode_count ||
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
        if dockName.text != content.title { dockName.text = content.title }
        header.show(content, newTitle: newTitle, artwork: artwork) { [weak self] command in self?.action(command) }
        fitHeader()
        updateDock()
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
        case .scores: return 1
        case .comments: return (reviews.comments > 0 ? 1 : 0) + (state.imdb != 0 ? 1 : 0)
        }
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection position: Int) -> String? {
        switch sections[position] {
        case .cast: return panelText("Cast")
        case .episodes: return panelText("Episodes")
        case .scores: return panelText("Ratings and reviews")
        case .comments: return reviews.comments > 0 ? panelText("What people say") : nil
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
        case .scores:
            return 245 * unit
        case .comments:
            return reviews.comments > 0 && path.row == 0 ? 370 * unit : 52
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

    private var wideReviews: Bool {
        sb_sidebar_available() != 0 && !traitCollection.preferredContentSizeCategory.isAccessibilityCategory
    }

    private func updateRatings(_ cell: TitleRatingsCell) {
        var distribution = reviews.distribution
        let values: [Int32] = reviews.has_distribution == 0 ? [] : withUnsafeBytes(of: &distribution) { buffer in
            Array(buffer.bindMemory(to: Int32.self))
        }
        let sources = (0..<reviews.sources).compactMap { index -> TitleRatingsCell.Source? in
            var source = SBTitleReviewSource()
            guard sb_title_review_source(state.session, reviews.revision, index, &source) != 0 else { return nil }
            return .init(name: panelString(source.source), value: panelString(source.value))
        }
        cell.render(.init(score: reviews.score, source: panelString(reviews.source), votes: reviews.votes,
                          distribution: values, sources: sources, pending: reviews.pending > 0,
                          accent: sb_panel_accent()), wide: wideReviews, unit: layoutUnit)
    }

    private func updateReviews(_ cell: TitleReviewShelfCell) {
        let session = state.session
        let revision = reviews.revision
        let comments = (0..<Int(reviews.comments)).compactMap { index in
            readComment(index).map { presentation($0) }
        }
        cell.render(comments, session: session, wide: wideReviews, unit: layoutUnit, accent: sb_panel_accent()) { [weak self, weak cell] index in
            guard let self, self.state.session == session, self.reviews.revision == revision,
                  let comment = self.readComment(index) else { return }
            let key = self.commentKey(comment)
            if comment.spoiler != 0 && self.revealed.insert(key).inserted {
                if let cell { self.updateReviews(cell) }
            } else {
                self.openReview(self.presentation(comment))
            }
        }
    }

    private func presentation(_ comment: SBTitleComment) -> TitleReviewShelfCell.Comment {
        .init(author: panelString(comment.author), source: panelString(comment.source),
              text: panelString(comment.body), date: reviewAge(comment.days), score: comment.score,
              hidden: comment.spoiler != 0 && !revealed.contains(commentKey(comment)))
    }

    private func reviewAge(_ days: Int32) -> String {
        if days < 0 { return "" }
        if days == 0 { return panelText("today") }
        if days >= 365 { return panelCountedText("{n} y ago", ("n", Int(days / 365))) }
        if days >= 30 { return panelCountedText("{n} mo ago", ("n", Int(days / 30))) }
        return panelCountedText("{n} d ago", ("n", Int(days)))
    }

    private func readComment(_ index: Int) -> SBTitleComment? {
        var comment = SBTitleComment()
        return sb_title_review_comment(state.session, reviews.revision, Int32(index), &comment) != 0 ? comment : nil
    }

    private func commentKey(_ comment: SBTitleComment) -> String {
        [panelString(comment.source), panelString(comment.author), panelString(comment.body)].joined(separator: "|")
    }

    private func openReview(_ comment: TitleReviewShelfCell.Comment) {
        guard presentedViewController == nil else { return }
        let reader = TitleReviewReader(comment: comment) { [weak self] in self?.dismiss(animated: true) }
        let host = UIHostingController(rootView: reader)
        host.modalPresentationStyle = .overFullScreen
        host.modalTransitionStyle = .crossDissolve
        host.view.backgroundColor = .clear
        host.view.accessibilityViewIsModal = true
        present(host, animated: true)
    }

    func tableView(_ tableView: UITableView, cellForRowAt path: IndexPath) -> UITableViewCell {
        let cell: UITableViewCell
        switch sections[path.section] {
        case .cast:
            cell = tableView.dequeueReusableCell(withIdentifier: "title-shelf", for: path)
        case .episodes:
            cell = tableView.dequeueReusableCell(withIdentifier: path.row == 0 ? "title-shelf" : "title-episodes", for: path)
        case .scores:
            let ratings = tableView.dequeueReusableCell(withIdentifier: "title-ratings", for: path) as! TitleRatingsCell
            updateRatings(ratings)
            return ratings
        case .comments:
            if reviews.comments > 0 && path.row == 0 {
                let shelf = tableView.dequeueReusableCell(withIdentifier: "title-reviews", for: path) as! TitleReviewShelfCell
                updateReviews(shelf)
                return shelf
            }
            let link = tableView.dequeueReusableCell(withIdentifier: "title-row", for: path) as! TitleRowCell
            link.render(title: panelText("Read the reviews on IMDb"), detail: "", symbol: "arrow.up.right.square", unit: layoutUnit)
            return link
        }
        updateMedia(cell, at: path)
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt path: IndexPath) {
        tableView.deselectRow(at: path, animated: true)
        switch sections[path.section] {
        case .cast, .episodes, .scores: break
        case .comments:
            let linkRow = reviews.comments > 0 ? 1 : 0
            if state.imdb != 0 && path.row == linkRow { action(SB_TITLE_IMDB) }
        }
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { sb_panel_activity() }
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        if restoreOffset == nil { sb_title_set_scroll(state.session, Float(scrollView.contentOffset.y)) }
        updateDock()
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
