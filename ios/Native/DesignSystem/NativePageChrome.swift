import UIKit

@MainActor
final class NativePageChrome {
    let header = UIStackView()
    let tabs = UIView()
    let title = UILabel()

    private enum Labels { case icons, names, both }

    private let topBar = ChromeLayoutView()
    private let leading = UIStackView()
    private let strip = UIStackView()
    private let capsule = ReferenceGlass.control()
    private let sidebar = NativePageChrome.button("ph_sidebar", fallback: "sidebar.leading") {
        sb_panel_navigate(Int32(SB_NAV_SIDEBAR), 0)
    }
    private let cast = NativePageChrome.button("ph_cast", fallback: "airplay.video") {
        sb_panel_navigate(Int32(SB_NAV_TV), 0)
    }
    private let back: UIButton
    private let leadingLabel: String
    private let leadingName: String
    private let leadingFallback: String
    private let destinations: [UIButton]
    private let downloadIndicator = UIView()
    private let names = ["Home", "Library", "Downloads", "Search"]
    private let icons = ["ph_home", "ph_lib", "ph_down", "ph_search"]
    private let fallbacks = ["house", "books.vertical", "arrow.down.to.line", "magnifyingglass"]

    private var topHeight: NSLayoutConstraint!
    private var tabHeight: NSLayoutConstraint!
    private var stripWidth: NSLayoutConstraint!
    private var stripConstraints: [NSLayoutConstraint] = []
    private var castConstraints: [NSLayoutConstraint] = []
    private var trailingAction: UIButton?
    private var nextDownloadUpdate: CFTimeInterval = 0
    private var unit: CGFloat = 0.57
    private var labels: Labels = .icons
    private var wide = false
    private var selected: Int?
    private var accent: UInt32 = 0
    private var translated: [String] = []
    private var lastWidth: CGFloat = 0
    private var lastCategory: UIContentSizeCategory?
    private var activeAvatar: ReferenceAvatar?
    private var avatarImage: UIImage?

    init(leadingSymbol: String = "chevron.backward", leadingLabel: String = "Back",
         onBack: @escaping () -> Void = { sb_panel_navigate(Int32(SB_NAV_BACK), 0) },
         onTab: @escaping (Int32) -> Void = { sb_panel_navigate(Int32(SB_NAV_TAB), $0) }) {
        self.leadingLabel = leadingLabel
        leadingFallback = leadingSymbol
        leadingName = leadingSymbol == "chevron.backward" ? "ph_back" : "ph_user"
        back = Self.button(leadingName, fallback: leadingSymbol, action: onBack)
        destinations = (0..<4).map { index in
            UIButton(configuration: .plain(), primaryAction: UIAction { _ in onTab(Int32(index)) })
        }

        header.axis = .vertical
        header.spacing = 0
        title.font = .preferredFont(forTextStyle: .headline)
        title.adjustsFontForContentSizeCategory = true
        title.textAlignment = .center
        title.textColor = ReferenceAppearance.text
        title.numberOfLines = 2
        title.accessibilityTraits = .header
        header.addArrangedSubview(topBar)
        header.addArrangedSubview(title)

        leading.alignment = .center
        leading.spacing = 6
        leading.addArrangedSubview(sidebar)
        leading.translatesAutoresizingMaskIntoConstraints = false
        cast.translatesAutoresizingMaskIntoConstraints = false
        topBar.addSubview(leading)
        topHeight = topBar.heightAnchor.constraint(equalToConstant: 52)
        for button in [sidebar, back] {
            let square = button.widthAnchor.constraint(equalTo: button.heightAnchor)
            square.priority = .defaultHigh
            square.isActive = true
        }
        topHeight.priority = .required - 1
        tabHeight = tabs.heightAnchor.constraint(equalToConstant: 52)
        tabHeight.priority = .defaultHigh
        NSLayoutConstraint.activate([
            topHeight, tabHeight,
            leading.leadingAnchor.constraint(equalTo: topBar.leadingAnchor),
            leading.topAnchor.constraint(equalTo: topBar.topAnchor),
            leading.bottomAnchor.constraint(equalTo: topBar.bottomAnchor)
        ])

        strip.distribution = .fillEqually
        strip.isLayoutMarginsRelativeArrangement = true
        strip.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4)
        destinations.forEach(strip.addArrangedSubview)
        updateLabels()
        placeStrip()
        topBar.laidOut = { [weak self] in self?.updateGeometry() }

