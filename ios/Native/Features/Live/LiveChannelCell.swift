import UIKit

@MainActor
final class LiveChannelCell: UICollectionViewCell {
    static let identifier = "Live channel"

    struct Model: Equatable {
        let name: String
        let artwork: String
        let reach: Int32
        let selected: Bool
        let favorite: Bool
        let playing: Bool
        let accent: UInt32
    }

    private let surface = UIView()
    private let gradient = CAGradientLayer()
    private let logo = UIImageView()
    private let fallback = UILabel()
    private let title = UILabel()
    private let live = UIView()
    private let offAir = UIImageView()
    private let favorite = UIImageView()
    private let equalizer = LiveEqualizer()
    private var artRequest: Operation?
    private var artworkKey: String?
    private var model: Model?
    private var unit: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        surface.clipsToBounds = true
        surface.layer.cornerCurve = .continuous
        surface.layer.addSublayer(gradient)
        gradient.startPoint = CGPoint(x: 0.5, y: 0)
        gradient.endPoint = CGPoint(x: 0.5, y: 1)
        logo.contentMode = .scaleAspectFit
        fallback.textColor = ReferenceAppearance.text
        fallback.textAlignment = .center
        fallback.numberOfLines = 2
        title.numberOfLines = 1
        title.adjustsFontForContentSizeCategory = true
        live.backgroundColor = NativeStyle.color(0xef3b3b)
        live.layer.cornerRadius = 3
        offAir.contentMode = .center
        offAir.tintColor = UIColor.white.withAlphaComponent(0.64)
        offAir.backgroundColor = ReferenceAppearance.page.withAlphaComponent(0.74)
        offAir.layer.cornerRadius = 7
        favorite.contentMode = .center
        favorite.tintColor = NativeStyle.color(0xf5c518)
        favorite.backgroundColor = ReferenceAppearance.page.withAlphaComponent(0.74)
        favorite.layer.cornerRadius = 9
        for child in [surface, title] {
            child.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(child)
        }
        for child in [logo, fallback, live, offAir, favorite, equalizer] {
            child.translatesAutoresizingMaskIntoConstraints = false
            surface.addSubview(child)
        }
        NSLayoutConstraint.activate([
            surface.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            surface.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            surface.topAnchor.constraint(equalTo: contentView.topAnchor),
            surface.heightAnchor.constraint(equalTo: surface.widthAnchor, multiplier: 9.0 / 16.0),
            title.topAnchor.constraint(equalTo: surface.bottomAnchor, constant: 6),
            title.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 2),
            title.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -2),
            logo.centerXAnchor.constraint(equalTo: surface.centerXAnchor),
            logo.centerYAnchor.constraint(equalTo: surface.centerYAnchor),
            logo.widthAnchor.constraint(equalTo: surface.widthAnchor, multiplier: 0.62),
            logo.heightAnchor.constraint(equalTo: surface.heightAnchor, multiplier: 0.56),
            fallback.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: 8),
            fallback.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -8),
            fallback.centerYAnchor.constraint(equalTo: surface.centerYAnchor),
            live.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: 7),
            live.topAnchor.constraint(equalTo: surface.topAnchor, constant: 7),
            live.widthAnchor.constraint(equalToConstant: 6), live.heightAnchor.constraint(equalTo: live.widthAnchor),
            offAir.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: 4),
            offAir.topAnchor.constraint(equalTo: surface.topAnchor, constant: 4),
            offAir.widthAnchor.constraint(equalToConstant: 15), offAir.heightAnchor.constraint(equalTo: offAir.widthAnchor),
            favorite.topAnchor.constraint(equalTo: surface.topAnchor, constant: 4),
            favorite.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -4),
            favorite.widthAnchor.constraint(equalToConstant: 18), favorite.heightAnchor.constraint(equalTo: favorite.widthAnchor),
            equalizer.bottomAnchor.constraint(equalTo: surface.bottomAnchor, constant: -5),
            equalizer.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -5),
            equalizer.widthAnchor.constraint(equalToConstant: 22), equalizer.heightAnchor.constraint(equalToConstant: 15)
        ])
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradient.frame = surface.bounds
        CATransaction.commit()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateMotion()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        stopArtwork()
        model = nil
        accessibilityCustomActions = nil
    }

    func stopArtwork() {
        artRequest?.cancel()
        artRequest = nil
        artworkKey = nil
        logo.image = nil
        live.layer.removeAnimation(forKey: "live")
        equalizer.setAnimating(false)
    }

    func render(_ next: Model, unit: CGFloat, artwork: PosterArtwork) {
        let changed = model != next || abs(self.unit - unit) > 0.005
        guard changed || artworkKey == nil else { return }
        let changedMotion = model?.playing != next.playing || model?.reach != next.reach
        let differentChannel = model?.name != next.name
        model = next
        self.unit = unit
        if changed {
            let accent = NativeStyle.color(next.accent)
            title.text = next.name
            title.font = ReferenceAppearance.font(23 * unit, weight: next.selected ? 700 : 600, textStyle: .footnote)
            title.textColor = next.selected ? .white : ReferenceAppearance.secondary
            fallback.text = next.name
            fallback.font = ReferenceAppearance.font(22 * unit, weight: 800, textStyle: .footnote)
            surface.layer.cornerRadius = 16 * unit
            surface.layer.borderColor = (next.selected ? accent : UIColor.white.withAlphaComponent(0.09)).cgColor
            surface.layer.borderWidth = next.selected ? max(1.5, 3 * unit) : 0.75
            live.isHidden = next.reach <= 0 && !next.playing
            offAir.isHidden = next.reach >= 0 || next.playing
            offAir.image = UIImage(systemName: "antenna.radiowaves.left.and.right.slash")?
                .withConfiguration(UIImage.SymbolConfiguration(pointSize: 9, weight: .semibold))
                ?? ReferenceAppearance.icon("wn_live", size: 9)
            favorite.isHidden = !next.favorite
            favorite.image = ReferenceAppearance.icon("star", size: 10.5)
            equalizer.isHidden = !next.playing
            equalizer.tintColor = accent
            let state = next.playing || next.reach > 0 ? panelText("LIVE") : next.reach < 0 ? panelText("Off air") : ""
            accessibilityLabel = next.name
            accessibilityValue = [state, next.favorite ? panelText("Favorites") : ""].filter { !$0.isEmpty }.joined(separator: " · ")
            accessibilityTraits = next.selected ? [.button, .selected] : .button
        }

        if artworkKey != next.artwork {
            stopArtwork()
            artworkKey = next.artwork
            fallback.isHidden = false
            applyTones(nil, name: next.name, pending: !next.artwork.isEmpty)
            let requestURL = next.artwork
            artRequest = artwork.request(poster: requestURL, backdrop: "", pixels: 320, channelTones: true) { [weak self] result in
                guard let self, self.artworkKey == requestURL, let current = self.model else { return }
                self.logo.image = result?.image
                self.fallback.isHidden = result != nil
                self.applyTones(result?.tones, name: current.name, pending: false)
                if result != nil && !UIAccessibility.isReduceMotionEnabled {
                    self.logo.alpha = 0
                    UIView.animate(withDuration: 0.22) { self.logo.alpha = 1 }
                } else {
                    self.logo.alpha = 1
                }
            }
            updateMotion()
        } else {
            if differentChannel && logo.image == nil && next.artwork.isEmpty { applyTones(nil, name: next.name, pending: false) }
            if changedMotion { updateMotion() }
        }
    }

    private func applyTones(_ tones: PosterArtwork.Tones?, name: String, pending: Bool) {
        let top: UIColor
        let bottom: UIColor
        if let tones {
            top = NativeStyle.color(tones.top)
            bottom = NativeStyle.color(tones.bottom)
        } else if pending {
            top = NativeStyle.color(0x2a243e)
            bottom = NativeStyle.color(0x100e18)
        } else {
            let hash = name.utf8.reduce(UInt32(2166136261)) { ($0 ^ UInt32($1)) &* 16777619 }
            let swatches: [UInt32] = [0x5b3f8c, 0x2f5d8a, 0x2c7a6b, 0x8a4b2f, 0x7a2f55, 0x3f6f3a, 0x6b3f8a, 0x8a6b2f]
            let base = NativeStyle.color(swatches[Int(hash & 7)])
            top = base.withAlphaComponent(0.72)
            bottom = base.withAlphaComponent(0.32)
        }
        gradient.colors = [top.cgColor, bottom.cgColor]
        fallback.alpha = pending ? 0.46 : 1
    }

    private func updateMotion() {
        let active = window != nil && !UIAccessibility.isReduceMotionEnabled
        equalizer.setAnimating(active && model?.playing == true)
        live.layer.removeAnimation(forKey: "live")
        guard active, !live.isHidden else { return }
        let pulse = CABasicAnimation(keyPath: "opacity")
        pulse.fromValue = 0.61
        pulse.toValue = 1
        pulse.autoreverses = true
        pulse.duration = 0.96
        pulse.repeatCount = .infinity
        live.layer.add(pulse, forKey: "live")
    }
}

