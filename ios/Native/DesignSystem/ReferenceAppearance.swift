import CoreText
import SwiftUI
import UIKit

@MainActor
enum ReferenceAppearance {
    static let page = NativeStyle.color(0x0c0b11)
    static let text = NativeStyle.color(0xf5f3fa)
    static let sheetTop = NativeStyle.color(0x292532)
    static let sheetBottom = NativeStyle.color(0x191620)
    static let secondary = UIColor.white.withAlphaComponent(0.54)

    static func pointsPerUnit(width: CGFloat) -> CGFloat {
        min(0.9, max(0.44, width / CGFloat(max(1, sb_panel_layout_width()))))
    }

    static func font(_ size: CGFloat, weight: Int, textStyle: UIFont.TextStyle) -> UIFont {
        let arabic = i18n_rtl() != 0
        let rounded = max(1, (size * 4).rounded() / 4)
        let category = UIApplication.shared.preferredContentSizeCategory
        let key = "\(arabic)/\(weight)/\(rounded)/\(textStyle.rawValue)/\(category.rawValue)" as NSString
        if let font = fontCache.object(forKey: key) { return font }
        let descriptor = arabic ? cairo : inter
        let systemWeight: UIFont.Weight = weight >= 900 ? .black : weight >= 800 ? .heavy :
            weight >= 700 ? .bold : weight >= 600 ? .semibold : .medium
        let font: UIFont
        if let descriptor {
            let variation = [NSNumber(value: 0x77676874): NSNumber(value: weight)] // wght
            font = UIFont(descriptor: descriptor.addingAttributes([UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): variation]), size: rounded)
        } else {
            font = .systemFont(ofSize: rounded, weight: systemWeight)
        }
        let scaled = UIFontMetrics(forTextStyle: textStyle).scaledFont(for: font)
        fontCache.setObject(scaled, forKey: key)
        return scaled
    }

    static func icon(_ name: String, size: CGFloat, mirrored: Bool = false) -> UIImage? {
        let points = max(1, (size * 4).rounded() / 4)
        let key = "\(name)/\(points)/\(mirrored)" as NSString
        if let image = iconCache.object(forKey: key) { return image }
        guard let index = icons.indices[name], let atlas = icons.image else { return nil }
        let tile = 108
        let rect = CGRect(x: (index % 8) * tile, y: (index / 8) * tile, width: tile, height: tile)
        guard let mask = atlas.cropping(to: rect) else { return nil }
        let template = UIImage(cgImage: mask, scale: CGFloat(tile) / points, orientation: .up).withRenderingMode(.alwaysTemplate)
        let image = mirrored ? template.imageFlippedForRightToLeftLayoutDirection() : template
        iconCache.setObject(image, forKey: key)
        return image
    }

    static func pill(_ title: String, selected: Bool = false, unit: CGFloat, icon: UIImage? = nil) -> UIButton.Configuration {
        var pill = UIButton.Configuration.plain()
        pill.title = title
        pill.image = icon
        pill.imagePadding = 6 * unit
        pill.cornerStyle = .capsule
        pill.titleLineBreakMode = .byTruncatingTail
        pill.baseForegroundColor = selected ? page : text
        pill.background.backgroundColor = selected ? text : UIColor.black.withAlphaComponent(0.27)
        pill.background.strokeColor = UIColor.white.withAlphaComponent(selected ? 0.16 : 0.11)
        pill.background.strokeWidth = 0.75
        pill.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 24 * unit, bottom: 8, trailing: 24 * unit)
        let type = font(25 * unit, weight: 700, textStyle: .subheadline)
        pill.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { input in
            var attributes = input
            attributes.font = type
            return attributes
        }
        return pill
    }

    static func tint(_ swatch: UInt32, alpha: CGFloat) -> UIColor {
        NativeStyle.color(swatch).withAlphaComponent(alpha)
    }

    private static let inter = register("InterVariable", postScriptName: "InterVariable")
    private static let cairo = register("Cairo", postScriptName: "Cairo-Regular")

    private static func register(_ file: String, postScriptName: String) -> UIFontDescriptor? {
        guard let url = Bundle.main.url(forResource: file, withExtension: "ttf", subdirectory: "assets/fonts") else { return nil }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        return UIFont(name: postScriptName, size: 16)?.fontDescriptor
    }

    private static let fontCache: NSCache<NSString, UIFont> = {
        let cache = NSCache<NSString, UIFont>()
        cache.countLimit = 96
        return cache
    }()

    private static let iconCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 128
        return cache
    }()

    private static let icons: (indices: [String: Int], image: CGImage?) = {
        let bundle = Bundle.main
        guard let url = bundle.url(forResource: "icon-index", withExtension: "txt", subdirectory: "Reference"),
              let contents = try? String(contentsOf: url, encoding: .utf8),
              let imageURL = bundle.url(forResource: "icon-masks", withExtension: "png", subdirectory: "Reference") else {
            return ([:], nil)
        }
        let indices = Dictionary(uniqueKeysWithValues: contents.split(whereSeparator: \.isNewline).enumerated().map { (String($0.element), $0.offset) })
        return (indices, UIImage(contentsOfFile: imageURL.path)?.cgImage)
    }()
}

@MainActor
final class ReferenceGlass: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }

    private let capsule: Bool

    init(top: UIColor, bottom: UIColor, rim: CGFloat, radius: CGFloat = 0, capsule: Bool = false) {
        self.capsule = capsule
        super.init(frame: .zero)
        let gradient = layer as! CAGradientLayer
        gradient.colors = [top.cgColor, bottom.cgColor]
        layer.borderColor = UIColor.white.withAlphaComponent(rim).cgColor
        layer.borderWidth = 0.75
        clipsToBounds = true
        isUserInteractionEnabled = false
        layer.cornerRadius = radius
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        if capsule { layer.cornerRadius = bounds.height / 2 }
    }

    static func sheet(radius: CGFloat = 24, material: UIBlurEffect.Style? = nil) -> ReferenceGlass {
        let surface = ReferenceGlass(top: ReferenceAppearance.sheetTop.withAlphaComponent(0.98),
                                     bottom: ReferenceAppearance.sheetBottom.withAlphaComponent(0.98),
                                     rim: 0.18, radius: radius)
        if let material, !UIAccessibility.isReduceTransparencyEnabled {
            (surface.layer as? CAGradientLayer)?.colors = nil
            let glass = UIVisualEffectView(effect: UIBlurEffect(style: material))
            glass.isUserInteractionEnabled = false
            glass.frame = surface.bounds
            glass.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            glass.contentView.backgroundColor = ReferenceAppearance.sheetBottom.withAlphaComponent(0.36)
            surface.addSubview(glass)
        }
        return surface
    }

    static func control() -> ReferenceGlass {
        ReferenceGlass(top: UIColor.white.withAlphaComponent(0.075),
                                  bottom: ReferenceAppearance.page.withAlphaComponent(0.42), rim: 0.16, capsule: true)
    }
}


@MainActor
struct ReferenceSheetBackground: View {
    var radius: CGFloat = 24

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape.fill(LinearGradient(colors: [
            Color(uiColor: ReferenceAppearance.sheetTop).opacity(0.98),
            Color(uiColor: ReferenceAppearance.sheetBottom).opacity(0.98)
        ], startPoint: .top, endPoint: .bottom))
        .overlay { shape.strokeBorder(.white.opacity(0.18), lineWidth: 0.75) }
        .allowsHitTesting(false)
    }
}
