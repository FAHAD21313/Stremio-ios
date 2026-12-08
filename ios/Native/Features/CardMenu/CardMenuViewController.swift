import UIKit

@MainActor
private final class CardMenuViewController: UIViewController {
    private let list = PanelList()
    private let shade = UIControl()
    private let sheet = UIView()
    private let artwork = PosterArtwork()
    private let image = UIImageView()
    private let titleLabel = UILabel()
    private let episodeLabel = UILabel()
    private let factsLabel = UILabel()
    private let descriptionLabel = UILabel()
    private let mediaHeader = UIView()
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

        shade.backgroundColor = UIColor.black.withAlphaComponent(0.48)
        shade.isAccessibilityElement = false
        shade.addAction(UIAction { _ in sb_card_menu_close() }, for: .touchUpInside)
        view.addSubview(shade)
        sheet.backgroundColor = .systemGroupedBackground
        sheet.layer.cornerRadius = 24
        sheet.layer.cornerCurve = .continuous
        sheet.clipsToBounds = true
        view.addSubview(sheet)

        let close = panelButton("xmark.circle.fill", label: panelText("Close")) { sb_card_menu_close() }
        close.translatesAutoresizingMaskIntoConstraints = false
        list.table.translatesAutoresizingMaskIntoConstraints = false
        sheet.addSubview(close)
        sheet.addSubview(list.table)
        NSLayoutConstraint.activate([
            close.trailingAnchor.constraint(equalTo: sheet.trailingAnchor, constant: -8),
            close.topAnchor.constraint(equalTo: sheet.topAnchor, constant: 5),
            list.table.leadingAnchor.constraint(equalTo: sheet.leadingAnchor),
            list.table.trailingAnchor.constraint(equalTo: sheet.trailingAnchor),
            list.table.topAnchor.constraint(equalTo: close.bottomAnchor),
            list.table.bottomAnchor.constraint(equalTo: sheet.bottomAnchor, constant: -8)
        ])

        image.contentMode = .scaleAspectFill
        image.clipsToBounds = true
        image.layer.cornerRadius = 8
        image.backgroundColor = NativeStyle.surface
        image.widthAnchor.constraint(equalToConstant: 88).isActive = true
        image.heightAnchor.constraint(equalToConstant: 132).isActive = true
        titleLabel.font = .preferredFont(forTextStyle: .title2)
        titleLabel.accessibilityTraits = .header
        episodeLabel.font = .preferredFont(forTextStyle: .subheadline)
        factsLabel.font = .preferredFont(forTextStyle: .footnote)
        factsLabel.textColor = .secondaryLabel
        descriptionLabel.font = .preferredFont(forTextStyle: .footnote)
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
        close.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(dragDown(_:))))
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        shade.frame = view.bounds
        let safe = view.safeAreaLayoutGuide.layoutFrame.insetBy(dx: 8, dy: 8)
        guard safe.width > 0, safe.height > 0 else { return }
        if safe.width >= 640, let anchor {
            let width = min(safe.width, 380)
            let height = min(safe.height, 568)
            let gap: CGFloat = 10
            let right = view.bounds.width * anchor.maxX + gap
            let left = view.bounds.width * anchor.minX - gap - width
            let x = right + width <= safe.maxX ? right : left >= safe.minX ? left : safe.midX - width / 2
            let cardY = view.bounds.height * anchor.midY
            let y = min(max(safe.minY, cardY - height * 0.38), safe.maxY - height)
            sheet.frame = CGRect(x: x, y: y, width: width, height: height)
        } else {
            let width = min(safe.width, 510)
            let height = min(safe.height, max(260, safe.height * 0.86))
            sheet.frame = CGRect(x: safe.midX - width / 2, y: safe.maxY - height, width: width, height: height)
        }
        resizeHeader()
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
        guard anchor == nil || view.bounds.width < 640 else { return }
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
            resizeHeader()
        }

        let nextURL = String(cString: art)
        if nextURL != artURL {
            artURL = nextURL
            artRequest?.cancel()
            image.image = nil
            artRequest = artwork.request(poster: nextURL, backdrop: "", pixels: 280) { [weak self] result in
                if self?.artURL == nextURL { self?.image.image = result?.image }
            }
        }

        let snapshot = PanelSnapshot()
        sb_card_menu_snapshot(revision, PanelSnapshot.emit, Unmanaged.passUnretained(snapshot).toOpaque())
        list.show(snapshot.sections.filter { !$0.rows.isEmpty }, preserveScroll: !opened)
        if opened { UIAccessibility.post(notification: .screenChanged, argument: titleLabel) }
    }

    func pause() {
        artRequest?.cancel()
        artRequest = nil
        image.image = nil
        artURL = ""
        sheet.transform = .identity
        hasUpdated = false
    }

    private func resizeHeader() {
        let width = list.table.bounds.width
        guard width > 0 else { return }
        let height = mediaHeader.systemLayoutSizeFitting(CGSize(width: width, height: 0),
            withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel).height.rounded(.up)
        guard height != previousHeaderHeight || mediaHeader.frame.width != width else { return }
        previousHeaderHeight = height
        mediaHeader.frame = CGRect(x: 0, y: 0, width: width, height: height)
        list.table.tableHeaderView = mediaHeader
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
