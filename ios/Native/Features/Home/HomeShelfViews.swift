import UIKit

@MainActor
final class HomeShelfHeader: UICollectionReusableView {
    private let title = UILabel()
    private let chips = UIStackView()
    private let scroll = UIScrollView()
    private var arrange: (() -> Void)?
    private var pick: ((Int32) -> Void)?
    private var lastTitles: [String] = []
    private var lastMoods: [Int32] = []
    private var lastSelected: Int32 = -1

    override init(frame: CGRect) {
        super.init(frame: frame)
        title.font = .preferredFont(forTextStyle: .title3)
        title.adjustsFontForContentSizeCategory = true
        title.textColor = .label
        title.numberOfLines = 0
        title.accessibilityTraits = .header
        title.isUserInteractionEnabled = true
        title.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(hold(_:))))
        scroll.showsHorizontalScrollIndicator = false
        scroll.isHidden = true
        chips.spacing = 5
        chips.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(chips)
        let stack = UIStackView(arrangedSubviews: [title, scroll])
        stack.axis = .vertical
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            chips.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            chips.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            chips.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            chips.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            chips.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 5),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5)
        ])
    }

    required init?(coder: NSCoder) { nil }

    func configure(title: String, moods: [(Int32, String)], selected: Int32,
                   arrange: @escaping () -> Void, pick: @escaping (Int32) -> Void) {
        self.title.text = title
        self.arrange = arrange
        self.pick = pick
        self.title.accessibilityCustomActions = [
            UIAccessibilityCustomAction(name: panelText("Arrange rows")) { _ in arrange(); return true }
        ]
        let choices = moods.map { $0.0 }
        let labels = moods.map { $0.1 }
        guard choices != lastMoods || labels != lastTitles || selected != lastSelected else { return }
        lastMoods = choices
        lastTitles = labels
        lastSelected = selected
        scroll.isHidden = choices.isEmpty
        chips.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (value, label) in moods {
            var config = value == selected ? UIButton.Configuration.filled() : UIButton.Configuration.tinted()
            config.cornerStyle = .capsule
            config.title = label
            let chip = UIButton(configuration: config, primaryAction: UIAction { [weak self] _ in self?.pick?(value) })
            chip.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            if value == selected { chip.accessibilityTraits.insert(.selected) }
            chips.addArrangedSubview(chip)
        }
    }

    @objc private func hold(_ gesture: UILongPressGestureRecognizer) { if gesture.state == .began { arrange?() } }
}

@MainActor
final class HomeChannelCell: UICollectionViewCell {
    private let picture = UIImageView()
    private let name = UILabel()
    private let status = UIImageView()
    private var imageURL: String?
    private var artworkRequest: Operation?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        accessibilityTraits = .button
        picture.contentMode = .scaleAspectFit
        picture.clipsToBounds = true
        picture.layer.cornerRadius = 34
        picture.backgroundColor = NativeStyle.surface
        picture.tintColor = .white
        name.font = .preferredFont(forTextStyle: .caption1)
        name.adjustsFontForContentSizeCategory = true
        name.textColor = .label
        name.numberOfLines = 2
        name.textAlignment = .center
        for element in [picture, name, status] {
            element.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(element)
        }
        NSLayoutConstraint.activate([
            picture.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 4),
            picture.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            picture.widthAnchor.constraint(equalToConstant: 68),
            picture.heightAnchor.constraint(equalToConstant: 68),
            name.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 2),
            name.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -2),
            name.topAnchor.constraint(equalTo: picture.bottomAnchor, constant: 5),
            status.topAnchor.constraint(equalTo: picture.topAnchor),
            status.leadingAnchor.constraint(equalTo: picture.leadingAnchor),
            status.heightAnchor.constraint(equalToConstant: 16),
            status.widthAnchor.constraint(equalToConstant: 16)
        ])
    }

    required init?(coder: NSCoder) { nil }

    override func prepareForReuse() {
        super.prepareForReuse()
        artworkRequest?.cancel()
        artworkRequest = nil
        imageURL = nil
        accessibilityCustomActions = nil
    }

    func show(title: String, url: String, state: Int32, allChannels: Bool, artwork: PosterArtwork) {
        if name.text != title { name.text = title; accessibilityLabel = title }
        status.isHidden = state == 0 || allChannels
        if !status.isHidden {
            status.image = UIImage(systemName: state > 0 ? "record.circle.fill" : "slash.circle.fill")
            status.tintColor = state > 0 ? .systemRed : .tertiaryLabel
        }
        accessibilityValue = status.isHidden ? nil : panelText(state > 0 ? "Live" : "Off air")
        guard imageURL != url else { return }
        artworkRequest?.cancel()
        imageURL = url
        let symbol = UIImage.SymbolConfiguration(pointSize: 26)
        picture.image = UIImage(systemName: allChannels ? "rectangle.grid.2x2" : "tv", withConfiguration: symbol)
        artworkRequest = artwork.request(poster: url, backdrop: "", pixels: 150) { [weak self] result in
            guard let self, self.imageURL == url, let result else { return }
            self.picture.image = result.image
        }
    }
}
