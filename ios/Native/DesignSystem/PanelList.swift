import UIKit

func panelString(_ value: UnsafePointer<CChar>?) -> String {
    guard let value else { return "" }
    return String(cString: value)
}

func panelText(_ key: String) -> String {
    panelString(T(key))
}

func panelCountedText(_ key: String, _ replacements: (String, Int)...) -> String {
    replacements.reduce(panelText(key)) { text, pair in
        text.replacingOccurrences(of: "{\(pair.0)}", with: pair.1.formatted())
    }
}

struct PanelOption: Equatable {
    let value: String
    let title: String
}

struct PanelRow: Equatable {
    var kind: Int32 = Int32(SB_PANEL_TEXT)
    var flags: Int32 = 0
    var title: String
    var detail: String
    var symbol: String = ""
    var color: UInt32 = 0
    var argument: Int32 = 0
    var key: String = ""
    var options: [PanelOption] = []
    var action: SBPanelAction?
    var avatar: ReferenceAvatar?

    func has(_ flag: Int32) -> Bool { flags & flag != 0 }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.kind == rhs.kind && lhs.flags == rhs.flags && lhs.title == rhs.title &&
        lhs.detail == rhs.detail && lhs.symbol == rhs.symbol && lhs.color == rhs.color &&
        lhs.argument == rhs.argument && lhs.key == rhs.key && lhs.options == rhs.options &&
        lhs.avatar == rhs.avatar && (lhs.action == nil) == (rhs.action == nil)
    }
}

struct PanelSection: Equatable {
    var title: String = ""
    var rows: [PanelRow] = []
}

final class PanelSnapshot {
    var sections: [PanelSection] = []

    static let emit: SBPanelEmit = { context, source in
        guard let context, let item = source?.pointee else { return }
        let model = Unmanaged<PanelSnapshot>.fromOpaque(context).takeUnretainedValue()
        if item.kind == Int32(SB_PANEL_SECTION) {
            model.sections.append(PanelSection(title: panelString(item.title)))
            return
        }
        if model.sections.isEmpty { model.sections.append(PanelSection()) }
        var row = PanelRow(kind: item.kind, flags: item.flags, title: panelString(item.title),
                           detail: panelString(item.detail), symbol: panelString(item.symbol),
                           color: item.color, argument: item.argument, key: panelString(item.key), action: item.action)
        if row.has(Int32(SB_PANEL_PROFILE)) {
            row.avatar = ReferenceAvatar(seed: item.avatar_seed, palette: item.avatar_palette)
        }
        if let options = item.options, item.option_count > 0 {
            row.options = (0..<Int(item.option_count)).map { index in
                let option = options[index]
                return PanelOption(value: panelString(option.v), title: panelString(T(option.lb)))
            }
        }
        model.sections[model.sections.count - 1].rows.append(row)
    }
}

@MainActor
final class PanelList: NSObject, UITableViewDataSource, UITableViewDelegate {
    enum Presentation { case standard, settings, sidebar, cardMenu }

    let table: UITableView
    var didScroll: ((CGFloat) -> Void)?
    var pointScale: CGFloat = 0.57 {
        didSet { if oldValue != pointScale { metricsChanged = true } }
    }
    var releaseNotes = false {
        didSet {
            guard oldValue != releaseNotes else { return }
            metricsChanged = true
            table.separatorStyle = releaseNotes ? .none : .singleLine
        }
    }
    var trailingMenuIcons = false {
        didSet { if oldValue != trailingMenuIcons { metricsChanged = true } }
    }
    private var metricsChanged = false
    var activate: ((PanelRow, UIView) -> Void)?
    var toggle: ((PanelRow, Bool) -> Void)?
    var move: ((Int32, Int32) -> Void)?
    var artworkURLs: ((PanelRow) -> [String])?
    private lazy var artwork = PosterArtwork()
    private var sections: [PanelSection] = []
    private let presentation: Presentation
    private var sidebar: Bool { presentation == .sidebar }
    private var usesReferenceStyle: Bool { presentation != .standard }
    private var accent: UInt32 = 0

