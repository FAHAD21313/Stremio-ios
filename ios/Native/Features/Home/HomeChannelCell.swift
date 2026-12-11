import UIKit

@MainActor
final class HomeChannelCell: UICollectionViewCell {
    private struct Appearance: Equatable {
        let title: String
        let url: String
        let reach: Int32
        let all: Bool
        let pinned: Bool
        let wall: [String]
        let unit: CGFloat
        let accent: UInt32
    }

    private let disc = UIView()
    private let palette = CAGradientLayer()
    private let logo = UIImageView()
    private let word = UILabel()
    private let title = UILabel()
    private let state = UIImageView()
    private let favorite = UIImageView()
    private let wall = UIView()
    private let liveMark = UIView()
    private let liveDot = UIView()
    private let liveText = UILabel()
    private var previews: [UIImageView] = []
    private var wallRequests: [Operation] = []
    private var wallURLs: [String] = []
    private var artworkKey: String?
    private var artworkRequest: Operation?
    private var appearance: Appearance?
    private lazy var diameter = disc.widthAnchor.constraint(equalToConstant: 82)

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        accessibilityTraits = .button
        disc.backgroundColor = NativeStyle.color(0x1a1824)
        disc.clipsToBounds = true
        disc.layer.addSublayer(palette)
        disc.layer.borderColor = UIColor.white.withAlphaComponent(0.15).cgColor
        disc.layer.borderWidth = 0.75
        logo.contentMode = .scaleAspectFit
        word.textColor = ReferenceAppearance.text
        word.textAlignment = .center
        title.adjustsFontForContentSizeCategory = true
        title.adjustsFontSizeToFitWidth = true
        title.minimumScaleFactor = 0.8
        title.textAlignment = .center
        title.numberOfLines = 1
        state.contentMode = .center
        state.layer.cornerRadius = 7
        favorite.contentMode = .center
        favorite.tintColor = NativeStyle.color(0xf5c518)
        favorite.backgroundColor = ReferenceAppearance.page.withAlphaComponent(0.84)
        favorite.layer.cornerRadius = 9
        favorite.image = ReferenceAppearance.icon("star", size: 11)
        liveDot.backgroundColor = NativeStyle.color(0xff4a4a)
        liveDot.layer.cornerRadius = 2.5
        liveMark.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        liveMark.layer.cornerRadius = 9
        liveText.textColor = .white
        let badge = UIStackView(arrangedSubviews: [liveDot, liveText])
        badge.alignment = .center
        badge.spacing = 4
        badge.translatesAutoresizingMaskIntoConstraints = false
        liveMark.addSubview(badge)
        for child in [wall, word, logo, liveMark] {
            child.translatesAutoresizingMaskIntoConstraints = false
            disc.addSubview(child)
        }
        for child in [disc, title, state, favorite] {
            child.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(child)
        }
        NSLayoutConstraint.activate([
            disc.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 3),
            disc.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            diameter, disc.heightAnchor.constraint(equalTo: disc.widthAnchor),
            title.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            title.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            title.topAnchor.constraint(equalTo: disc.bottomAnchor, constant: 6),
            word.centerXAnchor.constraint(equalTo: disc.centerXAnchor),
            word.centerYAnchor.constraint(equalTo: disc.centerYAnchor),
            logo.centerXAnchor.constraint(equalTo: disc.centerXAnchor),
            logo.centerYAnchor.constraint(equalTo: disc.centerYAnchor),
            logo.widthAnchor.constraint(equalTo: disc.widthAnchor, multiplier: 0.70),
            logo.heightAnchor.constraint(equalTo: disc.heightAnchor, multiplier: 0.54),
            wall.leadingAnchor.constraint(equalTo: disc.leadingAnchor), wall.trailingAnchor.constraint(equalTo: disc.trailingAnchor),
            wall.topAnchor.constraint(equalTo: disc.topAnchor), wall.bottomAnchor.constraint(equalTo: disc.bottomAnchor),
            state.leadingAnchor.constraint(equalTo: disc.leadingAnchor, constant: 4),
            state.topAnchor.constraint(equalTo: disc.topAnchor, constant: 4),
            state.widthAnchor.constraint(equalToConstant: 14), state.heightAnchor.constraint(equalTo: state.widthAnchor),
            favorite.trailingAnchor.constraint(equalTo: disc.trailingAnchor, constant: -3),
            favorite.topAnchor.constraint(equalTo: disc.topAnchor, constant: 3),
            favorite.widthAnchor.constraint(equalToConstant: 18), favorite.heightAnchor.constraint(equalTo: favorite.widthAnchor),
            liveMark.centerXAnchor.constraint(equalTo: disc.centerXAnchor),
            liveMark.centerYAnchor.constraint(equalTo: disc.centerYAnchor),
            badge.leadingAnchor.constraint(equalTo: liveMark.leadingAnchor, constant: 6),
            badge.trailingAnchor.constraint(equalTo: liveMark.trailingAnchor, constant: -6),
            badge.topAnchor.constraint(equalTo: liveMark.topAnchor, constant: 4),
            badge.bottomAnchor.constraint(equalTo: liveMark.bottomAnchor, constant: -4),
            liveDot.widthAnchor.constraint(equalToConstant: 5), liveDot.heightAnchor.constraint(equalTo: liveDot.widthAnchor)
        ])
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        disc.layer.cornerRadius = disc.bounds.height / 2
        palette.frame = disc.bounds
        CATransaction.commit()
        guard !previews.isEmpty else { return }
        let width = max(0, (wall.bounds.width + 6) / 3)
        let height = max(0, (wall.bounds.height + 6) / 3)
        for (index, image) in previews.enumerated() {
            image.frame = CGRect(x: -6 + CGFloat(index % 3) * (width + 3), y: -6 + CGFloat(index / 3) * (height + 3),
                                 width: width, height: height)
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        artworkRequest?.cancel()
        artworkRequest = nil
        artworkKey = nil
        appearance = nil
        removeWall()
        accessibilityCustomActions = nil
    }

    override var isHighlighted: Bool {
        didSet { contentView.alpha = isHighlighted ? 0.77 : 1 }
    }

    func show(title text: String, url: String, reach: Int32, allChannels: Bool, pinned: Bool,
              wallURLs: [String], unit: CGFloat, artwork: PosterArtwork) {
        let accent = sb_panel_accent()
        let model = Appearance(title: text, url: url, reach: reach, all: allChannels, pinned: pinned,
                               wall: wallURLs, unit: unit, accent: accent)
        guard appearance != model else { return }
        appearance = model
        if title.text != text { title.text = text; accessibilityLabel = text }
        title.font = ReferenceAppearance.font(23 * unit, weight: 600, textStyle: .caption1)
        title.textColor = allChannels ? ReferenceAppearance.text : ReferenceAppearance.secondary
        diameter.constant = 148 * unit
        liveMark.isHidden = !allChannels
        wall.isHidden = !allChannels
        if allChannels {
            liveText.font = ReferenceAppearance.font(19 * unit, weight: 800, textStyle: .caption2)
            liveText.text = panelText("LIVE")
        }
        state.isHidden = reach == 0 || allChannels
        if !state.isHidden {
            state.image = reach > 0 ? UIImage(systemName: "circle.fill")?.withConfiguration(UIImage.SymbolConfiguration(pointSize: 8))
                : UIImage(systemName: "antenna.radiowaves.left.and.right.slash")?.withConfiguration(UIImage.SymbolConfiguration(pointSize: 9))
                   ?? ReferenceAppearance.icon("wn_live", size: 9)
            state.tintColor = reach > 0 ? NativeStyle.color(0xef3b3b) : UIColor.white.withAlphaComponent(0.62)
            state.backgroundColor = reach > 0 ? .clear : ReferenceAppearance.page.withAlphaComponent(0.7)
        }
        favorite.isHidden = !pinned || allChannels
        let status = allChannels || reach > 0 ? panelText("LIVE") : reach < 0 ? panelText("Off air") : ""
        accessibilityValue = [status, pinned ? panelText("Favorites") : ""].filter { !$0.isEmpty }.joined(separator: ", ")
        buildWall(allChannels ? wallURLs : [], artwork: artwork)
        updateWallMotion()

        let key = allChannels ? "wall|\(accent)" : "\(url)|\(text)"
        guard artworkKey != key else { return }
        artworkKey = key
        artworkRequest?.cancel()
        logo.image = nil
        word.isHidden = allChannels
        word.text = initials(text)
        word.font = ReferenceAppearance.font(46 * unit, weight: 800, textStyle: .title2)
        let hash = text.utf8.reduce(UInt32(2166136261)) { ($0 ^ UInt32($1)) &* 16777619 }
        let tint = allChannels ? NativeStyle.color(accent) : NativeStyle.color(hsl2rgb(Float(hash % 360), 0.42, 0.30))
        palette.colors = [tint.withAlphaComponent(0.82).cgColor, tint.withAlphaComponent(0.28).cgColor]
        guard !allChannels else { return }
        artworkRequest = artwork.request(poster: url, backdrop: "", pixels: 160, channelTones: true) { [weak self] result in
            guard let self, self.artworkKey == key, let result else { return }
            self.logo.image = result.image
            self.word.isHidden = true
            if let tones = result.tones {
                self.palette.colors = [ReferenceAppearance.tint(tones.top, alpha: 0.55).cgColor,
                                       ReferenceAppearance.tint(tones.bottom, alpha: 0.2).cgColor]
            }
        }
    }

    private func initials(_ title: String) -> String {
        let letters = title.split { !$0.isLetter && !$0.isNumber }.prefix(3).compactMap(\.first)
        return letters.isEmpty ? "TV" : String(letters).uppercased()
    }

    private func buildWall(_ urls: [String], artwork: PosterArtwork) {
        guard wallURLs != urls else { return }
        removeWall()
        wallURLs = urls
        for (index, url) in urls.enumerated() {
            let image = UIImageView()
            image.contentMode = .scaleAspectFit
            image.backgroundColor = UIColor.black.withAlphaComponent(0.4)
            image.alpha = 0.58
            image.clipsToBounds = true
            image.layer.cornerRadius = 3
            wall.addSubview(image)
            previews.append(image)
            if let request = artwork.request(poster: url, backdrop: "", pixels: 65, completion: { [weak self, weak image] result in
                guard let self, self.wallURLs.indices.contains(index), self.wallURLs[index] == url else { return }
                image?.image = result?.image
            }) {
                wallRequests.append(request)
            }
        }
        setNeedsLayout()
    }

    private func removeWall() {
        wall.layer.removeAnimation(forKey: "pan")
        wallRequests.forEach { $0.cancel() }
        wallRequests.removeAll()
        previews.forEach { $0.removeFromSuperview() }
        previews.removeAll()
        wallURLs.removeAll()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateWallMotion()
    }

    private func updateWallMotion() {
        guard window != nil, !wallURLs.isEmpty, !UIAccessibility.isReduceMotionEnabled else {
            wall.layer.removeAnimation(forKey: "pan")
            return
        }
        guard wall.layer.animation(forKey: "pan") == nil else { return }
        let pan = CABasicAnimation(keyPath: "transform.translation.x")
        pan.fromValue = -5
        pan.toValue = 5
        pan.duration = 5.5
        pan.autoreverses = true
        pan.repeatCount = .infinity
        pan.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        wall.layer.add(pan, forKey: "pan")
    }
}
