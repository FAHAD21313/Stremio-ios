import UIKit

@MainActor
final class StreamCardCell: UITableViewCell {
    private let plate = UIView()
    private let name = UILabel()
    private let detail = UILabel()
    private let stats = UILabel()
    private let tags = UIStackView()
    private let peerBadge = UIButton(type: .system)
    private let bestBadge = UIButton(type: .system)
    private var openExternal: (() -> Void)?
    private lazy var external = panelButton("arrow.up.right.square", label: "") { [weak self] in self?.openExternal?() }

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        plate.translatesAutoresizingMaskIntoConstraints = false
        plate.layer.borderWidth = 0.75
        contentView.addSubview(plate)
        for label in [name, detail, stats] {
            label.numberOfLines = 0
            label.adjustsFontForContentSizeCategory = true
        }
        name.textColor = ReferenceAppearance.text
        detail.textColor = UIColor.white.withAlphaComponent(0.78)
        stats.textColor = UIColor.white.withAlphaComponent(0.52)
        for badge in [peerBadge, bestBadge] {
            badge.isUserInteractionEnabled = false
            badge.setContentHuggingPriority(.required, for: .horizontal)
        }
        tags.addArrangedSubview(peerBadge)
        tags.addArrangedSubview(bestBadge)
        tags.spacing = 5
        tags.alignment = .center
        let headline = UIStackView(arrangedSubviews: [name, tags, UIView()])
        headline.spacing = 6
        headline.alignment = .center
        name.setContentHuggingPriority(.required, for: .horizontal)
        let copy = UIStackView(arrangedSubviews: [headline, detail, stats])
        copy.axis = .vertical
        copy.alignment = .fill
        copy.spacing = 4
        for child in [copy, external] {
            child.translatesAutoresizingMaskIntoConstraints = false
            plate.addSubview(child)
        }
        NSLayoutConstraint.activate([
            plate.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 3),
            plate.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -3),
            plate.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            plate.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            copy.leadingAnchor.constraint(equalTo: plate.leadingAnchor, constant: 12),
            copy.trailingAnchor.constraint(equalTo: external.leadingAnchor, constant: -4),
            copy.topAnchor.constraint(equalTo: plate.topAnchor, constant: 10),
            copy.bottomAnchor.constraint(equalTo: plate.bottomAnchor, constant: -10),
            external.trailingAnchor.constraint(equalTo: plate.trailingAnchor, constant: -7),
            external.centerYAnchor.constraint(equalTo: plate.centerYAnchor),
            plate.heightAnchor.constraint(greaterThanOrEqualTo: external.heightAnchor, constant: 6)
        ])
    }

    required init?(coder: NSCoder) { nil }

    override func prepareForReuse() {
        super.prepareForReuse()
        openExternal = nil
    }

    override func setHighlighted(_ highlighted: Bool, animated: Bool) {
        super.setHighlighted(highlighted, animated: animated)
        plate.alpha = highlighted ? 0.72 : 1
    }

    func render(title: String, description: String, metrics: String, p2p: Bool, best: Bool,
                accent: UInt32, unit: CGFloat, externalTitle: String, onExternal: @escaping () -> Void) {
        name.text = title
        name.font = ReferenceAppearance.font(24 * unit, weight: 800, textStyle: .headline)
        detail.text = description
        detail.isHidden = description.isEmpty
        detail.font = ReferenceAppearance.font(21 * unit, weight: 500, textStyle: .footnote)
        stats.text = metrics
        stats.isHidden = metrics.isEmpty
        stats.font = ReferenceAppearance.font(20 * unit, weight: 700, textStyle: .footnote)
        tags.isHidden = !p2p && !best
        peerBadge.isHidden = !p2p
        bestBadge.isHidden = !best
        peerBadge.configuration = badge("P2P", unit: unit, tint: accent, strong: false)
        bestBadge.configuration = badge(panelText("Best fit"), unit: unit, tint: accent, strong: true)
        plate.layer.cornerRadius = 22 * unit
        plate.layer.borderColor = (best ? ReferenceAppearance.tint(accent, alpha: 0.7) : UIColor.clear).cgColor
        plate.backgroundColor = best ? ReferenceAppearance.tint(accent, alpha: 0.18) : UIColor.white.withAlphaComponent(0.035)
        external.configuration?.image = ReferenceAppearance.icon("ph_ext", size: 44 * unit) ?? UIImage(systemName: "arrow.up.right.square")
        external.configuration?.baseForegroundColor = UIColor.white.withAlphaComponent(0.67)
        external.accessibilityLabel = externalTitle
        openExternal = onExternal
    }

    private func badge(_ title: String, unit: CGFloat, tint: UInt32, strong: Bool) -> UIButton.Configuration {
        var config = ReferenceAppearance.pill(title, unit: unit)
        config.contentInsets = .init(top: 3, leading: 6, bottom: 3, trailing: 6)
        config.background.backgroundColor = ReferenceAppearance.tint(tint, alpha: strong ? 1 : 0.42)
        config.background.strokeWidth = 0
        let font = ReferenceAppearance.font(19 * unit, weight: 800, textStyle: .caption1)
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var result = attributes
            result.font = font
            return result
        }
        return config
    }
}