    init(_ presentation: Presentation = .standard) {
        self.presentation = presentation
        table = UITableView(frame: .zero, style: .grouped)
        super.init()
        table.backgroundColor = .clear
        table.separatorStyle = sidebar || presentation == .cardMenu ? .none : .singleLine
        if presentation == .settings { table.separatorColor = UIColor.white.withAlphaComponent(0.055) }
        table.contentInsetAdjustmentBehavior = .never
        table.keyboardDismissMode = .interactive
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 52
        table.allowsFocus = true
        table.allowsSelectionDuringEditing = true
        table.dataSource = self
        table.delegate = self
        table.register(UITableViewCell.self, forCellReuseIdentifier: "Panel row")
        table.register(PanelArtworkCell.self, forCellReuseIdentifier: PanelArtworkCell.identifier)
        table.register(ReferenceAvatarCell.self, forCellReuseIdentifier: ReferenceAvatarCell.identifier)
    }

    func show(_ next: [PanelSection], preserveScroll: Bool = true) {
        let currentAccent = usesReferenceStyle ? sb_panel_accent() : 0
        guard sections != next || accent != currentAccent || metricsChanged else { sections = next; return }
        accent = currentAccent
        metricsChanged = false
        let position = table.contentOffset
        sections = next
        table.reloadData()
        if preserveScroll {
            table.layoutIfNeeded()
            let lowerEdge = max(-table.adjustedContentInset.top,
                                table.contentSize.height - table.bounds.height + table.adjustedContentInset.bottom)
            table.contentOffset.y = min(position.y, lowerEdge)
        } else {
            table.setContentOffset(CGPoint(x: 0, y: -table.adjustedContentInset.top), animated: false)
        }
    }

    func numberOfSections(in tableView: UITableView) -> Int { sections.count }
    var displayedRowCount: Int {
        sections.indices.reduce(0) { $0 + tableView(table, numberOfRowsInSection: $1) }
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        cardMenuMarks(in: section) == nil ? sections[section].rows.count : 1
    }

