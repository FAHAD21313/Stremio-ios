import UIKit

@MainActor
final class DownloadListCell: UICollectionViewListCell {
    private var poster = ""
    private var request: Operation?
    private var image: UIImage?
    private let progress = UIProgressView(progressViewStyle: .default)

    override init(frame: CGRect) {
        super.init(frame: frame)
        progress.translatesAutoresizingMaskIntoConstraints = false
        progress.isAccessibilityElement = false
        contentView.addSubview(progress)
        NSLayoutConstraint.activate([
            progress.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            progress.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            progress.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -3)
        ])
    }

    required init?(coder: NSCoder) { nil }

    override func prepareForReuse() {
        super.prepareForReuse()
        request?.cancel()
        request = nil
        image = nil
        poster = ""
    }

    func showProgress(_ value: Float?) {
        progress.isHidden = value == nil
        progress.progress = value ?? 0
        contentView.bringSubviewToFront(progress)
    }

    func show(_ url: String, in configuration: UIListContentConfiguration, using artwork: PosterArtwork) {
        var configuration = configuration
        if poster == url, let image { configuration.image = image }
        contentConfiguration = configuration
        guard poster != url else { return }
        request?.cancel()
        image = nil
        poster = url
        request = artwork.request(poster: url, backdrop: "", pixels: 144) { [weak self] result in
            guard let self, self.poster == url, let result,
                  var current = self.contentConfiguration as? UIListContentConfiguration else { return }
            self.image = result.image
            current.image = result.image
            self.contentConfiguration = current
        }
    }
}
