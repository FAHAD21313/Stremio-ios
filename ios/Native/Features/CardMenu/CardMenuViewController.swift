import UIKit

@MainActor
private final class CardMenuViewController: UIViewController {
    private let list = PanelList(.cardMenu)
    private let shade = UIControl()
    private let sheet = ReferenceGlass.sheet(material: .systemUltraThinMaterialDark)
    private let portrait = UIImageView()
    private let handle = UIButton(type: .system)
    private let grip = UIView()
    private let artwork = PosterArtwork()
    private let image = UIImageView()
    private let titleLabel = UILabel()
    private let episodeLabel = UILabel()
    private let factsLabel = UILabel()
    private let descriptionLabel = UILabel()
    private let mediaHeader = UIView()
    private var artworkWidth: NSLayoutConstraint?
    private var artworkHeight: NSLayoutConstraint?
    private var handleHeight: NSLayoutConstraint?
    private var anchored = false
    private var channel = false
    private var rowCount = 0
    private var unit: CGFloat = 0.57
    private var anchor: CGRect?
    private var revision: UInt32 = 0
    private var nextRefresh: CFTimeInterval = 0
    private var artURL = ""
    private var artRequest: Operation?
    private var previousHeaderHeight: CGFloat = -1
    private var hasUpdated = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.overrideUserInterfaceStyle = .dark
        view.backgroundColor = .clear
        view.accessibilityViewIsModal = true
        view.tintColor = UIColor(red: 0.77, green: 0.69, blue: 1, alpha: 1)

        shade.backgroundColor = UIColor.black.withAlphaComponent(130.0 / 255)
        shade.isAccessibilityElement = false
        shade.addAction(UIAction { _ in sb_card_menu_close() }, for: .touchUpInside)
        view.addSubview(shade)
        sheet.isUserInteractionEnabled = true
        portrait.contentMode = .scaleAspectFill
        portrait.clipsToBounds = true
        portrait.isUserInteractionEnabled = false
        portrait.accessibilityElementsHidden = true
        portrait.isHidden = true
        view.addSubview(portrait)
        view.addSubview(sheet)

        handle.accessibilityLabel = panelText("Close")
        handle.addAction(UIAction { _ in sb_card_menu_close() }, for: .touchUpInside)
        handle.translatesAutoresizingMaskIntoConstraints = false
        list.table.translatesAutoresizingMaskIntoConstraints = false
        sheet.addSubview(handle)
        grip.isUserInteractionEnabled = false
        grip.translatesAutoresizingMaskIntoConstraints = false
        grip.backgroundColor = UIColor.white.withAlphaComponent(0.27)
        grip.layer.cornerRadius = 2
        handle.addSubview(grip)
        sheet.addSubview(list.table)
        let handleHeight = handle.heightAnchor.constraint(equalToConstant: 24)
        self.handleHeight = handleHeight
        NSLayoutConstraint.activate([
            handleHeight,
            handle.leadingAnchor.constraint(equalTo: sheet.leadingAnchor),
            handle.trailingAnchor.constraint(equalTo: sheet.trailingAnchor),
            handle.topAnchor.constraint(equalTo: sheet.topAnchor),
            grip.centerXAnchor.constraint(equalTo: handle.centerXAnchor),
            grip.centerYAnchor.constraint(equalTo: handle.centerYAnchor),
            grip.widthAnchor.constraint(equalToConstant: 34),
            grip.heightAnchor.constraint(equalToConstant: 4),
            list.table.leadingAnchor.constraint(equalTo: sheet.leadingAnchor),
            list.table.trailingAnchor.constraint(equalTo: sheet.trailingAnchor),
            list.table.topAnchor.constraint(equalTo: handle.bottomAnchor),
            list.table.bottomAnchor.constraint(equalTo: sheet.bottomAnchor, constant: -8)
        ])

