import UIKit

private func reviewColor(_ source: String, defaultColor: UInt32) -> UInt32 {
    let key = source.lowercased()
    if key.contains("imdb") { return 0xf5c518 }
    if key.contains("tmdb") { return 0x01b4e4 }
    if key.contains("trakt") { return 0xed1c24 }
    if key.contains("rotten") || key == "rt" { return 0xfa320a }
    if key.contains("meta") { return 0x66cc33 }
    return defaultColor
}

@MainActor
func reviewBadge(_ source: String, defaultColor: UInt32, unit: CGFloat) -> UIView {
    let key = source.lowercased()
    let color = NativeStyle.color(reviewColor(source, defaultColor: defaultColor))
    let capsule = key.contains("imdb") || key.contains("tmdb")
    let label = UILabel()
    label.text = key.contains("imdb") ? "IMDb" : key.contains("tmdb") ? "TMDB" : source
    label.font = ReferenceAppearance.font(19 * unit, weight: 900, textStyle: .caption1)
    label.adjustsFontForContentSizeCategory = true
    label.numberOfLines = 1
    label.textColor = capsule ? .black : ReferenceAppearance.text
    label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    let badge = UIStackView()
    badge.alignment = .center
    badge.spacing = 4
    if capsule {
        badge.isLayoutMarginsRelativeArrangement = true
        badge.directionalLayoutMargins = .init(top: 3, leading: 6, bottom: 3, trailing: 6)
        badge.backgroundColor = color
        badge.layer.cornerRadius = key.contains("imdb") ? 4 : 8
    } else {
        let dot = UIView()
        dot.backgroundColor = color
        let diameter = max(7, 22 * unit)
        dot.layer.cornerRadius = diameter / 2
        dot.widthAnchor.constraint(equalToConstant: diameter).isActive = true
        dot.heightAnchor.constraint(equalTo: dot.widthAnchor).isActive = true
        badge.addArrangedSubview(dot)
    }
    badge.addArrangedSubview(label)
    return badge
}

@MainActor
final class TitleRatingsCell: UITableViewCell {
    struct Source: Equatable { let name: String; let value: String }
    struct Model: Equatable {
        let score: Float
        let source: String
        let votes: Int32
        let distribution: [Int32]
        let sources: [Source]
        let pending: Bool
        let accent: UInt32
    }

