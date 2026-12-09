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

    func has(_ flag: Int32) -> Bool { flags & flag != 0 }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.kind == rhs.kind && lhs.flags == rhs.flags && lhs.title == rhs.title &&
        lhs.detail == rhs.detail && lhs.symbol == rhs.symbol && lhs.color == rhs.color &&
        lhs.argument == rhs.argument && lhs.key == rhs.key && lhs.options == rhs.options &&
        (lhs.action == nil) == (rhs.action == nil)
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
    let table: UITableView
    var activate: ((PanelRow, UIView) -> Void)?
    var toggle: ((PanelRow, Bool) -> Void)?
    var move: ((Int32, Int32) -> Void)?
    var artworkURLs: ((PanelRow) -> [String])?
    private lazy var artwork = PosterArtwork()
    private var sections: [PanelSection] = []
    private let sidebar: Bool

    init(sidebar: Bool = false) {
        self.sidebar = sidebar
        table = UITableView(frame: .zero, style: sidebar ? .insetGrouped : .grouped)
        super.init()
        table.backgroundColor = .clear
        table.separatorStyle = sidebar ? .none : .singleLine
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
    }

    func show(_ next: [PanelSection], preserveScroll: Bool = true) {
        guard sections != next else { sections = next; return }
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
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { sections[section].rows.count }
    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        let title = sections[section].title
        return title.isEmpty ? nil : title
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let row = sections[indexPath.section].rows[indexPath.row]
        let reuse = row.has(Int32(SB_PANEL_REORDER)) && artworkURLs != nil ? PanelArtworkCell.identifier : "Panel row"
        let cell = tableView.dequeueReusableCell(withIdentifier: reuse, for: indexPath)
        let selected = row.has(Int32(SB_PANEL_SELECTED))
        let destructive = row.has(Int32(SB_PANEL_DESTRUCTIVE))
        let disabled = row.has(Int32(SB_PANEL_DISABLED))
        let actionable = !disabled && (row.action != nil || !row.options.isEmpty || row.kind == Int32(SB_PANEL_TOGGLE) ||
                                      row.has(Int32(SB_PANEL_ACTION_ID)))

        var content = UIListContentConfiguration.subtitleCell()
        content.text = row.title
        content.secondaryText = row.detail.isEmpty ? nil : row.detail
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
        if let cell = cell as? PanelArtworkCell { cell.configure(content) }
        else { cell.contentConfiguration = content }
        cell.selectionStyle = actionable ? .default : .none
        var background = UIBackgroundConfiguration.listGroupedCell()
        if sidebar { background.backgroundColor = selected ? table.tintColor.withAlphaComponent(0.24) : .clear }
        cell.backgroundConfiguration = background
        cell.accessoryView = nil
        cell.editingAccessoryView = nil
        cell.accessoryType = .none
        cell.showsReorderControl = row.has(Int32(SB_PANEL_REORDER))
        cell.accessibilityTraits = actionable ? .button : .staticText
        if selected && row.kind != Int32(SB_PANEL_TOGGLE) { cell.accessibilityTraits.insert(.selected) }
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
        } else if row.has(Int32(SB_PANEL_CHECK)) {
            cell.accessoryType = selected ? .checkmark : .none
        } else if !sidebar && actionable {
            cell.accessoryType = .disclosureIndicator
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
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
