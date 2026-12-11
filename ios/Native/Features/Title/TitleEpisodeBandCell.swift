import UIKit

@MainActor
final class TitleEpisodeBandCell: UITableViewCell {
    private let band = UIStackView()
    private var cards: [TitleEpisodeCard] = []

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        band.axis = .horizontal
        band.alignment = .top
        band.distribution = .fillEqually
        band.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(band)
        NSLayoutConstraint.activate([
            band.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            band.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            band.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
            band.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -9)
        ])
    }

    required init?(coder: NSCoder) { nil }

    override func prepareForReuse() {
        super.prepareForReuse()
        cards.forEach { $0.reset() }
    }

    func render(_ episodes: [TitleEpisodeCard.Model], columns: Int, unit: CGFloat, artwork: PosterArtwork,
                activate: @escaping (Int, Int) -> Void) {
        band.spacing = 24 * unit
        while cards.count < columns {
            let view = TitleEpisodeCard()
            cards.append(view)
            band.addArrangedSubview(view)
        }
        for (index, card) in cards.enumerated() {
            card.isHidden = index >= columns
            guard episodes.indices.contains(index) else { card.reset(); continue }
            card.render(episodes[index], tiled: columns > 1, unit: unit, artwork: artwork, activate: activate)
        }
    }
}

@MainActor
final class TitleEpisodeCard: UIView {
    struct Model: Equatable {
        let index: Int
        let name: String
        let date: String
        let summary: String
        let still: String
        let fallback: String
        let hidden: Bool
        let upcoming: Bool
        let watched: Bool
        let chooseStream: Bool
        let download: Int32
        let downloadProgress: Float
        let position: Float
        let accent: UInt32
    }

