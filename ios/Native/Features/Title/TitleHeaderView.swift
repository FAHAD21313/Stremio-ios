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
        background.layer.cornerRadius = 16
        background.backgroundColor = NativeStyle.surface
        background.heightAnchor.constraint(equalToConstant: 224).isActive = true
        background.accessibilityElementsHidden = true
        logo.contentMode = .scaleAspectFit
        let logoHeight = logo.heightAnchor.constraint(equalToConstant: 56)
        logoHeight.priority = .defaultHigh
        logoHeight.isActive = true
        logo.accessibilityElementsHidden = true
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
        let stack = UIStackView(arrangedSubviews: [background, logo, title, facts, scroll, progress, best, descriptionLabel])
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            buttons.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            buttons.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            buttons.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            buttons.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            buttons.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
            scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
    }

    required init?(coder: NSCoder) { nil }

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
            logoRequest = artwork.request(poster: model.logo, backdrop: "", pixels: 400) { [weak self] result in
                guard let self, self.previous?.logo == model.logo else { return }
                self.logo.image = result?.image
                self.logo.isHidden = result == nil
                self.layoutChanged?()
            }
        }
        if newTitle || old?.play != model.play || old?.ready != model.ready || old?.trailer != model.trailer ||
            old?.inLibrary != model.inLibrary || old?.watched != model.watched || old?.mark != model.mark ||
            old?.collection != model.collection || old?.showMark != model.showMark || old?.marked != model.marked {
            buttons.arrangedSubviews.forEach { $0.removeFromSuperview() }
            add(model.play, "play.fill", SB_TITLE_PLAY, selected: true, secondary: ("Choose a stream", SB_TITLE_STREAMS))
            add(panelText("Download"), "arrow.down.to.line", SB_TITLE_DOWNLOAD,
                enabled: model.ready, secondary: ("Choose what to download", SB_TITLE_DOWNLOAD_STREAMS))
            add(panelText("My List"), model.inLibrary ? "books.vertical.fill" : "plus", SB_TITLE_LIBRARY, selected: model.inLibrary)
            if model.trailer { add(panelText("Trailer"), "film", SB_TITLE_TRAILER) }
            add(panelText("Watched"), model.watched ? "checkmark.circle.fill" : "eye", SB_TITLE_WATCHED, selected: model.watched)
            if model.showMark { add(model.mark, "heart", SB_TITLE_MARK, selected: model.marked) }
            if !model.collection.isEmpty { add(model.collection, "square.stack", SB_TITLE_COLLECTION) }
            add(panelText("Similar"), "rectangle.grid.2x2", SB_TITLE_SIMILAR)
        }
    }

    private func add(_ text: String, _ symbol: String, _ command: Int, selected: Bool = false,
                     enabled: Bool = true, secondary: (String, Int)? = nil) {
        var style = selected ? UIButton.Configuration.filled() : UIButton.Configuration.tinted()
        style.image = UIImage(systemName: symbol)
        style.title = text
        style.imagePadding = 5
        style.cornerStyle = .capsule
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
        descriptionLabel.numberOfLines = expanded ? 0 : 4
        descriptionLabel.accessibilityCustomActions = [UIAccessibilityCustomAction(name: panelText(expanded ? "Show less" : "Read more")) {
            [weak self] _ in self?.toggleSummary(); return self != nil
        }]
    }
}
