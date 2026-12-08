import UIKit

@MainActor
final class NativePageChrome {
    let header = UIStackView()
    let tabs = UIStackView()
    let title = UILabel()
    private let sidebar: UIButton
    private let back: UIButton
    private let leadingLabel: String
    private let cast: UIButton
    private var destinations: [UIButton] = []
    private let downloadIndicator = UIView()
    private var nextDownloadUpdate: CFTimeInterval = 0
    private let names = ["Home", "Library", "Downloads", "Search"]

    init(leadingSymbol: String = "chevron.backward", leadingLabel: String = "Back",
         onBack: @escaping () -> Void = { sb_panel_navigate(Int32(SB_NAV_BACK), 0) },
         onTab: @escaping (Int32) -> Void = { sb_panel_navigate(Int32(SB_NAV_TAB), $0) }) {
        self.leadingLabel = leadingLabel
        sidebar = panelButton("sidebar.leading", label: "") { sb_panel_navigate(Int32(SB_NAV_SIDEBAR), 0) }
        back = panelButton(leadingSymbol, label: "", action: onBack)
        cast = panelButton("airplay.video", label: "") { sb_panel_navigate(Int32(SB_NAV_TV), 0) }
        title.font = .preferredFont(forTextStyle: .headline)
        title.adjustsFontForContentSizeCategory = true
        title.textAlignment = .center
        title.numberOfLines = 2
        title.accessibilityTraits = .header
        title.setContentHuggingPriority(.defaultLow, for: .horizontal)

        header.alignment = .center
        [sidebar, back, title, cast].forEach(header.addArrangedSubview)
        tabs.distribution = .fillEqually
        tabs.layer.cornerRadius = 18
        tabs.layer.cornerCurve = .continuous
        tabs.backgroundColor = UIColor(red: 28 / 255, green: 23 / 255, blue: 45 / 255, alpha: 1)
        let symbols = ["house", "books.vertical", "arrow.down.to.line", "magnifyingglass"]
        for (index, symbol) in symbols.enumerated() {
            let button = panelButton(symbol, label: "") { onTab(Int32(index)) }
            var configuration = button.configuration
            configuration?.imagePlacement = .top
            configuration?.imagePadding = 3
            configuration?.titleLineBreakMode = .byTruncatingTail
            configuration?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
                var attributes = attributes
                attributes.font = .preferredFont(forTextStyle: .caption2)
                return attributes
            }
            button.configuration = configuration
            tabs.addArrangedSubview(button)
            destinations.append(button)
        }
        let downloads = destinations[2]
        downloadIndicator.backgroundColor = .systemPurple
        downloadIndicator.layer.cornerRadius = 3.5
        downloadIndicator.translatesAutoresizingMaskIntoConstraints = false
        downloadIndicator.isUserInteractionEnabled = false
        downloadIndicator.isHidden = true
        downloads.addSubview(downloadIndicator)
        NSLayoutConstraint.activate([
            downloadIndicator.topAnchor.constraint(equalTo: downloads.topAnchor, constant: 6),
            downloadIndicator.trailingAnchor.constraint(equalTo: downloads.trailingAnchor, constant: -12),
            downloadIndicator.widthAnchor.constraint(equalToConstant: 7),
            downloadIndicator.heightAnchor.constraint(equalToConstant: 7)
        ])
        updateLabels()
    }

    func updateLabels() {
        sidebar.accessibilityLabel = panelText("Sidebar")
        back.accessibilityLabel = panelText(leadingLabel)
        cast.accessibilityLabel = panelText("Cast to TV")
        for (index, button) in destinations.enumerated() {
            let label = panelText(names[index])
            if button.configuration?.title != label { button.configuration?.title = label }
            if button.accessibilityLabel != label { button.accessibilityLabel = label }
        }
    }

    func updateDownloadActivity() {
        let now = CACurrentMediaTime()
        guard now >= nextDownloadUpdate else { return }
        nextDownloadUpdate = now + 1
        let running = sb_downloads_running() != 0
        downloadIndicator.isHidden = !running
        destinations[2].accessibilityValue = running ? panelText("Downloading") : nil
    }

    func setLeadingMenu(_ menu: UIMenu?) {
        back.menu = menu
    }

    func showSidebar(_ visible: Bool) {
        if sidebar.isHidden == visible { sidebar.isHidden = !visible }
    }

    func select(_ destination: Int?) {
        for (index, button) in destinations.enumerated() {
            let selected = index == destination
            button.isSelected = selected
            if selected { button.accessibilityTraits.insert(.selected) }
            else { button.accessibilityTraits.remove(.selected) }
        }
    }
}
