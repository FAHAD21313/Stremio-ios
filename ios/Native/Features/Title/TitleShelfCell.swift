import UIKit

@MainActor
final class TitleShelfCell: UITableViewCell {
    struct Item: Equatable {
        let title: String
        let subtitle: String
        let image: String
        let selected: Bool
    }

    private let scroll = UIScrollView()
    private let shelf = UIStackView()
    private let hint = UILabel()
    private var requests: [Operation] = []
    private var shown: [Item] = []
    private var session: UInt32?
    private var usesPortraits = false
    private var unit: CGFloat = 0
    private var selectedButton: UIView?
    private var activate: ((Int) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        scroll.showsHorizontalScrollIndicator = false
        scroll.contentInsetAdjustmentBehavior = .never
        shelf.alignment = .top
        shelf.spacing = 8
        shelf.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(shelf)
        hint.numberOfLines = 0
        hint.textColor = .tertiaryLabel
        hint.adjustsFontForContentSizeCategory = true
        let column = UIStackView(arrangedSubviews: [hint, scroll])
        column.axis = .vertical
        column.spacing = 6
        column.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(column)
        NSLayoutConstraint.activate([
            column.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            column.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            column.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 3),
            column.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -6),
            shelf.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            shelf.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            shelf.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            shelf.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            shelf.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor)
        ])
    }

    required init?(coder: NSCoder) { nil }

    override func prepareForReuse() {
        super.prepareForReuse()
        requests.forEach { $0.cancel() }
        requests.removeAll()
        session = nil
        shown.removeAll()
        activate = nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if let item = selectedButton, scroll.bounds.width > 0 {
            selectedButton = nil
            let rect = item.convert(item.bounds, to: scroll).insetBy(dx: -8, dy: 0)
            scroll.scrollRectToVisible(rect, animated: false)
        }
    }

    func render(_ items: [Item], session: UInt32, portraits: Bool, hint text: String?, unit: CGFloat,
                artwork: PosterArtwork, activate: @escaping (Int) -> Void) {
        self.activate = activate
        if hint.text != text { hint.text = text }
        hint.isHidden = text == nil
        guard self.session != session || shown != items || usesPortraits != portraits || abs(self.unit - unit) > 0.005 else { return }
        hint.font = ReferenceAppearance.font(20 * unit, weight: 600, textStyle: .caption1)
        let resetOffset = self.session != session
        let previousSelection = shown.firstIndex(where: \.selected)
        self.session = session
        self.usesPortraits = portraits
        self.unit = unit
        shown = items
        requests.forEach { $0.cancel() }
        requests.removeAll(keepingCapacity: true)
        shelf.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if resetOffset { scroll.setContentOffset(.zero, animated: false) }
        selectedButton = nil
        shelf.spacing = (portraits ? 20 : 12) * unit
        for (index, item) in items.enumerated() {
            let action = UIAction { [weak self] _ in self?.activate?(index) }
            if portraits {
                addPortrait(item, artwork: artwork, action: action)
            } else {
                let chip = UIButton(configuration: ReferenceAppearance.pill(item.title, selected: item.selected, unit: unit),
                                    primaryAction: action)
                chip.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
                if item.selected {
                    chip.accessibilityTraits.insert(.selected)
                    if resetOffset || previousSelection != index { selectedButton = chip }
                }
                shelf.addArrangedSubview(chip)
            }
        }
        setNeedsLayout()
    }

    private func addPortrait(_ item: Item, artwork: PosterArtwork, action: UIAction) {
        let diameter = 102 * unit
        let photo = UIImageView(image: ReferenceAppearance.icon("ph_user", size: 44 * unit))
        photo.contentMode = .scaleAspectFill
        photo.backgroundColor = NativeStyle.surface
        photo.tintColor = .tertiaryLabel
        photo.clipsToBounds = true
        photo.layer.cornerRadius = diameter / 2
        let placeholder = UIView()
        placeholder.addSubview(photo)
        photo.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            photo.centerXAnchor.constraint(equalTo: placeholder.centerXAnchor),
            photo.topAnchor.constraint(equalTo: placeholder.topAnchor),
            photo.bottomAnchor.constraint(equalTo: placeholder.bottomAnchor),
            photo.widthAnchor.constraint(equalToConstant: diameter),
            photo.heightAnchor.constraint(equalTo: photo.widthAnchor)
        ])
        let title = text(item.title, weight: 700, size: 20 * unit, lines: 2)
        let role = text(item.subtitle, weight: 500, size: 18 * unit, lines: 1)
        title.textColor = UIColor.white.withAlphaComponent(0.8)
        role.textColor = .tertiaryLabel
        role.isHidden = item.subtitle.isEmpty
        let card = UIStackView(arrangedSubviews: [placeholder, title, role])
        card.axis = .vertical
        card.spacing = 4
        card.isUserInteractionEnabled = false
        let button = UIButton(type: .custom)
        button.addAction(action, for: .touchUpInside)
        button.accessibilityLabel = item.title
        button.accessibilityValue = item.subtitle
        card.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(card)
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: diameter + 6),
            card.leadingAnchor.constraint(equalTo: button.leadingAnchor),
            card.trailingAnchor.constraint(equalTo: button.trailingAnchor),
            card.topAnchor.constraint(equalTo: button.topAnchor),
            card.bottomAnchor.constraint(equalTo: button.bottomAnchor)
        ])
        photo.contentMode = .center
        shelf.addArrangedSubview(button)
        if let request = artwork.request(poster: item.image, backdrop: "", pixels: 210, completion: { [weak photo] result in
            guard let result else { return }
            photo?.contentMode = .scaleAspectFill
            photo?.image = result.image
        }) {
            requests.append(request)
        }
    }

    private func text(_ string: String, weight: Int, size: CGFloat, lines: Int) -> UILabel {
        let label = UILabel()
        label.text = string
        label.font = ReferenceAppearance.font(size, weight: weight, textStyle: .caption1)
        label.adjustsFontForContentSizeCategory = true
        label.textAlignment = .center
        label.numberOfLines = lines
        return label
    }
}