    private let image = UIImageView()
    private let picture = UIView()
    private let hiddenIcon = UIImageView()
    private let watchedIcon = UIImageView()
    private let upcoming = UIButton(type: .system)
    private let position = UIProgressView()
    private let ring = CAShapeLayer()
    private let play = UIButton(type: .custom)
    private let name = UILabel()
    private let date = UILabel()
    private let summary = UILabel()
    private let body = UIStackView()
    private let row = UIStackView()
    private let stack = UIStackView()
    private var thumbnailWidth: NSLayoutConstraint?
    private var current: Model?
    private var tiled = false
    private var unit: CGFloat = 0
    private var imageKey = ""
    private var request: Operation?
    private var activate: ((Int, Int) -> Void)?
    private lazy var download = panelButton("arrow.down.to.line", label: panelText("Download")) { [weak self] in
        guard let self, let current = self.current else { return }
        self.activate?(SB_TITLE_EPISODE_DOWNLOAD, current.index)
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        image.contentMode = .scaleAspectFill
        picture.clipsToBounds = true
        picture.backgroundColor = NativeStyle.surface
        picture.layer.cornerRadius = 8
        hiddenIcon.contentMode = .center
        hiddenIcon.tintColor = .white
        watchedIcon.contentMode = .center
        watchedIcon.tintColor = .white
        watchedIcon.layer.cornerRadius = 10
        upcoming.isUserInteractionEnabled = false
        position.isAccessibilityElement = false
        for child in [image, hiddenIcon, watchedIcon, upcoming, position] {
            child.translatesAutoresizingMaskIntoConstraints = false
            picture.addSubview(child)
        }
        for label in [name, date, summary] {
            label.adjustsFontForContentSizeCategory = true
        }
        name.textColor = ReferenceAppearance.text
        name.numberOfLines = 2
        date.textColor = .tertiaryLabel
        date.numberOfLines = 1
        summary.textColor = UIColor.white.withAlphaComponent(0.61)
        summary.numberOfLines = 3
        body.axis = .vertical
        body.alignment = .fill
        body.spacing = 2
        [name, date].forEach(body.addArrangedSubview)
        row.alignment = .top
        row.spacing = 10
        [picture, body].forEach(row.addArrangedSubview)
        stack.axis = .vertical
        stack.spacing = 6
        [row, summary].forEach(stack.addArrangedSubview)
        for child in [stack, play, download] {
            child.translatesAutoresizingMaskIntoConstraints = false
            addSubview(child)
        }
        let thumbnailWidth = picture.widthAnchor.constraint(equalToConstant: 136)
        self.thumbnailWidth = thumbnailWidth
        let bodyGutter = name.trailingAnchor.constraint(lessThanOrEqualTo: download.leadingAnchor, constant: -5)
        bodyGutter.priority = .required - 1
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor), stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor), stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            thumbnailWidth, picture.heightAnchor.constraint(equalTo: picture.widthAnchor, multiplier: 9.0 / 16.0),
            image.leadingAnchor.constraint(equalTo: picture.leadingAnchor), image.trailingAnchor.constraint(equalTo: picture.trailingAnchor),
            image.topAnchor.constraint(equalTo: picture.topAnchor), image.bottomAnchor.constraint(equalTo: picture.bottomAnchor),
            hiddenIcon.centerXAnchor.constraint(equalTo: picture.centerXAnchor),
            hiddenIcon.centerYAnchor.constraint(equalTo: picture.centerYAnchor),
            watchedIcon.topAnchor.constraint(equalTo: picture.topAnchor, constant: 4),
            watchedIcon.trailingAnchor.constraint(equalTo: picture.trailingAnchor, constant: -4),
            watchedIcon.widthAnchor.constraint(equalToConstant: 20), watchedIcon.heightAnchor.constraint(equalTo: watchedIcon.widthAnchor),
            upcoming.topAnchor.constraint(equalTo: picture.topAnchor, constant: 5),
            upcoming.leadingAnchor.constraint(equalTo: picture.leadingAnchor, constant: 5),
            position.leadingAnchor.constraint(equalTo: picture.leadingAnchor, constant: 5),
            position.trailingAnchor.constraint(equalTo: picture.trailingAnchor, constant: -5),
            position.bottomAnchor.constraint(equalTo: picture.bottomAnchor, constant: -5),
            play.leadingAnchor.constraint(equalTo: leadingAnchor), play.trailingAnchor.constraint(equalTo: trailingAnchor),
            play.topAnchor.constraint(equalTo: topAnchor), play.bottomAnchor.constraint(equalTo: bottomAnchor),
            download.trailingAnchor.constraint(equalTo: trailingAnchor),
            download.topAnchor.constraint(equalTo: body.topAnchor, constant: -4),
            body.heightAnchor.constraint(greaterThanOrEqualTo: download.heightAnchor),
            bodyGutter
        ])
        // The title and date leave room for the overlapping download control.
        body.isLayoutMarginsRelativeArrangement = true
        body.directionalLayoutMargins = .init(top: 0, leading: 0, bottom: 0, trailing: 50)
        download.layer.addSublayer(ring)
        ring.fillColor = UIColor.clear.cgColor
        ring.lineWidth = 2.25
        ring.lineCap = .round
        play.addAction(UIAction { [weak self] _ in
            guard let self, let current = self.current else { return }
            self.activate?(SB_TITLE_EPISODE, current.index)
        }, for: .touchUpInside)
        accessibilityElements = [play, download]
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        let center = CGPoint(x: download.bounds.midX, y: download.bounds.midY)
        ring.path = UIBezierPath(arcCenter: center, radius: 12, startAngle: -.pi / 2, endAngle: 3 * .pi / 2,
                                 clockwise: true).cgPath
    }

    func reset() {
        if current == nil && stack.alpha == 0 { return }
        current = nil
        request?.cancel()
        request = nil
        imageKey = ""
        image.image = nil
        name.text = nil
        date.isHidden = true
        summary.isHidden = true
        play.menu = nil
        activate = nil
        stack.alpha = 0
        play.isHidden = true
        download.isHidden = true
        accessibilityElementsHidden = true
    }

    func render(_ model: Model, tiled: Bool, unit: CGFloat, artwork: PosterArtwork, activate: @escaping (Int, Int) -> Void) {
        self.activate = activate
        guard current != model || self.tiled != tiled || abs(self.unit - unit) > 0.005 else { return }
        stack.alpha = 1
        play.isHidden = false
        download.isHidden = false
        accessibilityElementsHidden = false
        if self.tiled != tiled {
            self.tiled = tiled
            row.axis = tiled ? .vertical : .horizontal
            row.alignment = tiled ? .fill : .top
            thumbnailWidth?.isActive = !tiled
        }
        self.unit = unit
        thumbnailWidth?.constant = min(160, 236 * unit)
        picture.layer.cornerRadius = (tiled ? 16 : 12) * unit
        name.font = ReferenceAppearance.font(28 * unit, weight: 700, textStyle: .headline)
        date.font = ReferenceAppearance.font(20 * unit, weight: 500, textStyle: .caption1)
        summary.font = ReferenceAppearance.font(23 * unit, weight: 500, textStyle: .footnote)
        name.text = model.name
        date.text = model.date
        date.isHidden = model.date.isEmpty
        summary.text = model.summary
        summary.isHidden = model.summary.isEmpty
        current = model
        let obscure = model.hidden || (model.upcoming && model.still.isEmpty)
        updateImage(model, obscure: obscure, artwork: artwork)
        hiddenIcon.isHidden = !obscure
        hiddenIcon.image = ReferenceAppearance.icon("spoilEye", size: 46 * unit) ?? UIImage(systemName: "eye.slash")
        watchedIcon.isHidden = !model.watched
        watchedIcon.image = ReferenceAppearance.icon("check", size: 11)
        watchedIcon.backgroundColor = NativeStyle.color(model.accent)
        upcoming.isHidden = !model.upcoming
        if model.upcoming {
            var config = ReferenceAppearance.pill(panelText("Upcoming"), unit: unit)
            config.contentInsets = .init(top: 2, leading: 6, bottom: 2, trailing: 6)
            config.background.backgroundColor = ReferenceAppearance.page.withAlphaComponent(0.8)
            upcoming.configuration = config
        }
        position.isHidden = model.position <= 0.01 || model.position >= 0.995
        position.progress = model.position
        position.progressTintColor = NativeStyle.color(model.accent)
        play.accessibilityLabel = model.name
        play.accessibilityValue = [model.date, model.upcoming ? panelText("Upcoming") : "",
                                   model.watched ? panelText("Watched") : "", model.summary]
            .filter { !$0.isEmpty }.joined(separator: ", ")
        play.menu = model.chooseStream ? UIMenu(children: [UIAction(title: panelText("Choose a stream"),
            image: ReferenceAppearance.icon("p_src", size: 20)) { [weak self] _ in
            guard let self, let current = self.current else { return }
            self.activate?(SB_TITLE_EPISODE_STREAMS, current.index)
        }]) : nil
        updateDownload(model)
    }

    private func updateDownload(_ model: Model) {
        let complete = model.download == SB_DL_DONE || model.download == SB_DL_INPACK
        let available = model.download < 0 || model.download == SB_DL_FAILED || model.download == SB_DL_NOSTREAM
        let fetching = !complete && !available
        download.isEnabled = available
        download.accessibilityLabel = panelText(complete ? "Downloaded" : available ? "Download" : "Downloading")
        download.accessibilityValue = fetching ? model.downloadProgress.formatted(.percent.precision(.fractionLength(0))) : nil
        var appearance = ReferenceAppearance.pill("", unit: unit,
            icon: ReferenceAppearance.icon(complete ? "ph_check" : "ph_down", size: 34 * unit))
        appearance.contentInsets = .zero
        appearance.image = fetching ? nil : appearance.image
        appearance.background.backgroundColor = UIColor.white.withAlphaComponent(0.065)
        appearance.baseForegroundColor = complete ? NativeStyle.color(model.accent) : ReferenceAppearance.text
        download.configuration = appearance
        ring.isHidden = !fetching
        ring.strokeColor = NativeStyle.color(model.accent).cgColor
        ring.strokeEnd = CGFloat(max(0, min(1, model.downloadProgress)))
    }

    private func updateImage(_ model: Model, obscure: Bool, artwork: PosterArtwork) {
        let pixels = obscure ? 12 : tiled ? 560 : 300
        let key = "\(pixels)|\(model.still)|\(model.fallback)"
        guard key != imageKey else { return }
        imageKey = key
        request?.cancel()
        image.image = nil
        request = artwork.request(poster: model.still, backdrop: model.fallback, pixels: pixels) { [weak self] result in
            guard let self, self.imageKey == key else { return }
            self.image.image = result?.image
            self.image.alpha = (result?.isPoster == false || obscure) ? 0.58 : 1
        }
    }
}
