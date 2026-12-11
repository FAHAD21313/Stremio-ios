import SwiftUI
import UIKit

@MainActor
final class TitleReviewShelfCell: UITableViewCell, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    struct Comment: Equatable {
        let author: String
        let source: String
        let text: String
        let date: String
        let score: Int32
        let hidden: Bool
    }

    private lazy var shelf = UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewFlowLayout())
    private var height: NSLayoutConstraint?
    private var session: UInt32?
    private var comments: [Comment] = []
    private var wide = false
    private var unit: CGFloat = 0
    private var accent: UInt32 = 0
    private var select: ((Int) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        backgroundColor = .clear
        let layout = shelf.collectionViewLayout as! UICollectionViewFlowLayout
        layout.scrollDirection = .horizontal
        layout.minimumLineSpacing = 9
        layout.sectionInset = .init(top: 0, left: 16, bottom: 0, right: 16)
        shelf.dataSource = self
        shelf.delegate = self
        shelf.showsHorizontalScrollIndicator = false
        shelf.backgroundColor = .clear
        shelf.allowsFocus = true
        shelf.register(TitleReviewCardCell.self, forCellWithReuseIdentifier: "review")
        shelf.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(shelf)
        let height = shelf.heightAnchor.constraint(equalToConstant: 205)
        self.height = height
        NSLayoutConstraint.activate([
            shelf.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            shelf.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            shelf.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 3),
            shelf.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8),
            height
        ])
    }

    required init?(coder: NSCoder) { nil }

    func render(_ comments: [Comment], session: UInt32, wide: Bool, unit: CGFloat, accent: UInt32,
                select: @escaping (Int) -> Void) {
        self.select = select
        let fresh = self.session != session
        let resize = self.wide != wide || abs(self.unit - unit) > 0.005
        let recolor = self.accent != accent
        guard fresh || resize || recolor || self.comments != comments else { return }
        let old = self.comments
        self.session = session
        self.wide = wide
        self.unit = unit
        self.accent = accent
        self.comments = comments
        let line = ReferenceAppearance.font(24 * unit, weight: 500, textStyle: .footnote).lineHeight
        height?.constant = max(360 * unit, line * 7 + 56)
        if resize { shelf.collectionViewLayout.invalidateLayout() }
        if fresh || resize || recolor || old.count != comments.count {
            shelf.reloadData()
            if fresh { shelf.setContentOffset(.zero, animated: false) }
        } else {
            let updated = comments.indices.filter { comments[$0] != old[$0] }
            if !updated.isEmpty { shelf.reloadItems(at: updated.map { IndexPath(item: $0, section: 0) }) }
        }
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { comments.count }

    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout,
                        sizeForItemAt path: IndexPath) -> CGSize {
        let room = max(1, collectionView.bounds.width - 32)
        let size: CGFloat
        if wide {
            let columns: CGFloat = room > 1000 * unit ? 3 : 2
            let preview: CGFloat = comments.count > Int(columns) ? 24 : 0
            size = (room - (columns - 1) * 9 - preview) / columns
        } else {
            size = room * 0.84
        }
        return CGSize(width: max(1, size), height: max(1, collectionView.bounds.height))
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt path: IndexPath) -> UICollectionViewCell {
        let card = collectionView.dequeueReusableCell(withReuseIdentifier: "review", for: path) as! TitleReviewCardCell
        card.render(comments[path.item], unit: unit, accent: accent)
        return card
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt path: IndexPath) {
        collectionView.deselectItem(at: path, animated: false)
        select?(path.item)
    }
}