@MainActor
private final class LiveEqualizer: UIView {
    private let bars = (0..<3).map { _ in CALayer() }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = ReferenceAppearance.page.withAlphaComponent(0.74)
        layer.cornerRadius = 5
        for bar in bars {
            bar.anchorPoint = CGPoint(x: 0.5, y: 1)
            bar.cornerRadius = 1.25
            layer.addSublayer(bar)
        }
    }

    required init?(coder: NSCoder) { nil }

    override func tintColorDidChange() {
        super.tintColorDidChange()
        bars.forEach { $0.backgroundColor = tintColor.cgColor }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, bar) in bars.enumerated() {
            bar.bounds.size = CGSize(width: 2.5, height: 5 + CGFloat(index % 2) * 3)
            bar.position = CGPoint(x: bounds.midX + CGFloat(index - 1) * 4, y: bounds.maxY - 3)
        }
        CATransaction.commit()
    }

    func setAnimating(_ enabled: Bool) {
        for (index, bar) in bars.enumerated() {
            if enabled, bar.animation(forKey: "equalizer") == nil {
                let movement = CABasicAnimation(keyPath: "transform.scale.y")
                movement.fromValue = 0.55
                movement.toValue = 1.25
                movement.duration = 0.24 + Double(index) * 0.075
                movement.autoreverses = true
                movement.repeatCount = .infinity
                bar.add(movement, forKey: "equalizer")
            } else if !enabled {
                bar.removeAnimation(forKey: "equalizer")
            }
        }
    }
}
