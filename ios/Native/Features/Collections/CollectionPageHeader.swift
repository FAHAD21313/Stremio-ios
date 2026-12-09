import UIKit

@MainActor
final class CollectionPageHeader: UICollectionReusableView {
    struct Model: Equatable {
        var imageURL = ""
        var summary = ""
        var overview = ""
        var watched = ""
        var play = ""
        var progress: Float = 0
        var collection = false
        var person = false
        var expanded = false
        var inLibrary = false
        var allWatched = false
        var downloaded = false

        func layoutChanged(comparedTo other: Model) -> Bool {
            imageURL.isEmpty != other.imageURL.isEmpty || summary != other.summary || overview != other.overview ||
                watched.isEmpty != other.watched.isEmpty || play != other.play || (progress > 0) != (other.progress > 0) ||
                collection != other.collection || person != other.person || expanded != other.expanded
        }
    }

    private let image = UIImageView()
    private let summary = UILabel()
    private let watched = UILabel()
    private let overview = UILabel()
    private let progress = UIProgressView(progressViewStyle: .default)
    private var action: ((Int?) -> Void)?
    private var request: Operation?
    private var imageURL = ""
    private var imageHeight: NSLayoutConstraint!
    private lazy var playButton = button("play.fill", action: SB_COLLECTION_PLAY)
    private lazy var library = button("books.vertical", action: SB_COLLECTION_LIBRARY)
    private lazy var watch = button("eye", action: SB_COLLECTION_WATCHED)
    private lazy var download = button("arrow.down.to.line", action: SB_COLLECTION_DOWNLOAD)
    private lazy var controls = UIStackView(arrangedSubviews: [playButton, library, watch, download])

    override init(frame: CGRect) {
        super.init(frame: frame)
        image.clipsToBounds = true
        image.layer.cornerRadius = 16
        image.accessibilityElementsHidden = true
        imageHeight = image.heightAnchor.constraint(equalToConstant: 160)
        imageHeight.priority = .defaultHigh
        imageHeight.isActive = true
        summary.font = .preferredFont(forTextStyle: .subheadline)
        watched.font = .preferredFont(forTextStyle: .footnote)
        overview.font = .preferredFont(forTextStyle: .body)
        for label in [summary, watched, overview] {
            label.numberOfLines = 0
            label.adjustsFontForContentSizeCategory = true
        }
        summary.textColor = .secondaryLabel
        watched.textColor = .secondaryLabel
        overview.textColor = .label
        overview.isUserInteractionEnabled = true
        overview.accessibilityTraits = .button
        overview.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(toggleOverview)))
        controls.spacing = 4
        controls.alignment = .center
        playButton.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let stack = UIStackView(arrangedSubviews: [image, summary, watched, controls, progress, overview])
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12)
        ])
    }

    required init?(coder: NSCoder) { nil }

    override func prepareForReuse() {
        super.prepareForReuse()
        request?.cancel()
        request = nil
        image.image = nil
        imageURL = ""
    }

    func show(_ model: Model, artwork: PosterArtwork?, action: ((Int?) -> Void)?) {
        self.action = action
        image.isHidden = model.imageURL.isEmpty
        image.contentMode = model.person ? .scaleAspectFit : .scaleAspectFill
        imageHeight.constant = model.person ? 110 : 180
        if let artwork, model.imageURL != imageURL {
            imageURL = model.imageURL
            request?.cancel()
            image.image = nil
            request = artwork.request(poster: model.imageURL, backdrop: "", pixels: model.person ? 280 : 840) { [weak self] result in
                if self?.imageURL == model.imageURL { self?.image.image = result?.image }
            }
        }
        summary.text = model.summary
        summary.isHidden = model.summary.isEmpty
        watched.text = model.watched
        watched.isHidden = model.watched.isEmpty
        overview.text = model.overview
        overview.isHidden = model.overview.isEmpty
        overview.numberOfLines = model.expanded ? 0 : 3
        overview.accessibilityCustomActions = model.overview.isEmpty ? nil : [
            UIAccessibilityCustomAction(name: panelText(model.expanded ? "Show less" : "Read more")) { [weak self] _ in
                self?.toggleOverview()
                return self != nil
            }
        ]
        controls.isHidden = model.play.isEmpty
        progress.isHidden = model.progress == 0
        progress.progress = model.progress
        playButton.configuration?.title = model.play
        playButton.configuration?.imagePadding = 8
        playButton.accessibilityLabel = model.play
        update(library, symbol: model.inLibrary ? "books.vertical.fill" : "books.vertical",
               label: model.inLibrary ? "Remove from Library" : "Add to Library")
        update(watch, symbol: model.allWatched ? "checkmark.circle.fill" : "eye",
               label: model.allWatched ? "Mark as unwatched" : "Mark as watched")
        update(download, symbol: model.downloaded ? "checkmark.circle" : "arrow.down.to.line",
               label: model.downloaded ? "Downloaded" : "Download")
    }

    private func button(_ symbol: String, action: Int) -> UIButton {
        panelButton(symbol, label: "") { [weak self] in self?.action?(action) }
    }

    private func update(_ button: UIButton, symbol: String, label: String) {
        button.configuration?.image = UIImage(systemName: symbol)
        button.accessibilityLabel = panelText(label)
    }

    @objc private func toggleOverview() { action?(nil) }

}
