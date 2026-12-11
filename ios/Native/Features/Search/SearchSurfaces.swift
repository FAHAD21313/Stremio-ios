import UIKit

@MainActor
final class SearchSuggestionsView: UIView, UITableViewDataSource, UITableViewDelegate {
    private let table = UITableView(frame: .zero, style: .plain)
    private var terms: [String] = []
    private var rowHeight: CGFloat = 44
    private var compact = false
    private var unit: CGFloat = 0.57
    private var positionPriority = false
    var select: ((String) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = NativeStyle.color(0x1e1b28).withAlphaComponent(0.98)
        layer.cornerRadius = 15
        layer.cornerCurve = .continuous
        layer.borderWidth = 0.75
        layer.borderColor = UIColor.white.withAlphaComponent(0.14).cgColor
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.37
        layer.shadowRadius = 14
        layer.shadowOffset = CGSize(width: 0, height: 5)
        table.backgroundColor = .clear
        table.separatorStyle = .none
        table.contentInsetAdjustmentBehavior = .never
        table.keyboardDismissMode = .none
        table.showsVerticalScrollIndicator = false
        table.dataSource = self
        table.delegate = self
        table.register(UITableViewCell.self, forCellReuseIdentifier: "search-suggestion")
        table.translatesAutoresizingMaskIntoConstraints = false
        addSubview(table)
        NSLayoutConstraint.activate([
            table.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 5),
            table.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -5),
            table.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            table.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4)
        ])
        isHidden = true
    }

    required init?(coder: NSCoder) { nil }

    func show(_ model: [String], compact: Bool, unit: CGFloat) -> CGFloat {
        let shown = compact ? Array(model.reversed()) : model
        isHidden = shown.isEmpty
        guard terms != shown || self.unit != unit || self.compact != compact else {
            return CGFloat(shown.count) * rowHeight + 8
        }
        terms = shown
        self.compact = compact
        self.unit = unit
        let font = ReferenceAppearance.font(28 * unit, weight: 500, textStyle: .body)
        rowHeight = max(44, 76 * unit, font.lineHeight + 16)
        table.rowHeight = rowHeight
        positionPriority = true
        table.reloadData()
        setNeedsLayout()
        return CGFloat(shown.count) * rowHeight + 8
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard positionPriority, !terms.isEmpty, table.bounds.height > 0 else { return }
        positionPriority = false
        table.layoutIfNeeded()
        let offset = compact ? max(0, table.contentSize.height - table.bounds.height) : 0
        table.setContentOffset(CGPoint(x: 0, y: offset), animated: false)
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { terms.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "search-suggestion", for: indexPath)
        var content = cell.defaultContentConfiguration()
        content.text = terms[indexPath.row]
        content.image = ReferenceAppearance.icon("ph_search", size: 36 * unit)
        content.imageProperties.tintColor = UIColor.white.withAlphaComponent(0.44)
        content.textProperties.color = ReferenceAppearance.text
        content.textProperties.font = ReferenceAppearance.font(28 * unit, weight: 500, textStyle: .body)
        cell.backgroundColor = .clear
        cell.contentConfiguration = content
        cell.accessibilityTraits = .button
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: false)
        guard terms.indices.contains(indexPath.row) else { return }
        select?(terms[indexPath.row])
    }
}

@MainActor
final class SearchLinkCell: UICollectionViewCell {
    private let icon = UIImageView()
    private let plate = ReferenceGlass.sheet()
    private let title = UILabel()
    private let detail = UILabel()
    private lazy var buttonSize = icon.widthAnchor.constraint(equalToConstant: 57)

    override init(frame: CGRect) {
        super.init(frame: frame)
        icon.contentMode = .center
        icon.tintColor = .white
        icon.clipsToBounds = true
        title.textColor = ReferenceAppearance.text
        title.numberOfLines = 2
        title.adjustsFontForContentSizeCategory = true
        detail.numberOfLines = 1
        detail.adjustsFontForContentSizeCategory = true
        let words = UIStackView(arrangedSubviews: [title, detail])
        words.axis = .vertical
        words.spacing = 3
        let row = UIStackView(arrangedSubviews: [icon, words])
        row.alignment = .center
        row.spacing = 12
        plate.translatesAutoresizingMaskIntoConstraints = false
        row.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(plate)
        contentView.addSubview(row)
        buttonSize.priority = .required - 1
        NSLayoutConstraint.activate([
            plate.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            plate.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            plate.topAnchor.constraint(equalTo: contentView.topAnchor),
            plate.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            row.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
            row.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -14),
            row.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -12),
            buttonSize,
            icon.heightAnchor.constraint(equalTo: icon.widthAnchor)
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { nil }

    override var isHighlighted: Bool {
        didSet { contentView.alpha = isHighlighted ? 0.76 : 1 }
    }

    func render(title: String, host: String, unit: CGFloat, accent: UInt32) {
        buttonSize.constant = 104 * unit
        icon.layer.cornerRadius = buttonSize.constant / 2
        icon.image = ReferenceAppearance.icon("p_play", size: 52 * unit)
        icon.backgroundColor = NativeStyle.color(accent)
        self.title.text = title
        self.title.font = ReferenceAppearance.font(32 * unit, weight: 800, textStyle: .headline)
        detail.text = host.isEmpty ? panelText("Play link") : "\(panelText("Play link")) · \(host)"
        detail.font = ReferenceAppearance.font(23 * unit, weight: 600, textStyle: .footnote)
        detail.textColor = UIColor.white.withAlphaComponent(0.67)
        accessibilityLabel = title
        accessibilityValue = detail.text
    }
}

@MainActor
final class SearchWaitingCell: UICollectionViewCell {
    private let indicator = UIActivityIndicatorView(style: .medium)

    override init(frame: CGRect) {
        super.init(frame: frame)
        indicator.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(indicator)
        NSLayoutConstraint.activate([
            indicator.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            indicator.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            contentView.heightAnchor.constraint(greaterThanOrEqualToConstant: 54)
        ])
        indicator.startAnimating()
        accessibilityLabel = panelText("Searching…")
        isAccessibilityElement = true
    }

    required init?(coder: NSCoder) { nil }
}
