import UIKit

@MainActor
final class TitleHeaderView: UIView {
    struct Model: Equatable {
        var title = "", summary = "", facts = "", genres = "", awards = "", country = "", rating = "", collection = ""
        var background = "", logo = "", mark = "", play = ""
        var ready = false, best = false, trailer = false, inLibrary = false, watched = false, showMark = false, marked = false
        var progress: Float = 0
    }

    private let background = UIImageView()
    private let logo = UIImageView()
    private let artShade = CAGradientLayer()
    private let sideShade = CAGradientLayer()
    private let stack = UIStackView()
    private var artHeight: NSLayoutConstraint?
    private var detailsTop: NSLayoutConstraint?
    private var logoHeight: NSLayoutConstraint?
    private var logoWidth: NSLayoutConstraint?
    private var summaryWidth: NSLayoutConstraint?
    private var leading: NSLayoutConstraint?
    private var trailing: NSLayoutConstraint?
    private var unit: CGFloat = 0.57
    private var lastSize = CGSize.zero
    private let title = UILabel()
    private let facts = UILabel()
    private let descriptionLabel = UILabel()
    private let best = UILabel()
    private let buttons = UIStackView()
    private let scroll = UIScrollView()
    private let progress = UIProgressView(progressViewStyle: .default)
    private var previous: Model?
    private var expanded = false
    private var artRequest: Operation?
    private var logoRequest: Operation?
    private var action: ((Int) -> Void)?
    var layoutChanged: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        background.contentMode = .scaleAspectFill
        background.clipsToBounds = true
        background.backgroundColor = ReferenceAppearance.page
        background.translatesAutoresizingMaskIntoConstraints = false
        addSubview(background)
        let artHeight = background.heightAnchor.constraint(equalToConstant: 224)
        self.artHeight = artHeight
        NSLayoutConstraint.activate([
            artHeight, background.topAnchor.constraint(equalTo: topAnchor),
            background.leadingAnchor.constraint(equalTo: leadingAnchor),
            background.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        artShade.colors = [UIColor.black.withAlphaComponent(0.36).cgColor, UIColor.clear.cgColor, ReferenceAppearance.page.cgColor]
        artShade.locations = [0, 0.30, 1]
        sideShade.colors = [ReferenceAppearance.page.withAlphaComponent(0.80).cgColor, ReferenceAppearance.page.withAlphaComponent(0).cgColor]
        sideShade.startPoint = CGPoint(x: 0, y: 0.5)
        sideShade.endPoint = CGPoint(x: 0.66, y: 0.5)
        background.layer.addSublayer(artShade)
        background.layer.addSublayer(sideShade)
        background.accessibilityElementsHidden = true
        logo.contentMode = .scaleAspectFit
        logo.isHidden = true
        let logoHeight = logo.heightAnchor.constraint(equalToConstant: 56)
        logoHeight.priority = .defaultHigh
        logoHeight.isActive = true
        self.logoHeight = logoHeight
        logo.isAccessibilityElement = true
        logo.accessibilityTraits = .header
        title.font = .preferredFont(forTextStyle: .title1)
        title.accessibilityTraits = .header
        facts.font = .preferredFont(forTextStyle: .subheadline)
        facts.textColor = .secondaryLabel
        descriptionLabel.font = .preferredFont(forTextStyle: .body)
        descriptionLabel.isUserInteractionEnabled = true
        descriptionLabel.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(toggleSummary)))
        best.font = .preferredFont(forTextStyle: .footnote)
        best.textColor = .secondaryLabel
        for label in [title, facts, descriptionLabel, best] {
            label.adjustsFontForContentSizeCategory = true
            label.numberOfLines = 0
        }
        descriptionLabel.numberOfLines = 4
        scroll.showsHorizontalScrollIndicator = false
        buttons.spacing = 6
        buttons.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(buttons)
        [logo, title, facts, scroll, progress, best, descriptionLabel].forEach(stack.addArrangedSubview)
        stack.axis = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        let detailsTop = stack.topAnchor.constraint(equalTo: topAnchor, constant: 176)
        let leading = stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16)
        let trailing = stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16)
        let logoWidth = logo.widthAnchor.constraint(equalToConstant: 180)
        let summaryWidth = descriptionLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 640)
        self.detailsTop = detailsTop
        self.leading = leading
        self.trailing = trailing
        self.logoWidth = logoWidth
        self.summaryWidth = summaryWidth
        NSLayoutConstraint.activate([
            detailsTop, leading, trailing, logoWidth, summaryWidth,
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
            logo.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor),
            scroll.widthAnchor.constraint(equalTo: stack.widthAnchor),
            progress.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor),
            progress.widthAnchor.constraint(equalToConstant: 124),
            buttons.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            buttons.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            buttons.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            buttons.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            buttons.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
            scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
    }

    required init?(coder: NSCoder) { nil }

    var navigationArtwork: UIImage? { logo.image }

    func titleCenter(in view: UIView) -> CGFloat {
        let element: UIView = logo.isHidden ? title : logo
        return element.convert(CGPoint(x: element.bounds.midX, y: element.bounds.midY), to: view).y
    }

    func prepareLayout(width: CGFloat, height: CGFloat, navigationTop: CGFloat) {
        let size = CGSize(width: width, height: height)
        let newUnit = ReferenceAppearance.pointsPerUnit(width: window?.bounds.width ?? width)
        let layoutChanged = size != lastSize || abs(unit - newUnit) > 0.005
        let wide = width > height
        let cover = wide ? height : min(height * 0.62, width * 9 / 16 + navigationTop + 20 * newUnit)
        let top = wide ? height * (sb_sidebar_available() != 0 ? 0.16 : 0.04) : max(0, cover - 70 * newUnit - navigationTop)
        if artHeight?.constant != cover { artHeight?.constant = cover }
        if detailsTop?.constant != top { detailsTop?.constant = top }
        guard layoutChanged else { return }
        lastSize = size
        unit = newUnit
        leading?.constant = 28 * unit
        trailing?.constant = -28 * unit
        let logoWidth = wide ? width * 0.30 : width >= 620 ? min(width * 0.42, 560 * unit) : width * 0.60
        self.logoWidth?.constant = logoWidth
        self.logoHeight?.constant = logoWidth * 0.36
        summaryWidth?.constant = wide ? width * 0.46 : 1100 * unit
        sideShade.isHidden = !wide
        title.font = ReferenceAppearance.font(46 * unit, weight: 800, textStyle: .largeTitle)
        facts.font = ReferenceAppearance.font(22 * unit, weight: 600, textStyle: .subheadline)
        best.font = ReferenceAppearance.font(18 * unit, weight: 600, textStyle: .footnote)
        descriptionLabel.font = ReferenceAppearance.font(25 * unit, weight: 400, textStyle: .body)
        progress.progressTintColor = NativeStyle.color(sb_panel_accent())
        updateSummary()
        if let previous { configureButtons(previous) }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        artShade.frame = background.bounds
        sideShade.frame = background.bounds
        CATransaction.commit()
    }

    func show(_ model: Model, newTitle: Bool, artwork: PosterArtwork, action: @escaping (Int) -> Void) {
        self.action = action
        if newTitle {
            expanded = false
            scroll.setContentOffset(.zero, animated: false)
        }
        guard model != previous || newTitle else { return }
        let old = previous
        previous = model
        title.text = model.title
        logo.accessibilityLabel = model.title
        facts.text = [model.facts, model.genres, model.awards, model.country, model.rating]
            .filter { !$0.isEmpty }.joined(separator: "\n")
        facts.isHidden = facts.text?.isEmpty ?? true
        descriptionLabel.text = model.summary
        descriptionLabel.isHidden = model.summary.isEmpty
        updateSummary()
        progress.isHidden = !(model.progress > 0.01 && model.progress < 0.995)
        progress.progress = model.progress
        best.isHidden = !model.best
        best.text = panelText("Plays the best stream. Hold Play to choose one")
        if newTitle || old?.background != model.background {
            artRequest?.cancel()
            background.image = nil
            artRequest = artwork.request(poster: model.background, backdrop: "", pixels: 860) { [weak self] result in
                if self?.previous?.background == model.background { self?.background.image = result?.image }
            }
        }
        if newTitle || old?.logo != model.logo {
            logoRequest?.cancel()
            logo.image = nil
            logo.isHidden = true
            title.isHidden = false
            logoRequest = artwork.request(poster: model.logo, backdrop: "", pixels: 400) { [weak self] result in
                guard let self, self.previous?.logo == model.logo else { return }
                self.logo.image = result?.image
                self.logo.isHidden = result == nil
                self.title.isHidden = result != nil
                self.layoutChanged?()
            }
        }
        if newTitle || old?.play != model.play || old?.ready != model.ready || old?.trailer != model.trailer ||
            old?.inLibrary != model.inLibrary || old?.watched != model.watched || old?.mark != model.mark ||
            old?.collection != model.collection || old?.showMark != model.showMark || old?.marked != model.marked {
            configureButtons(model)
        }
    }

    private func configureButtons(_ model: Model) {
        buttons.arrangedSubviews.forEach { $0.removeFromSuperview() }
        add(model.play, "play", fallback: "play.fill", SB_TITLE_PLAY, selected: true, secondary: ("Choose a stream", SB_TITLE_STREAMS))
        add(panelText("Download"), "ph_down", fallback: "arrow.down.to.line", SB_TITLE_DOWNLOAD,
            enabled: model.ready, secondary: ("Choose what to download", SB_TITLE_DOWNLOAD_STREAMS))
        add(panelText("My List"), model.inLibrary ? "ph_lib" : "ph_plus", fallback: "plus", SB_TITLE_LIBRARY, selected: model.inLibrary)
        if model.trailer { add(panelText("Trailer"), "trailer", fallback: "film", SB_TITLE_TRAILER) }
        add(panelText("Watched"), model.watched ? "check" : "eye", fallback: "eye", SB_TITLE_WATCHED, selected: model.watched)
        if model.showMark { add(model.mark, "ph_heart", fallback: "heart", SB_TITLE_MARK, selected: model.marked) }
        if !model.collection.isEmpty { add(model.collection, "collection", fallback: "square.stack", SB_TITLE_COLLECTION) }
        add(panelText("Similar"), "similar", fallback: "rectangle.grid.2x2", SB_TITLE_SIMILAR)
    }

    private func add(_ text: String, _ symbol: String, fallback: String, _ command: Int, selected: Bool = false,
                     enabled: Bool = true, secondary: (String, Int)? = nil) {
        let image = ReferenceAppearance.icon(symbol, size: 40 * unit) ?? UIImage(systemName: fallback)
        let style = ReferenceAppearance.pill(text, selected: selected, unit: unit, icon: image)
        let button = UIButton(configuration: style, primaryAction: UIAction { [weak self] _ in self?.action?(command) })
        button.isEnabled = enabled
        if let secondary {
            button.menu = UIMenu(children: [
                UIAction(title: panelText(secondary.0)) { [weak self] _ in self?.action?(secondary.1) }
            ])
        }
        if selected && command != SB_TITLE_PLAY { button.accessibilityTraits.insert(.selected) }
        buttons.addArrangedSubview(button)
    }

    @objc private func toggleSummary() {
        expanded.toggle()
        updateSummary()
        layoutChanged?()
    }

    private func updateSummary() {
        descriptionLabel.numberOfLines = expanded ? 0 : lastSize.width > lastSize.height ? (sb_sidebar_available() != 0 ? 3 : 2) : 4
        descriptionLabel.accessibilityCustomActions = [UIAccessibilityCustomAction(name: panelText(expanded ? "Show less" : "Read more")) {
            [weak self] _ in self?.toggleSummary(); return self != nil
        }]
    }
}