        let downloads = destinations[2]
        downloadIndicator.backgroundColor = .systemPurple
        downloadIndicator.layer.cornerRadius = 3.5
        downloadIndicator.translatesAutoresizingMaskIntoConstraints = false
        downloadIndicator.isUserInteractionEnabled = false
        downloadIndicator.isHidden = true
        downloads.addSubview(downloadIndicator)
        NSLayoutConstraint.activate([
            downloadIndicator.topAnchor.constraint(equalTo: downloads.topAnchor, constant: 2),
            downloadIndicator.centerXAnchor.constraint(equalTo: downloads.centerXAnchor, constant: 10),
            downloadIndicator.widthAnchor.constraint(equalToConstant: 7),
            downloadIndicator.heightAnchor.constraint(equalToConstant: 7)
        ])
    }

    private static func button(_ icon: String, fallback: String, action: @escaping () -> Void) -> UIButton {
        let result = UIButton(configuration: controlConfiguration(icon, fallback: fallback, size: 29),
                              primaryAction: UIAction { _ in action() })
        result.widthAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return result
    }

    private static func controlConfiguration(_ icon: String, fallback: String, size: CGFloat) -> UIButton.Configuration {
        var configuration = UIButton.Configuration.plain()
        configuration.image = ReferenceAppearance.icon(icon, size: size, mirrored: icon == "ph_back") ?? UIImage(systemName: fallback)
        configuration.baseForegroundColor = ReferenceAppearance.text
        configuration.contentInsets = .zero
        return configuration
    }

    private func circle(_ button: UIButton, enabled: Bool) {
        guard var configuration = button.configuration else { return }
        var background = UIBackgroundConfiguration.clear()
        if enabled {
            background.backgroundColor = UIColor.black.withAlphaComponent(0.24)
            background.strokeColor = UIColor.white.withAlphaComponent(0.15)
            background.strokeWidth = 0.75
        }
        configuration.background = background
        configuration.cornerStyle = .capsule
        button.configuration = configuration
    }

    private func placeStrip() {
        NSLayoutConstraint.deactivate(stripConstraints + castConstraints)
        castConstraints.removeAll()
        topBar.isHidden = !wide
        tabHeight.constant = wide ? 0 : max(49, 88 * unit)
        tabs.isAccessibilityElement = false
        tabs.accessibilityElementsHidden = wide

        for view in [back, cast] {
            strip.removeArrangedSubview(view)
            leading.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        if wide {
            leading.addArrangedSubview(back)
            topBar.addSubview(cast)
            castConstraints = [
                cast.trailingAnchor.constraint(equalTo: topBar.trailingAnchor),
                cast.topAnchor.constraint(equalTo: topBar.topAnchor),
                cast.bottomAnchor.constraint(equalTo: topBar.bottomAnchor),
                cast.widthAnchor.constraint(equalTo: topBar.heightAnchor)
            ]
            if let trailingAction {
                trailingAction.translatesAutoresizingMaskIntoConstraints = false
                topBar.addSubview(trailingAction)
                castConstraints += [
                    trailingAction.trailingAnchor.constraint(equalTo: cast.leadingAnchor, constant: -6),
                    trailingAction.topAnchor.constraint(equalTo: topBar.topAnchor),
                    trailingAction.bottomAnchor.constraint(equalTo: topBar.bottomAnchor),
                    trailingAction.widthAnchor.constraint(equalTo: topBar.heightAnchor)
                ]
            }
            NSLayoutConstraint.activate(castConstraints)
        } else {
            trailingAction?.removeFromSuperview()
            strip.insertArrangedSubview(back, at: 0)
            strip.addArrangedSubview(cast)
        }
        circle(sidebar, enabled: wide)
        circle(back, enabled: wide)
        circle(cast, enabled: wide)
        let holder: UIView = wide ? topBar : tabs
        for view in [capsule, strip] {
            view.translatesAutoresizingMaskIntoConstraints = false
            holder.addSubview(view)
        }
        stripWidth = strip.widthAnchor.constraint(equalToConstant: 434)
        stripWidth.priority = .defaultHigh
        let clearance = wide ? 210 * unit : 0
        stripConstraints = [
            strip.centerXAnchor.constraint(equalTo: holder.centerXAnchor),
            strip.topAnchor.constraint(equalTo: holder.topAnchor),
            strip.bottomAnchor.constraint(equalTo: holder.bottomAnchor),
            strip.widthAnchor.constraint(lessThanOrEqualTo: holder.widthAnchor, constant: -clearance),
            stripWidth
        ]
        if wide {
            stripConstraints += [
                strip.leadingAnchor.constraint(greaterThanOrEqualTo: leading.trailingAnchor, constant: 6),
                strip.trailingAnchor.constraint(lessThanOrEqualTo: (trailingAction ?? cast).leadingAnchor, constant: -6)
            ]
        }
        stripConstraints += [
            capsule.topAnchor.constraint(equalTo: strip.topAnchor),
            capsule.bottomAnchor.constraint(equalTo: strip.bottomAnchor),
            capsule.leadingAnchor.constraint(equalTo: wide ? strip.leadingAnchor : destinations[0].leadingAnchor, constant: -2),
            capsule.trailingAnchor.constraint(equalTo: wide ? strip.trailingAnchor : destinations[3].trailingAnchor, constant: 2)
        ]
        NSLayoutConstraint.activate(stripConstraints)
        updateGeometry(force: true)
    }

    func updateLabels() {
        sidebar.accessibilityLabel = panelText("Sidebar")
        back.accessibilityLabel = panelText(leadingLabel)
        cast.accessibilityLabel = panelText("Cast to TV")
        let localized = names.map(panelText)
        if localized != translated {
            translated = localized
            for (index, button) in destinations.enumerated() { button.accessibilityLabel = localized[index] }
            updateGeometry(force: true)
        }
    }

    private func updateGeometry(force: Bool = false) {
        let width = header.window?.bounds.width ?? (header.bounds.width > 0 ? header.bounds.width : 390)
        let scale = ReferenceAppearance.pointsPerUnit(width: width)
        let newAccent = sb_panel_accent()
        let category = header.traitCollection.preferredContentSizeCategory
        let layoutWidth = topBar.bounds.width > 0 ? topBar.bounds.width : width - 16
        guard force || abs(scale - unit) > 0.005 || layoutWidth != lastWidth || newAccent != accent || category != lastCategory else { return }
        lastWidth = layoutWidth
        lastCategory = category
        let font = ReferenceAppearance.font(23 * scale, weight: 700, textStyle: .subheadline)
        let widest = translated.map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        let room = max(160, layoutWidth - max(188 * scale + 24, 200))
        let bothWidth = 4 * (widest + 106 * scale) + 12 * scale
        let namesWidth = 4 * (widest + 44 * scale) + 12 * scale
        let style: Labels = !wide ? .icons : bothWidth <= room ? .both : namesWidth <= room ? .names : .icons
        let height = max(49, 88 * scale)
        if topHeight.constant != height { topHeight.constant = height }
        if !wide && tabHeight.constant != height { tabHeight.constant = height }
        let idealWidth = !wide ? 760 * scale : style == .both ? bothWidth : style == .names ? namesWidth : 516 * scale
        if let stripWidth, abs(stripWidth.constant - idealWidth) > 0.25 { stripWidth.constant = idealWidth }
        unit = scale
        labels = style
        accent = newAccent
        downloadIndicator.backgroundColor = NativeStyle.color(accent)
        title.font = ReferenceAppearance.font(32 * unit, weight: 800, textStyle: .title3)
        for (button, icon, fallback) in [(sidebar, "ph_sidebar", "sidebar.leading"),
                                         (back, leadingName, leadingFallback), (cast, "ph_cast", "airplay.video")] {
            button.configuration = Self.controlConfiguration(icon, fallback: fallback, size: 52 * unit)
            circle(button, enabled: wide)
        }
        updateAvatarImage()
        renderTabs(font)
    }

    private func renderTabs(_ font: UIFont) {
        for (index, button) in destinations.enumerated() {
            let active = index == selected
            var config = UIButton.Configuration.plain()
            config.baseForegroundColor = active ? ReferenceAppearance.text : UIColor.white.withAlphaComponent(0.65)
            if labels != .names {
                config.image = ReferenceAppearance.icon(icons[index], size: (labels == .both ? 40 : 52) * unit)
                    ?? UIImage(systemName: fallbacks[index])
            }
            if labels != .icons { config.title = translated.indices.contains(index) ? translated[index] : names[index] }
            config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { input in
                var output = input
                output.font = font
                return output
            }
            config.titleLineBreakMode = .byTruncatingTail
            config.imagePadding = 6 * unit
            config.contentInsets = .zero
            config.cornerStyle = .capsule
            if active {
                config.background.backgroundColor = ReferenceAppearance.tint(accent, alpha: 0.27)
                config.background.strokeColor = UIColor.white.withAlphaComponent(0.14)
                config.background.strokeWidth = 0.75
                config.background.backgroundInsets = NSDirectionalEdgeInsets(top: 0, leading: 2, bottom: 0, trailing: 2)
            }
            button.configuration = config
            button.isSelected = active
            if active { button.accessibilityTraits.insert(.selected) }
            else { button.accessibilityTraits.remove(.selected) }
        }
    }

    func updateDownloadActivity() {
        let now = CACurrentMediaTime()
        guard now >= nextDownloadUpdate else { return }
        nextDownloadUpdate = now + 1
        let running = sb_downloads_running() != 0
        downloadIndicator.isHidden = !running
        destinations[2].accessibilityValue = running ? panelText("Downloading") : nil
        updateGeometry()
        if leadingName == "ph_user" { refreshAvatar() }
    }

    private func refreshAvatar() {
        var seed: UInt32 = 0
        var palette: Int32 = 0
        let next = sb_active_profile_avatar(&seed, &palette) == 0 ? nil : ReferenceAvatar(seed: seed, palette: palette)
        guard activeAvatar != next else { return }
        activeAvatar = next
        avatarImage = nil
        if let next {
            ReferenceAvatarImages.load(next) { [weak self] image in
                guard let self, self.activeAvatar == next else { return }
                self.avatarImage = image
                self.updateAvatarImage()
            }
        } else {
            back.configuration?.image = ReferenceAppearance.icon(leadingName, size: 52 * unit)
                ?? UIImage(systemName: leadingFallback)
        }
    }

    private func updateAvatarImage() {
        guard let mask = avatarImage?.cgImage else { return }
        back.configuration?.image = UIImage(cgImage: mask, scale: CGFloat(mask.width) / (68 * unit), orientation: .up)
            .withRenderingMode(.alwaysOriginal)
    }

    func setTrailingAction(_ button: UIButton) {
        trailingAction?.removeFromSuperview()
        trailingAction = button
        if wide { placeStrip() }
    }

    func setLeadingMenu(_ menu: UIMenu?) {
        back.menu = menu
    }

    func showSidebar(_ visible: Bool) {
        guard wide != visible else { return }
        wide = visible
        placeStrip()
    }

    func select(_ destination: Int?) {
        guard selected != destination else { return }
        selected = destination
        renderTabs(ReferenceAppearance.font(23 * unit, weight: 700, textStyle: .subheadline))
    }
}

@MainActor
final class PageHeaderOverlay: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self || hit is UIStackView ? nil : hit
    }
}

@MainActor
private final class ChromeLayoutView: UIView {
    var laidOut: (() -> Void)?

    override func layoutSubviews() {
        super.layoutSubviews()
        laidOut?()
    }
}
