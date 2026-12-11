import UIKit

@MainActor
final class TitleRowCell: UITableViewCell {
    func render(title: String, detail: String, symbol: String, unit: CGFloat) {
        var content = defaultContentConfiguration()
        let icons = ["star": "star", "arrow.up.right.square": "ph_ext", "eye.slash": "spoilEye"]
        content.text = title
        content.secondaryText = detail.isEmpty ? nil : detail
        content.image = icons[symbol].flatMap { ReferenceAppearance.icon($0, size: 29 * unit) } ?? UIImage(systemName: symbol)
        content.textProperties.font = ReferenceAppearance.font(27 * unit, weight: 800, textStyle: .headline)
        content.textProperties.numberOfLines = 0
        content.secondaryTextProperties.font = ReferenceAppearance.font(23 * unit, weight: 500, textStyle: .footnote)
        content.secondaryTextProperties.numberOfLines = 0
        content.secondaryTextProperties.color = UIColor.white.withAlphaComponent(0.63)
        contentConfiguration = content
        var background = UIBackgroundConfiguration.listGroupedCell()
        background.backgroundColor = UIColor.white.withAlphaComponent(0.035)
        background.strokeColor = UIColor.white.withAlphaComponent(0.07)
        background.strokeWidth = 0.65
        backgroundConfiguration = background
    }
}
