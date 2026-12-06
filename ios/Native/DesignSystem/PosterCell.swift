import UIKit

final class PosterCell: UICollectionViewCell {
    static let identifier = "Poster"

    private let image = UIImageView()
    private let name = UILabel()
    private let watched = UIImageView(image: UIImage(systemName: "checkmark.circle.fill"))
    private let downloaded = UIImageView(image: UIImage(systemName: "arrow.down.circle.fill"))
    private let progress = UIProgressView(progressViewStyle: .default)
    private let scrim = CAGradientLayer()
    var request: Operation?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        accessibilityTraits = .button
        contentView.backgroundColor = NativeStyle.surface
        contentView.layer.cornerRadius = 10
        contentView.clipsToBounds = true

        image.contentMode = .scaleAspectFill
        image.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(image)

        scrim.colors = [UIColor.clear.cgColor, UIColor.black.withAlphaComponent(0.88).cgColor]
        contentView.layer.addSublayer(scrim)
        name.font = .preferredFont(forTextStyle: .subheadline)
        name.adjustsFontForContentSizeCategory = true
        name.textColor = .white
        name.numberOfLines = 4
        name.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(name)

        let badges = UIStackView(arrangedSubviews: [downloaded, watched])
        badges.spacing = 4
        badges.translatesAutoresizingMaskIntoConstraints = false
        let symbol = UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold)
        for badge in [downloaded, watched] {
            badge.preferredSymbolConfiguration = symbol
            badge.contentMode = .scaleAspectFit
        }
        contentView.addSubview(badges)
        progress.translatesAutoresizingMaskIntoConstraints = false
        progress.trackTintColor = UIColor.white.withAlphaComponent(0.35)
        contentView.addSubview(progress)
        NSLayoutConstraint.activate([
            image.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            image.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            image.topAnchor.constraint(equalTo: contentView.topAnchor),
            image.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            badges.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
            badges.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -6),
            name.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 8),
            name.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -8),
            name.bottomAnchor.constraint(equalTo: progress.topAnchor, constant: -5),
            progress.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 8),
            progress.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -8),
            progress.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -6)
        ])
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = contentView.bounds.size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        scrim.frame = CGRect(x: 0, y: size.height * 0.35, width: size.width, height: size.height * 0.65)
        CATransaction.commit()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        request?.cancel()
        request = nil
        apply(nil)
        accessibilityCustomActions = nil
    }

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)
        contentView.layer.borderColor = tintColor.cgColor
        contentView.layer.borderWidth = isFocused ? 3 : 0
    }

    func configure(title: String, card: SBLibraryCard, accent: UIColor) {
        name.text = title
        accessibilityLabel = title
        apply(nil)
        updateBadges(card, accent: accent)
    }

    func updateBadges(_ card: SBLibraryCard, accent: UIColor) {
        watched.isHidden = card.watched == 0
        downloaded.isHidden = card.downloaded == 0
        watched.tintColor = accent
        downloaded.tintColor = accent
        progress.progressTintColor = accent
        progress.isHidden = !(card.progress > 0.01 && card.progress < 0.995)
        progress.progress = card.progress

        var values: [String] = []
        if card.watched != 0 { values.append(String(cString: T("Watched"))) }
        if card.downloaded != 0 { values.append(String(cString: T("Downloaded"))) }
        if !progress.isHidden {
            values.append(Double(card.progress).formatted(.percent.precision(.fractionLength(0))))
        }
        accessibilityValue = values.isEmpty ? nil : values.joined(separator: ", ")
    }

    func apply(_ result: PosterArtwork.Result?) {
        image.image = result?.image
        let isPoster = result?.isPoster == true
        name.isHidden = isPoster
        scrim.isHidden = isPoster
    }

    func acknowledgeHold() {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let shake = CAKeyframeAnimation(keyPath: "transform.translation.x")
        shake.values = [0, -5, 4, -2, 0]
        shake.duration = 0.24
        contentView.layer.add(shake, forKey: "hold")
    }
}