@MainActor
private final class TitleReviewCardCell: UICollectionViewCell {
    private let header = UIStackView()
    private let author = UILabel()
    private let score = UIButton(type: .system)
    private let date = UILabel()
    private let summary = UILabel()
    private let spoiler = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        accessibilityTraits = .button
        contentView.backgroundColor = NativeStyle.surface
        contentView.layer.borderColor = UIColor.white.withAlphaComponent(0.08).cgColor
        contentView.layer.borderWidth = 0.75
        contentView.layer.cornerRadius = 15
        contentView.clipsToBounds = true
        header.spacing = 6
        header.alignment = .center
        header.addArrangedSubview(author)
        header.addArrangedSubview(score)
        author.setContentHuggingPriority(.defaultLow, for: .horizontal)
        author.lineBreakMode = .byTruncatingTail
        score.isUserInteractionEnabled = false
        score.setContentCompressionResistancePriority(.required, for: .horizontal)
        date.textColor = .tertiaryLabel
        summary.textColor = UIColor.white.withAlphaComponent(0.83)
        summary.numberOfLines = 5
        spoiler.contentMode = .center
        spoiler.tintColor = .secondaryLabel
        spoiler.heightAnchor.constraint(equalToConstant: 35).isActive = true
        let layout = UIStackView(arrangedSubviews: [header, date, spoiler, summary, UIView()])
        layout.axis = .vertical
        layout.spacing = 7
        layout.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(layout)
        NSLayoutConstraint.activate([
            layout.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            layout.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            layout.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            layout.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10)
        ])
    }

    required init?(coder: NSCoder) { nil }

    func render(_ comment: TitleReviewShelfCell.Comment, unit: CGFloat, accent: UInt32) {
        if header.arrangedSubviews.count == 3 { header.arrangedSubviews[0].removeFromSuperview() }
        header.insertArrangedSubview(reviewBadge(comment.source, defaultColor: accent, unit: unit), at: 0)
        author.text = comment.author
        author.font = ReferenceAppearance.font(24 * unit, weight: 700, textStyle: .headline)
        date.text = comment.date
        date.font = ReferenceAppearance.font(20 * unit, weight: 600, textStyle: .caption1)
        date.isHidden = comment.date.isEmpty
        let text = comment.hidden ? panelText("Spoiler: tap to read") : comment.text
        spoiler.isHidden = !comment.hidden
        spoiler.image = ReferenceAppearance.icon("spoilEye", size: 32 * unit)
        summary.textAlignment = comment.hidden ? .center : .natural
        summary.font = ReferenceAppearance.font(24 * unit, weight: comment.hidden ? 700 : 500, textStyle: .footnote)
        summary.text = text
        score.isHidden = comment.score <= 0
        var chip = ReferenceAppearance.pill(comment.score.formatted(), unit: unit)
        chip.contentInsets = .init(top: 3, leading: 6, bottom: 3, trailing: 6)
        chip.background.backgroundColor = ReferenceAppearance.tint(accent, alpha: 0.3)
        score.configuration = chip
        accessibilityLabel = [comment.source, comment.author, comment.date, comment.score > 0 ? "\(comment.score) / 10" : "", text]
            .filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

@MainActor
struct TitleReviewReader: View {
    let comment: TitleReviewShelfCell.Comment
    let close: () -> Void
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        GeometryReader { proxy in
            let unit = ReferenceAppearance.pointsPerUnit(width: proxy.size.width)
            let wide = sizeClass == .regular
            ZStack(alignment: wide ? .center : .bottom) {
                Color.black.opacity(0.51).ignoresSafeArea().onTapGesture(perform: close).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 10) {
                    if !wide {
                        Capsule().fill(.white.opacity(0.28)).frame(width: 34, height: 3)
                            .frame(maxWidth: .infinity).accessibilityHidden(true)
                    }
                    HStack(spacing: 7) {
                        Text(comment.source).foregroundStyle(.white.opacity(0.65)).font(.footnote.bold())
                        Text(comment.author)
                            .font(ReferenceAppearance.swiftFont(30 * unit, weight: 800, textStyle: .headline))
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 4)
                        if comment.score > 0 {
                            Text(comment.score.formatted()).font(.headline)
                                .padding(.horizontal, 9).padding(.vertical, 5)
                                .background(Color(uiColor: NativeStyle.color(sb_panel_accent())).opacity(0.3), in: Capsule())
                        }
                        Button(action: close) {
                            if let image = ReferenceAppearance.icon("ph_x", size: 22) {
                                Image(uiImage: image).renderingMode(.template).frame(minWidth: 44, minHeight: 44)
                            } else {
                                Image(systemName: "xmark").frame(minWidth: 44, minHeight: 44)
                            }
                        }
                        .accessibilityLabel(panelText("Close"))
                    }
                    .contentShape(Rectangle())
                    .simultaneousGesture(DragGesture(minimumDistance: 18).onEnded { gesture in
                        if gesture.translation.height > 80 { close() }
                    })
                    ScrollView {
                        Text(comment.text)
                            .textSelection(.enabled)
                            .font(ReferenceAppearance.swiftFont(28 * unit, weight: 500, textStyle: .body))
                            .foregroundStyle(.white.opacity(0.88))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(15)
                .frame(width: max(1, min(proxy.size.width - 16, 880 * unit)),
                       height: max(1, min(proxy.size.height - 16, proxy.size.height * 0.75)))
                .background { ReferenceSheetBackground(radius: 44 * unit) }
                .padding(.bottom, wide ? 0 : 6)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .environment(\.layoutDirection, i18n_rtl() != 0 ? .rightToLeft : .leftToRight)
        .accessibilityAction(.escape) { close() }
    }
}