        image.contentMode = .scaleAspectFill
        image.clipsToBounds = true
        image.layer.cornerRadius = 8
        image.backgroundColor = NativeStyle.surface
        let width = image.widthAnchor.constraint(equalToConstant: 130)
        width.priority = .required - 1
        width.isActive = true
        artworkWidth = width
        let height = image.heightAnchor.constraint(equalToConstant: 195)
        height.priority = .required - 1
        height.isActive = true
        artworkHeight = height
        image.accessibilityElementsHidden = true
        titleLabel.font = ReferenceAppearance.font(17, weight: 800, textStyle: .title2)
        titleLabel.accessibilityTraits = .header
        episodeLabel.font = ReferenceAppearance.font(13, weight: 700, textStyle: .subheadline)
        factsLabel.font = ReferenceAppearance.font(12, weight: 500, textStyle: .footnote)
        factsLabel.textColor = .secondaryLabel
        descriptionLabel.font = ReferenceAppearance.font(12, weight: 400, textStyle: .footnote)
        descriptionLabel.textColor = UIColor.white.withAlphaComponent(0.76)
        for label in [titleLabel, episodeLabel, factsLabel, descriptionLabel] {
            label.numberOfLines = 0
            label.adjustsFontForContentSizeCategory = true
        }
        descriptionLabel.numberOfLines = 5
        let labels = UIStackView(arrangedSubviews: [titleLabel, episodeLabel, factsLabel, descriptionLabel])
        labels.axis = .vertical
        labels.spacing = 5
        let media = UIStackView(arrangedSubviews: [image, labels])
        media.alignment = .top
        media.spacing = 12
        media.translatesAutoresizingMaskIntoConstraints = false
        mediaHeader.addSubview(media)
        NSLayoutConstraint.activate([
            media.leadingAnchor.constraint(equalTo: mediaHeader.leadingAnchor, constant: 18),
            media.trailingAnchor.constraint(equalTo: mediaHeader.trailingAnchor, constant: -18),
            media.topAnchor.constraint(equalTo: mediaHeader.topAnchor, constant: 2),
            media.bottomAnchor.constraint(equalTo: mediaHeader.bottomAnchor, constant: -14)
        ])
        list.activate = { [weak self] row, _ in
            guard let self else { return }
            sb_card_menu_pick(self.revision, row.argument)
        }
        handle.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(dragDown(_:))))
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        shade.frame = view.bounds
        let safe = view.safeAreaLayoutGuide.layoutFrame.insetBy(dx: 8, dy: 8)
        guard safe.width > 0, safe.height > 0 else { return }
        let nextUnit = ReferenceAppearance.pointsPerUnit(width: view.bounds.width)
        if abs(nextUnit - unit) > 0.005 {
            unit = nextUnit
            titleLabel.font = ReferenceAppearance.font(30 * unit, weight: 800, textStyle: .title2)
            episodeLabel.font = ReferenceAppearance.font(22 * unit, weight: 700, textStyle: .subheadline)
            factsLabel.font = ReferenceAppearance.font(21 * unit, weight: 500, textStyle: .footnote)
            descriptionLabel.font = ReferenceAppearance.font(21 * unit, weight: 400, textStyle: .footnote)
        }
        let regular = safe.width >= 640
        let placed = regular ? anchor : nil
        let showsPortrait = placed == nil
        anchored = !showsPortrait
        image.isHidden = !showsPortrait
        list.trailingMenuIcons = regular
        list.pointScale = unit
        handleHeight?.constant = regular ? 4 : 40 * unit
        handle.isHidden = regular
        titleLabel.numberOfLines = regular ? 2 : 3
        episodeLabel.numberOfLines = regular ? 1 : 2
        descriptionLabel.numberOfLines = regular ? 3 : 5
        let width = min(safe.width, (regular ? 616 : 760) * unit)
        let photo = min(230 * unit, width * 0.34)
        artworkWidth?.constant = photo
        artworkHeight?.constant = channel ? photo : photo * 1.5
        image.layer.cornerRadius = channel ? photo / 2 : 18 * unit
        let header = resizeHeader(width: width)
        let rowHeight = max(44, 86 * unit)
        let scale = UIFontMetrics(forTextStyle: .body).scaledValue(for: rowHeight)
        let height = min(safe.height, max(132, header + CGFloat(rowCount) * max(rowHeight, scale) + (regular ? 18 : 50) * unit))
        if let placed {
            let cover = CGRect(x: view.bounds.width * placed.minX, y: view.bounds.height * placed.minY,
                               width: view.bounds.width * placed.width, height: view.bounds.height * placed.height)
            portrait.frame = cover
            portrait.layer.cornerRadius = channel ? min(cover.width, cover.height) / 2 : 14 * unit
            portrait.isHidden = image.image == nil || cover.isEmpty
            let gap = 14 * unit
            let right = cover.maxX + gap
            let left = cover.minX - gap - width
            let below = cover.maxY < view.bounds.height * 0.25
            let preferredX = below ? cover.midX - width / 2
                : right + width <= safe.maxX ? right : left >= safe.minX ? left : safe.midX - width / 2
            let x = min(max(safe.minX, preferredX), safe.maxX - width)
            let y = min(max(safe.minY, below ? cover.maxY + gap : cover.minY), safe.maxY - height)
            sheet.frame = CGRect(x: x, y: y, width: width, height: height)
        } else {
            portrait.isHidden = true
            let y = regular ? safe.midY - height / 2 : safe.maxY - height
            sheet.frame = CGRect(x: safe.midX - width / 2, y: y, width: width, height: height)
        }
    }

    override func accessibilityPerformEscape() -> Bool {
        sb_card_menu_close()
        return true
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        artwork.clear()
    }

    @objc private func dragDown(_ gesture: UIPanGestureRecognizer) {
        guard !anchored else { return }
        let offset = max(0, gesture.translation(in: view).y)
        if gesture.state == .changed {
            sheet.transform = .init(translationX: 0, y: offset)
        } else if gesture.state == .ended || gesture.state == .cancelled {
            if gesture.state == .ended && (offset > 92 || gesture.velocity(in: view).y > 780) {
                sb_card_menu_close()
            }
            UIView.animate(withDuration: 0.18) { self.sheet.transform = .identity }
        }
    }

    func update(opened: Bool) {
        let now = CACurrentMediaTime()
        guard opened || !hasUpdated || now >= nextRefresh else { return }
        nextRefresh = now + 0.4
        hasUpdated = true
        var facts = [CChar](repeating: 0, count: 240)
        var art = [CChar](repeating: 0, count: 1200)
        let factsCapacity = facts.count
        let artCapacity = art.count
        let info = sb_card_menu_info(&facts, factsCapacity, &art, artCapacity)
        revision = info.revision
        channel = info.channel != 0
        let visibleAnchor = info.has_anchor != 0
        anchor = visibleAnchor ? CGRect(x: CGFloat(info.x), y: CGFloat(info.y),
                                         width: CGFloat(info.width), height: CGFloat(info.height)) : nil
        if opened {
            view.semanticContentAttribute = i18n_rtl() != 0 ? .forceRightToLeft : .forceLeftToRight
            view.setNeedsLayout()
            sheet.transform = .identity
        }
        let title = panelString(info.title)
        let episode = panelString(info.episode)
        let metadata = [String(cString: facts), panelString(info.rating)].filter { !$0.isEmpty }.joined(separator: " · ")
        let description = panelString(info.description)
        if titleLabel.text != title || episodeLabel.text != episode || factsLabel.text != metadata ||
           descriptionLabel.text != description {
            titleLabel.text = title
            episodeLabel.text = episode
            episodeLabel.isHidden = episode.isEmpty
            factsLabel.text = metadata
            factsLabel.isHidden = metadata.isEmpty
            descriptionLabel.text = description
            descriptionLabel.isHidden = description.isEmpty
            previousHeaderHeight = -1
            view.setNeedsLayout()
        }

        let nextURL = String(cString: art)
        if nextURL != artURL {
            artURL = nextURL
            artRequest?.cancel()
            image.image = nil
            portrait.image = nil
            artRequest = artwork.request(poster: nextURL, backdrop: "", pixels: 280) { [weak self] result in
                guard let self, self.artURL == nextURL else { return }
                self.image.image = result?.image
                self.portrait.image = result?.image
                self.view.setNeedsLayout()
            }
        }

        let snapshot = PanelSnapshot()
        sb_card_menu_snapshot(revision, PanelSnapshot.emit, Unmanaged.passUnretained(snapshot).toOpaque())
        let sections = snapshot.sections.filter { !$0.rows.isEmpty }
        if opened { view.layoutIfNeeded() }
        list.show(sections, preserveScroll: !opened)
        if rowCount != list.displayedRowCount {
            rowCount = list.displayedRowCount
            view.setNeedsLayout()
        }
        if opened { UIAccessibility.post(notification: .screenChanged, argument: titleLabel) }
    }

    func pause() {
        artRequest?.cancel()
        artRequest = nil
        image.image = nil
        artURL = ""
        portrait.image = nil
        portrait.isHidden = true
        sheet.transform = .identity
        hasUpdated = false
    }

    private func resizeHeader(width: CGFloat) -> CGFloat {
        let height = mediaHeader.systemLayoutSizeFitting(CGSize(width: width, height: 0),
            withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel).height.rounded(.up)
        if height != previousHeaderHeight || mediaHeader.frame.width != width {
            previousHeaderHeight = height
            mediaHeader.frame = CGRect(x: 0, y: 0, width: width, height: height)
            list.table.tableHeaderView = mediaHeader
        }
        return height
    }

}

@MainActor @_cdecl("sb_native_card_menu_create")
func createCardMenu() -> UnsafeMutableRawPointer {
    Unmanaged.passRetained(CardMenuViewController()).toOpaque()
}

@MainActor @_cdecl("sb_native_card_menu_update")
func updateCardMenu(_ address: UnsafeMutableRawPointer, _ opened: Int32) {
    Unmanaged<CardMenuViewController>.fromOpaque(address).takeUnretainedValue().update(opened: opened != 0)
}

@MainActor @_cdecl("sb_native_card_menu_pause")
func pauseCardMenu(_ address: UnsafeMutableRawPointer) {
    Unmanaged<CardMenuViewController>.fromOpaque(address).takeUnretainedValue().pause()
}
