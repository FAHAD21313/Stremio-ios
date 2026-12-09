import UIKit

@MainActor
final class TitleRowCell: UITableViewCell {
    struct Action {
        let icon: String
        let label: String
        let enabled: Bool
        let progress: Float
        let menu: UIMenu?
        let handler: (() -> Void)?
    }

    private var imageKey = ""
    private var request: Operation?
    private var artworkImage: UIImage?
    private var action: Action?
    private lazy var actionButton = panelButton("ellipsis", label: "") { [weak self] in self?.action?.handler?() }
    private let progressBar = UIProgressView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        progressBar.isAccessibilityElement = false
        progressBar.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(progressBar)
        NSLayoutConstraint.activate([
            progressBar.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            progressBar.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            progressBar.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -3)
        ])
    }

    required init?(coder: NSCoder) { nil }

    override func prepareForReuse() {
        super.prepareForReuse()
        request?.cancel()
        request = nil
        imageKey = ""
        artworkImage = nil
        actionButton.menu = nil
        accessoryView = nil
    }

    func setContent(title: String, detail: String, artworkURL: String, symbol: String, obscured: Bool,
                    progressValue: Float, action: Action?, artwork: PosterArtwork) {
        let artKey = "\(obscured)|\(artworkURL)"
        var content = defaultContentConfiguration()
        content.text = title
        content.secondaryText = detail.isEmpty ? nil : detail
        content.textProperties.font = .preferredFont(forTextStyle: .headline)
        content.textProperties.numberOfLines = 0
        content.secondaryTextProperties.font = .preferredFont(forTextStyle: .footnote)
        content.secondaryTextProperties.numberOfLines = 0
        content.secondaryTextProperties.color = .secondaryLabel
        content.image = (imageKey == artKey ? artworkImage : nil) ?? UIImage(systemName: symbol)
        content.imageProperties.maximumSize = CGSize(width: 96, height: 54)
        if !artworkURL.isEmpty { content.imageProperties.reservedLayoutSize = CGSize(width: 96, height: 54) }
        content.imageProperties.cornerRadius = 6
        contentConfiguration = content
        if action != nil {
            if accessoryView !== actionButton {
                actionButton.frame.size = CGSize(width: 44, height: 44)
                accessoryView = actionButton
            }
            if let action {
                if self.action?.icon != action.icon { actionButton.configuration?.image = UIImage(systemName: action.icon) }
                actionButton.isEnabled = action.enabled
                actionButton.accessibilityLabel = action.label
                actionButton.accessibilityValue = action.progress > 0 && action.progress < 1
                    ? action.progress.formatted(.percent.precision(.fractionLength(0))) : nil
                if actionButton.menu == nil || action.menu == nil { actionButton.menu = action.menu }
                actionButton.showsMenuAsPrimaryAction = action.menu != nil
            }
        } else {
            accessoryView = nil
            actionButton.menu = nil
        }
        self.action = action
        progressBar.isHidden = progressValue <= 0.01 || progressValue >= 0.995
        progressBar.progress = progressValue
        contentView.bringSubviewToFront(progressBar)
        guard imageKey != artKey else { return }
        imageKey = artKey
        request?.cancel()
        artworkImage = nil
        request = artwork.request(poster: artworkURL, backdrop: "", pixels: obscured ? 9 : 240) { [weak self] result in
            guard let self, self.imageKey == artKey, let result,
                  var current = self.contentConfiguration as? UIListContentConfiguration else { return }
            self.artworkImage = result.image
            current.image = result.image
            self.contentConfiguration = current
        }
    }
}