    private func cardMenuMarks(in section: Int) -> [PanelRow]? {
        guard presentation == .cardMenu else { return nil }
        let rows = sections[section].rows
        guard rows.count == 3, rows.allSatisfy({ $0.has(Int32(SB_PANEL_CHECK)) }) else { return nil }
        return rows
    }
    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        let title = sections[section].title
        return title.isEmpty ? nil : title
    }

    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        if releaseNotes { return 0.01 }
        guard usesReferenceStyle else { return UITableView.automaticDimension }
        if sections[section].title.isEmpty { return section == 0 ? 0.01 : (presentation == .cardMenu ? 8 : 18) * pointScale }
        return UIFontMetrics(forTextStyle: .footnote).scaledValue(for: (sidebar ? 48 : 58) * pointScale)
    }

    func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat {
        usesReferenceStyle ? (sidebar || presentation == .cardMenu ? 0.01 : 17 * pointScale) : UITableView.automaticDimension
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        let text = sections[section].title
        guard usesReferenceStyle && !text.isEmpty else { return nil }
        let header = UITableViewHeaderFooterView()
        var content = UIListContentConfiguration.groupedHeader()
        content.text = text
        content.textProperties.transform = .none
        content.textProperties.font = ReferenceAppearance.font(21 * pointScale, weight: 800, textStyle: .footnote)
        content.textProperties.color = ReferenceAppearance.secondary
        content.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 3, leading: (sidebar ? 26 : 12) * pointScale, bottom: 3, trailing: 8)
        header.contentConfiguration = content
        header.backgroundConfiguration = .clear()
        return header
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        guard usesReferenceStyle, !tableView.traitCollection.preferredContentSizeCategory.isAccessibilityCategory else {
            return UITableView.automaticDimension
        }
        let row = sections[indexPath.section].rows[indexPath.row]
        if sidebar { return max(35, (row.has(Int32(SB_PANEL_INDENTED)) ? 62 : 84) * pointScale) }
        if presentation == .cardMenu { return max(44, 86 * pointScale) }
        if row.kind == Int32(SB_PANEL_TEXT) && !row.detail.isEmpty { return UITableView.automaticDimension }
        return max(52, 100 * pointScale)
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if let marks = cardMenuMarks(in: indexPath.section) { return markCell(marks) }
        let row = sections[indexPath.section].rows[indexPath.row]
        let reuse: String
        if row.has(Int32(SB_PANEL_REORDER)) && artworkURLs != nil { reuse = PanelArtworkCell.identifier }
        else if usesReferenceStyle && row.avatar != nil { reuse = ReferenceAvatarCell.identifier }
        else { reuse = "Panel row" }
        let cell = tableView.dequeueReusableCell(withIdentifier: reuse, for: indexPath)
        let selected = row.has(Int32(SB_PANEL_SELECTED))
        let destructive = row.has(Int32(SB_PANEL_DESTRUCTIVE))
        let disabled = row.has(Int32(SB_PANEL_DISABLED))
        let actionable = !disabled && (row.action != nil || !row.options.isEmpty || row.kind == Int32(SB_PANEL_TOGGLE) ||
                                      row.has(Int32(SB_PANEL_ACTION_ID)))

        let account = row.has(Int32(SB_PANEL_ACCOUNT))
        let badge = row.has(Int32(SB_PANEL_BADGE))
        let trailing = sidebar || row.has(Int32(SB_PANEL_TRAILING)) || row.kind == Int32(SB_PANEL_OPTIONS)
        var content: UIListContentConfiguration = usesReferenceStyle && trailing ? .valueCell() : .subtitleCell()
        content.text = account ? row.detail : row.title
        content.secondaryText = row.detail.isEmpty || account || badge ? nil : row.detail
        content.textProperties.numberOfLines = 0
        content.secondaryTextProperties.numberOfLines = 0
        content.textProperties.color = disabled ? .secondaryLabel : destructive ? .systemRed : .label
        if row.has(Int32(SB_PANEL_INDENTED)) { content.directionalLayoutMargins.leading = 41 }
        if !row.symbol.isEmpty {
            content.image = UIImage(systemName: row.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 18))
            content.imageProperties.tintColor = destructive ? .systemRed :
                row.color == 0 ? table.tintColor : NativeStyle.color(row.color)
            content.imageProperties.reservedLayoutSize = CGSize(width: 24, height: 24)
        }
        if usesReferenceStyle {
            let indented = row.has(Int32(SB_PANEL_INDENTED))
            let start = (indented ? 78 : 26) * pointScale
            let faceSize = (sidebar ? 38 : 44) * pointScale
            let color = disabled ? ReferenceAppearance.secondary : destructive && !account
                ? NativeStyle.color(0xf07a7a) : ReferenceAppearance.text
            content.textProperties.color = color
            content.textProperties.font = ReferenceAppearance.font((indented ? 23 : 25) * pointScale,
                                                                    weight: selected && sidebar ? 800 : account ? 700 : 600, textStyle: .body)
            content.secondaryTextProperties.font = ReferenceAppearance.font(21 * pointScale, weight: 500, textStyle: .footnote)
            content.secondaryTextProperties.color = ReferenceAppearance.secondary
            content.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 6, leading: start, bottom: 6, trailing: 18 * pointScale)
            content.imageToTextPadding = (sidebar ? 14 : 26) * pointScale
            content.image = ReferenceAppearance.icon(row.symbol, size: faceSize) ?? content.image
            content.imageProperties.tintColor = UIColor.white.withAlphaComponent(selected ? 1 : 0.84)
            content.imageProperties.reservedLayoutSize = CGSize(width: faceSize, height: faceSize)
        }
        if releaseNotes {
            content.image = ReferenceAppearance.icon(row.symbol, size: 36 * pointScale)
                ?? ReferenceAppearance.icon("check", size: 36 * pointScale)
            content.imageProperties.tintColor = ReferenceAppearance.text
            content.imageProperties.reservedLayoutSize = CGSize(width: 48 * pointScale, height: 40 * pointScale)
            content.imageToTextPadding = 16 * pointScale
            content.textProperties.font = ReferenceAppearance.font(25 * pointScale, weight: 700, textStyle: .body)
            content.secondaryTextProperties.font = ReferenceAppearance.font(21 * pointScale, weight: 500, textStyle: .footnote)
            content.secondaryTextProperties.color = ReferenceAppearance.secondary
            content.secondaryTextProperties.numberOfLines = tableView.traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? 0 : 3
        }
        let trailingGlyph = presentation == .cardMenu && trailingMenuIcons
            ? content.image : nil
        if presentation == .cardMenu {
            content.textProperties.color = ReferenceAppearance.text
            content.imageProperties.tintColor = selected ? NativeStyle.color(accent) : ReferenceAppearance.text
            content.directionalLayoutMargins.leading = (trailingMenuIcons ? 42 : 34) * pointScale
            if trailingMenuIcons { content.image = nil }
        }
        if let cell = cell as? PanelArtworkCell { cell.configure(content) }
        else { cell.contentConfiguration = content }
        if let cell = cell as? ReferenceAvatarCell, let avatar = row.avatar {
            cell.show(avatar, size: (sidebar ? 56 : 52) * pointScale, padding: (sidebar ? 11 : 21) * pointScale, content: content)
        }
        cell.selectionStyle = actionable ? .default : .none
        var background = UIBackgroundConfiguration.listGroupedCell()
        if releaseNotes {
            background = .clear()
        } else if sidebar {
            background = .clear()
            background.backgroundColor = selected ? ReferenceAppearance.tint(accent, alpha: 0.34) : .clear
            background.cornerRadius = 40 * pointScale
            background.backgroundInsets = NSDirectionalEdgeInsets(top: 1.5, leading: 0, bottom: 1.5, trailing: 0)
        } else if presentation == .cardMenu {
            background = .clear()
            if selected {
                background.backgroundColor = ReferenceAppearance.tint(accent, alpha: 0.2)
                background.cornerRadius = 16 * pointScale
                background.backgroundInsets = NSDirectionalEdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8)
            }
        } else if presentation == .settings {
            background = settingsBackground(at: indexPath)
            cell.separatorInset = UIEdgeInsets(top: 0, left: 96 * pointScale, bottom: 0, right: 0)
        }
        cell.backgroundConfiguration = background
        cell.accessoryView = nil
        cell.editingAccessoryView = nil
        cell.accessoryType = .none
        cell.showsReorderControl = row.has(Int32(SB_PANEL_REORDER))
        cell.accessibilityTraits = actionable ? .button : .staticText
        if selected && row.kind != Int32(SB_PANEL_TOGGLE) { cell.accessibilityTraits.insert(.selected) }
        if usesReferenceStyle {
            cell.accessibilityLabel = account ? "\(row.detail), \(row.title)" : row.title
            cell.accessibilityValue = account || row.detail.isEmpty ? nil : row.detail
        }
        if row.kind == Int32(SB_PANEL_TOGGLE) {
            let control = UISwitch()
            control.isOn = selected
            control.accessibilityLabel = row.title
            control.addAction(UIAction { [weak self, weak control] _ in
                guard let control else { return }
                self?.toggle?(row, control.isOn)
            }, for: .valueChanged)
            if tableView.isEditing { cell.editingAccessoryView = control }
            else { cell.accessoryView = control }
        } else if let trailingGlyph {
            let accessory = UIImageView(image: trailingGlyph)
            accessory.tintColor = selected ? NativeStyle.color(accent) : ReferenceAppearance.text
            cell.accessoryView = accessory
        } else if row.has(Int32(SB_PANEL_CHECK)) {
            cell.accessoryType = selected ? .checkmark : .none
        } else if sidebar && row.avatar != nil && row.symbol == "lock.circle" {
            let lock = UIImageView(image: ReferenceAppearance.icon("pf_lock", size: 16))
            lock.tintColor = ReferenceAppearance.secondary
            cell.accessoryView = lock
        } else if presentation == .settings && actionable {
            let accessory = UIImageView(image: ReferenceAppearance.icon(account && destructive ? "st_out" : "ph_chev", size: 22, mirrored: true))
            accessory.tintColor = account && destructive ? NativeStyle.color(0xf07a7a) : ReferenceAppearance.secondary
            if account {
                accessory.frame = CGRect(x: 0, y: 0, width: 48, height: 48)
                accessory.contentMode = .center
                accessory.layer.cornerRadius = 24
                accessory.backgroundColor = destructive ? ReferenceAppearance.tint(0xe54848, alpha: 0.20)
                    : ReferenceAppearance.tint(accent, alpha: 0.35)
            } else if badge {
                let mark = UIView(frame: CGRect(x: 0, y: 0, width: 34, height: 22))
                let dot = UIView(frame: CGRect(x: 1, y: 7, width: 8, height: 8))
                dot.backgroundColor = .systemGreen
                dot.layer.cornerRadius = 4
                accessory.frame = CGRect(x: 12, y: 0, width: 22, height: 22)
                mark.addSubview(dot)
                mark.addSubview(accessory)
                cell.accessoryView = mark
                return cell
            }
            cell.accessoryView = accessory
        } else if !sidebar && presentation != .cardMenu && actionable {
            cell.accessoryType = .disclosureIndicator
        }
        return cell
    }

    private func markCell(_ rows: [PanelRow]) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.selectionStyle = .none
        cell.backgroundConfiguration = .clear()
        let lane = UIStackView()
        lane.distribution = .fillEqually
        lane.translatesAutoresizingMaskIntoConstraints = false
        cell.contentView.addSubview(lane)
        NSLayoutConstraint.activate([
            lane.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: 12 * pointScale),
            lane.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -12 * pointScale),
            lane.topAnchor.constraint(equalTo: cell.contentView.topAnchor),
            lane.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor),
            lane.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
        let available = table.bounds.width / CGFloat(rows.count) - 12
        let font = ReferenceAppearance.font(25 * pointScale, weight: 600, textStyle: .body)
        for row in rows {
            let selected = row.has(Int32(SB_PANEL_SELECTED))
            var config = UIButton.Configuration.plain()
            config.image = ReferenceAppearance.icon(row.symbol, size: 40 * pointScale)
            config.imagePadding = 12 * pointScale
            config.contentInsets = .zero
            config.cornerStyle = .capsule
            config.baseForegroundColor = selected ? NativeStyle.color(row.color) : ReferenceAppearance.text
            if (row.title as NSString).size(withAttributes: [.font: font]).width + 52 * pointScale < available {
                config.title = row.title
                config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { input in
                    var text = input
                    text.font = font
                    return text
                }
            }
            let button = UIButton(configuration: config, primaryAction: UIAction { [weak self, weak cell] _ in
                guard let cell else { return }
                self?.activate?(row, cell)
            })
            button.accessibilityLabel = row.title
            if selected { button.accessibilityTraits.insert(.selected) }
            lane.addArrangedSubview(button)
        }
        return cell
    }

    private func settingsBackground(at indexPath: IndexPath) -> UIBackgroundConfiguration {
        let count = sections[indexPath.section].rows.count
        let start = CGFloat(indexPath.row) / CGFloat(count)
        let end = CGFloat(indexPath.row + 1) / CGFloat(count)
        let surface = ReferenceGlass(top: UIColor.white.withAlphaComponent(0.11 - 0.075 * start),
                                     bottom: UIColor.white.withAlphaComponent(0.11 - 0.075 * end),
                                     rim: 0, radius: 28 * pointScale)
        var corners: CACornerMask = []
        if indexPath.row == 0 { corners.formUnion([.layerMinXMinYCorner, .layerMaxXMinYCorner]) }
        if indexPath.row == count - 1 { corners.formUnion([.layerMinXMaxYCorner, .layerMaxXMaxYCorner]) }
        surface.layer.maskedCorners = corners
        var background = UIBackgroundConfiguration.clear()
        background.customView = surface
        return background
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard cardMenuMarks(in: indexPath.section) == nil else { return }
        guard let cell = tableView.cellForRow(at: indexPath) else { return }
        let row = sections[indexPath.section].rows[indexPath.row]
        guard !row.has(Int32(SB_PANEL_DISABLED)) else { return }
        if let control = (tableView.isEditing ? cell.editingAccessoryView : cell.accessoryView) as? UISwitch {
            control.setOn(!control.isOn, animated: true)
            toggle?(row, control.isOn)
        } else {
            activate?(row, cell)
        }
    }

    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        guard let cell = cell as? PanelArtworkCell, let artworkURLs else { return }
        cell.load(artworkURLs(sections[indexPath.section].rows[indexPath.row]), using: artwork)
    }

    func tableView(_ tableView: UITableView, didEndDisplaying cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        (cell as? PanelArtworkCell)?.stopLoading()
    }

    func pauseArtwork() {
        for case let cell as PanelArtworkCell in table.visibleCells { cell.stopLoading() }
    }

    func clearArtworkCache() { artwork.clear() }

    func refreshArtwork() {
        guard let artworkURLs else { return }
        for case let cell as PanelArtworkCell in table.visibleCells {
            guard let index = table.indexPath(for: cell), sections.indices.contains(index.section),
                  sections[index.section].rows.indices.contains(index.row) else { continue }
            cell.load(artworkURLs(sections[index.section].rows[index.row]), using: artwork)
        }
    }

    func tableView(_ tableView: UITableView, canMoveRowAt indexPath: IndexPath) -> Bool {
        sections[indexPath.section].rows[indexPath.row].has(Int32(SB_PANEL_REORDER))
    }

    func tableView(_ tableView: UITableView, editingStyleForRowAt indexPath: IndexPath) -> UITableViewCell.EditingStyle {
        .none
    }

    func tableView(_ tableView: UITableView, shouldIndentWhileEditingRowAt indexPath: IndexPath) -> Bool { false }

    func tableView(_ tableView: UITableView, targetIndexPathForMoveFromRowAt source: IndexPath,
                   toProposedIndexPath destination: IndexPath) -> IndexPath {
        destination.section == source.section ? destination : IndexPath(row: 0, section: source.section)
    }

    func tableView(_ tableView: UITableView, moveRowAt source: IndexPath, to destination: IndexPath) {
        guard source.section == destination.section, source.row != destination.row else { return }
        let row = sections[source.section].rows.remove(at: source.row)
        sections[source.section].rows.insert(row, at: destination.row)
        for index in sections[source.section].rows.indices { sections[source.section].rows[index].argument = Int32(index) }
        move?(Int32(source.row), Int32(destination.row))
    }

    func highlightReorderRow(_ row: Int) {
        guard let section = sections.firstIndex(where: { $0.rows.first?.has(Int32(SB_PANEL_REORDER)) == true }),
              sections[section].rows.indices.contains(row) else { return }
        let index = IndexPath(row: row, section: section)
        table.scrollToRow(at: index, at: .middle, animated: false)
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { sb_panel_activity() }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        didScroll?(max(0, scrollView.contentOffset.y + scrollView.adjustedContentInset.top))
    }
}

@MainActor
func panelButton(_ symbol: String, label: String, action: @escaping () -> Void) -> UIButton {
    var configuration = UIButton.Configuration.plain()
    configuration.image = UIImage(systemName: symbol)
    configuration.preferredSymbolConfigurationForImage = .init(pointSize: 19, weight: .medium)
    let button = UIButton(configuration: configuration, primaryAction: UIAction { _ in action() })
    button.accessibilityLabel = label
    button.widthAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
    button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
    return button
}