    private let content = UIStackView()
    private var old: Model?
    private var previousWide = false
    private var previousUnit: CGFloat = 0

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        content.spacing = 8
        content.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            content.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            content.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 4),
            content.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8)
        ])
    }

    required init?(coder: NSCoder) { nil }

    func render(_ data: Model, wide: Bool, unit: CGFloat) {
        guard data != old || wide != previousWide || abs(previousUnit - unit) > 0.005 else { return }
        old = data
        previousUnit = unit
        previousWide = wide
        content.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let sideBySide = wide && data.score > 0 && !data.sources.isEmpty
        content.axis = .vertical
        let cards = UIStackView()
        cards.axis = sideBySide ? .horizontal : .vertical
        cards.distribution = sideBySide ? .fillEqually : .fill
        cards.spacing = 8

        if data.score > 0 { cards.addArrangedSubview(scoreCard(data, wide: wide, unit: unit)) }
        if !data.sources.isEmpty {
            let tiles = UIStackView()
            tiles.axis = .vertical
            tiles.spacing = 6
            let columns = sideBySide ? (data.sources.count <= 2 ? 1 : 2) : 3
            for index in stride(from: 0, to: data.sources.count, by: columns) {
                let row = UIStackView()
                row.spacing = 6
                row.distribution = .fillEqually
                for position in index..<(index + columns) {
                    row.addArrangedSubview(data.sources.indices.contains(position)
                        ? sourceCard(data.sources[position], accent: data.accent, unit: unit) : UIView())
                }
                tiles.addArrangedSubview(row)
            }
            cards.addArrangedSubview(tiles)
        } else if data.score <= 0 && !data.pending {
            cards.addArrangedSubview(text(panelText("No reviews for this title"), size: 23 * unit, weight: 500,
                                          style: .body, color: .secondaryLabel))
        }
        if !cards.arrangedSubviews.isEmpty { content.addArrangedSubview(cards) }
        if data.pending {
            let spinner = UIActivityIndicatorView(style: .medium)
            spinner.startAnimating()
            spinner.accessibilityLabel = panelText("Loading…")
            if content.arrangedSubviews.isEmpty {
                let loading = card(radius: 28 * unit)
                loading.addArrangedSubview(spinner)
                loading.heightAnchor.constraint(greaterThanOrEqualToConstant: 140 * unit).isActive = true
                content.addArrangedSubview(loading)
            } else {
                let loading = UIStackView(arrangedSubviews: [spinner])
                loading.axis = .vertical
                loading.alignment = .trailing
                content.addArrangedSubview(loading)
            }
        }
    }

    private func scoreCard(_ data: Model, wide: Bool, unit: CGFloat) -> UIView {
        let plate = card(radius: 28 * unit)
        plate.directionalLayoutMargins = .init(top: 12, leading: 16, bottom: 12, trailing: 16)
        let copy = UIStackView()
        copy.axis = .vertical
        copy.alignment = .leading
        copy.spacing = 5
        let number = Double(data.score).formatted(.number.precision(.fractionLength(1)))
        let score = UIStackView(arrangedSubviews: [
            text(number, size: 76 * unit, weight: 800, style: .largeTitle),
            text("/ 10", size: 26 * unit, weight: 600, style: .body, color: .secondaryLabel)
        ])
        score.alignment = .lastBaseline
        score.spacing = 4
        copy.addArrangedSubview(score)
        copy.addArrangedSubview(reviewBadge(data.source, defaultColor: data.accent, unit: unit))
        if data.votes > 0 {
            let count = data.votes >= 1000
                ? "\(Double(data.votes / 100) / 10)k" : data.votes.formatted()
            let details = panelText("{n} votes on {src}")
                .replacingOccurrences(of: "{n}", with: count)
                .replacingOccurrences(of: "{src}", with: data.source)
            copy.addArrangedSubview(text(details, size: 19 * unit, weight: 600, style: .caption1, color: .secondaryLabel))
        }
        if data.distribution.isEmpty {
            plate.addArrangedSubview(copy)
            let gauge = UIProgressView()
            gauge.progress = min(1, max(0, data.score / 10))
            gauge.progressTintColor = NativeStyle.color(data.accent)
            gauge.trackTintColor = UIColor.white.withAlphaComponent(0.12)
            gauge.isAccessibilityElement = false
            plate.addArrangedSubview(gauge)
        } else {
            let bars = ratingsBars(data.distribution, accent: data.accent, unit: unit)
            let accessible = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
            let row = UIStackView(arrangedSubviews: [copy, bars])
            row.axis = accessible ? .vertical : .horizontal
            row.alignment = accessible ? .fill : .bottom
            row.distribution = accessible ? .fill : .fillEqually
            row.spacing = wide ? 12 : 7
            plate.addArrangedSubview(row)
        }
        return plate
    }

    private func ratingsBars(_ values: [Int32], accent: UInt32, unit: CGFloat) -> UIStackView {
        let chart = UIStackView()
        chart.distribution = .fillEqually
        chart.spacing = 3
        chart.semanticContentAttribute = .forceLeftToRight
        let high = max(1, values.max() ?? 1)
        let full = 150 * unit
        for (index, count) in values.enumerated() {
            let track = UIView()
            track.heightAnchor.constraint(equalToConstant: full).isActive = true
            let fill = UIView()
            fill.layer.cornerRadius = 2
            fill.backgroundColor = index > 6 ? NativeStyle.color(accent) : UIColor.white.withAlphaComponent(0.28)
            fill.translatesAutoresizingMaskIntoConstraints = false
            track.addSubview(fill)
            let height = max(2, full * CGFloat(count) / CGFloat(high))
            NSLayoutConstraint.activate([
                fill.leadingAnchor.constraint(equalTo: track.leadingAnchor),
                fill.trailingAnchor.constraint(equalTo: track.trailingAnchor),
                fill.bottomAnchor.constraint(equalTo: track.bottomAnchor),
                fill.heightAnchor.constraint(equalToConstant: height)
            ])
            let name = text("\(index + 1)", size: 17 * unit, weight: 600, style: .caption2, color: .tertiaryLabel)
            name.textAlignment = .center
            let bar = UIStackView(arrangedSubviews: [track, name])
            bar.axis = .vertical
            bar.spacing = 4
            bar.isAccessibilityElement = true
            bar.accessibilityLabel = "\(index + 1) / 10"
            bar.accessibilityValue = count.formatted()
            chart.addArrangedSubview(bar)
        }
        return chart
    }

    private func sourceCard(_ source: Source, accent: UInt32, unit: CGFloat) -> UIView {
        let tint = reviewColor(source.name, defaultColor: accent)
        let tile = card(radius: 22 * unit)
        tile.alignment = .leading
        tile.backgroundColor = ReferenceAppearance.tint(tint, alpha: 0.13)
        tile.layer.borderColor = ReferenceAppearance.tint(tint, alpha: 0.35).cgColor
        tile.addArrangedSubview(reviewBadge(source.name, defaultColor: accent, unit: unit))
        tile.addArrangedSubview(text(source.value, size: 42 * unit, weight: 800, style: .headline))
        return tile
    }

    private func card(radius: CGFloat) -> UIStackView {
        let view = UIStackView()
        view.axis = .vertical
        view.spacing = 8
        view.isLayoutMarginsRelativeArrangement = true
        view.directionalLayoutMargins = .init(top: 9, leading: 10, bottom: 9, trailing: 10)
        view.layer.cornerRadius = radius
        view.layer.borderWidth = 0.75
        view.layer.borderColor = UIColor.white.withAlphaComponent(0.07).cgColor
        view.backgroundColor = NativeStyle.surface
        return view
    }

    private func text(_ value: String, size: CGFloat, weight: Int, style: UIFont.TextStyle,
                      color: UIColor? = nil) -> UILabel {
        let label = UILabel()
        label.font = ReferenceAppearance.font(size, weight: weight, textStyle: style)
        label.adjustsFontForContentSizeCategory = true
        label.text = value
        label.textColor = color ?? ReferenceAppearance.text
        label.numberOfLines = 0
        return label
    }
}
