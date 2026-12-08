import UIKit

@MainActor
final class NativeCastTray: UIStackView {
    private let artwork = PosterArtwork()
    private let image = UIImageView()
    private let title = UILabel()
    private let receiver = UILabel()
    private let detail = UILabel()
    private let progress = UIProgressView()
    private let busy = UIActivityIndicatorView(style: .medium)
    private let play = panelButton("play.fill", label: "") { sb_cast_mini_action(Int32(SB_CAST_MINI_TOGGLE)) }
    private let stop = panelButton("stop.fill", label: "") { sb_cast_mini_action(Int32(SB_CAST_MINI_STOP)) }
    private var url = ""
    private var artworkRequest: Operation?
    private var nextRefresh: CFTimeInterval = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        axis = .horizontal
        alignment = .center
        spacing = 5
        isLayoutMarginsRelativeArrangement = true
        directionalLayoutMargins = .init(top: 4, leading: 6, bottom: 4, trailing: 6)
        layer.cornerRadius = 13
        backgroundColor = UIColor(white: 0.16, alpha: 1)
        isHidden = true

        image.contentMode = .scaleAspectFill
        image.clipsToBounds = true
        image.layer.cornerRadius = 7
        image.widthAnchor.constraint(equalToConstant: 54).isActive = true
        image.heightAnchor.constraint(equalToConstant: 42).isActive = true
        title.font = .preferredFont(forTextStyle: .subheadline)
        receiver.font = .preferredFont(forTextStyle: .caption1)
        detail.font = .preferredFont(forTextStyle: .caption2)
        for label in [title, receiver, detail] {
            label.adjustsFontForContentSizeCategory = true
            label.lineBreakMode = .byTruncatingTail
        }
        receiver.textColor = .secondaryLabel
        detail.textColor = .secondaryLabel
        let captions = UIStackView(arrangedSubviews: [title, receiver, detail, progress])
        captions.axis = .vertical
        captions.spacing = 2
        let item = UIStackView(arrangedSubviews: [image, captions])
        item.alignment = .center
        item.spacing = 8
        item.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(openRemote)))
        item.isAccessibilityElement = true
        item.accessibilityTraits = .button
        addArrangedSubview(item)
        addArrangedSubview(busy)
        addArrangedSubview(play)
        addArrangedSubview(stop)
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    @objc private func openRemote() { sb_cast_mini_action(Int32(SB_CAST_MINI_OPEN)) }

    func update() {
        let now = CACurrentMediaTime()
        guard now >= nextRefresh else { return }
        nextRefresh = now + 0.35
        var heading = [CChar](repeating: 0, count: 200)
        var device = [CChar](repeating: 0, count: 96)
        var art = [CChar](repeating: 0, count: 1200)
        let headingCapacity = heading.count
        let deviceCapacity = device.count
        let artCapacity = art.count
        let state = sb_cast_mini_snapshot(&heading, headingCapacity, &device, deviceCapacity, &art, artCapacity)
        isHidden = state.active == 0
        guard state.active != 0 else {
            if !url.isEmpty { pause() }
            return
        }
        title.text = String(cString: heading)
        receiver.text = String(cString: device)
        arrangedSubviews.first?.accessibilityLabel = [title.text, receiver.text, panelText("Cast to TV")].compactMap { $0 }.joined(separator: ", ")
        play.accessibilityLabel = panelText(state.playing != 0 ? "Pause" : "Play")
        stop.accessibilityLabel = panelText("Stop")
        play.isHidden = state.loading != 0
        play.configuration?.image = UIImage(systemName: state.playing != 0 ? "pause.fill" : "play.fill")
        if state.loading != 0 { busy.startAnimating() } else { busy.stopAnimating() }
        let timed = state.live == 0 && state.duration > 0
        progress.isHidden = !timed
        detail.isHidden = !timed && state.live == 0
        if timed {
            progress.progress = Float(min(1, max(0, state.position / state.duration)))
            detail.text = "\(clock(state.position)) / \(clock(state.duration))"
        } else {
            detail.text = panelText("LIVE")
        }
        let nextURL = String(cString: art)
        if url != nextURL {
            url = nextURL
            artworkRequest?.cancel()
            image.image = nil
            artworkRequest = artwork.request(poster: nextURL, backdrop: "", pixels: 160) { [weak self] result in
                if self?.url == nextURL { self?.image.image = result?.image }
            }
        }
    }

    private func clock(_ interval: Double) -> String {
        guard interval.isFinite, interval >= 0, interval < 1_000_000 else { return "0:00" }
        let seconds = Int(interval)
        return seconds >= 3_600
            ? String(format: "%d:%02d:%02d", seconds / 3_600, seconds / 60 % 60, seconds % 60)
            : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    func pause() {
        artworkRequest?.cancel()
        artworkRequest = nil
        url = ""
        image.image = nil
        nextRefresh = 0
    }

    func clearArtwork() { artwork.clear() }
}
