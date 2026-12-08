import UIKit

@MainActor
final class PanelArtworkCell: UITableViewCell {
    static let identifier = "Panel artwork row"
    private let rowContent = UIListContentView(configuration: UIListContentConfiguration.subtitleCell())
    private let artworkStrip = UIStackView()
    private var requests: [Operation] = []
    private var currentURLs: [String] = []

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        artworkStrip.spacing = 6
        artworkStrip.distribution = .fillEqually
        artworkStrip.isAccessibilityElement = false
        for _ in 0..<6 {
            let image = UIImageView()
            image.backgroundColor = NativeStyle.surface
            image.contentMode = .scaleAspectFill
            image.layer.cornerRadius = 6
            image.clipsToBounds = true
            artworkStrip.addArrangedSubview(image)
        }
        for child in [rowContent, artworkStrip] {
            child.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(child)
        }
        let margins = contentView.layoutMarginsGuide
        NSLayoutConstraint.activate([
            rowContent.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            rowContent.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            rowContent.topAnchor.constraint(equalTo: contentView.topAnchor),
            artworkStrip.leadingAnchor.constraint(equalTo: margins.leadingAnchor),
            artworkStrip.trailingAnchor.constraint(lessThanOrEqualTo: margins.trailingAnchor),
            artworkStrip.topAnchor.constraint(equalTo: rowContent.bottomAnchor),
            artworkStrip.bottomAnchor.constraint(equalTo: margins.bottomAnchor, constant: -3),
            artworkStrip.heightAnchor.constraint(equalToConstant: 54),
            artworkStrip.widthAnchor.constraint(lessThanOrEqualToConstant: 264)
        ])
        let width = artworkStrip.widthAnchor.constraint(equalTo: margins.widthAnchor)
        width.priority = .defaultHigh
        width.isActive = true
    }

    required init?(coder: NSCoder) { nil }

    override func prepareForReuse() {
        super.prepareForReuse()
        stopLoading()
        for case let image as UIImageView in artworkStrip.arrangedSubviews { image.image = nil }
    }

    func configure(_ content: UIListContentConfiguration) {
        rowContent.configuration = content
        accessibilityLabel = content.text
        accessibilityHint = content.secondaryText
    }

    func load(_ urls: [String], using artwork: PosterArtwork) {
        guard currentURLs != urls else { return }
        stopLoading()
        currentURLs = urls
        for (index, view) in artworkStrip.arrangedSubviews.enumerated() {
            guard let image = view as? UIImageView else { continue }
            image.image = nil
            guard urls.indices.contains(index), !urls[index].isEmpty else { continue }
            if let request = artwork.request(poster: urls[index], backdrop: "", pixels: 128, completion: { [weak image] result in
                image?.image = result?.image
            }) {
                requests.append(request)
            }
        }
    }

    func stopLoading() {
        requests.forEach { $0.cancel() }
        requests.removeAll(keepingCapacity: true)
        currentURLs.removeAll(keepingCapacity: true)
    }
}
