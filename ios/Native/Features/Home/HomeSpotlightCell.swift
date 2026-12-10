import UIKit

struct HomeSpotlightItem: Equatable {
    let title: String
    let category: String
    let summary: String
    let backdrop: String
    let logo: String
}

private final class SpotlightPagingLayout: UICollectionViewFlowLayout {
    override var flipsHorizontallyInOppositeLayoutDirection: Bool { true }
}

@MainActor
final class HomeSpotlightCell: UICollectionViewCell, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    private let layout = SpotlightPagingLayout()
    private lazy var pager = UICollectionView(frame: .zero, collectionViewLayout: layout)
    private let dots = UIPageControl()
    private var artwork: PosterArtwork?
    private var items: [HomeSpotlightItem] = []
    private var lastSize = CGSize.zero
    private var nextAdvance: CFTimeInterval = 0
    private var needsPosition = false
    private var currentPageIndex = 0
    var select: ((Int) -> Void)?
    var open: ((Int) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        layout.scrollDirection = .horizontal
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        pager.dataSource = self
        pager.delegate = self
        pager.isPagingEnabled = true
        pager.showsHorizontalScrollIndicator = false
        pager.backgroundColor = .clear
        pager.register(SpotlightCover.self, forCellWithReuseIdentifier: "cover")
        pager.translatesAutoresizingMaskIntoConstraints = false
        dots.translatesAutoresizingMaskIntoConstraints = false
        dots.hidesForSinglePage = true
        dots.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.move(to: self.dots.currentPage, animated: true)
        }, for: .valueChanged)
        contentView.addSubview(pager)
        contentView.addSubview(dots)
        NSLayoutConstraint.activate([
            pager.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            pager.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            pager.topAnchor.constraint(equalTo: contentView.topAnchor),
            pager.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            dots.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            dots.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -2)
        ])
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        if lastSize != pager.bounds.size {
            lastSize = pager.bounds.size
            layout.invalidateLayout()
            needsPosition = true
        }
        if needsPosition, !items.isEmpty, pager.bounds.width > 0 {
            needsPosition = false
            pager.layoutIfNeeded()
            move(to: currentPageIndex, animated: false)
        }
    }

    func show(_ models: [HomeSpotlightItem], selected: Int, artwork: PosterArtwork) {
        self.artwork = artwork
        guard items != models else { return }
        let countChanged = models.count != items.count
        items = models
        dots.numberOfPages = models.count
        currentPageIndex = max(0, min(selected, models.count - 1))
        if countChanged || pager.indexPathsForVisibleItems.isEmpty {
            pager.reloadData()
            needsPosition = true
            setNeedsLayout()
        } else {
            for path in pager.indexPathsForVisibleItems {
                (pager.cellForItem(at: path) as? SpotlightCover)?.show(models[path.item], artwork: artwork)
            }
        }
        dots.currentPage = currentPageIndex
        nextAdvance = CACurrentMediaTime() + 5
    }

    func advanceIfReady(_ now: CFTimeInterval) {
        guard items.count > 1, now >= nextAdvance, !pager.isDragging, !pager.isDecelerating,
              !UIAccessibility.isReduceMotionEnabled, !UIAccessibility.isVoiceOverRunning else { return }
        move(to: (currentPageIndex + 1) % items.count, animated: currentPageIndex + 1 < items.count)
    }

    func suspend() { nextAdvance = CACurrentMediaTime() + 5 }

    private func move(to index: Int, animated: Bool) {
        guard items.indices.contains(index), pager.numberOfItems(inSection: 0) > index else { return }
        currentPageIndex = index
        dots.currentPage = index
        nextAdvance = CACurrentMediaTime() + 5
        pager.scrollToItem(at: IndexPath(item: index, section: 0), at: .centeredHorizontally,
                           animated: animated && !UIAccessibility.isReduceMotionEnabled)
        select?(index)
    }

    private func settle() {
        let center = CGPoint(x: pager.bounds.midX, y: pager.bounds.midY)
        guard let index = pager.indexPathForItem(at: center)?.item else { return }
        currentPageIndex = index
        dots.currentPage = index
        nextAdvance = CACurrentMediaTime() + 5
        select?(index)
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { items.count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt path: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "cover", for: path)
        if let cell = cell as? SpotlightCover, let artwork { cell.show(items[path.item], artwork: artwork) }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout, sizeForItemAt path: IndexPath) -> CGSize {
        collectionView.bounds.size
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt path: IndexPath) {
        collectionView.deselectItem(at: path, animated: true)
        open?(path.item)
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { sb_panel_activity() }
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { settle() }
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate: Bool) { if !willDecelerate { settle() } }
}

@MainActor
private final class SpotlightCover: UICollectionViewCell {
    private let art = UIImageView()
    private let details = UIStackView()
    private var detailWidth: NSLayoutConstraint?
    private var detailLeading: NSLayoutConstraint?
    private var detailCenter: NSLayoutConstraint?
    private var logoHeight: NSLayoutConstraint?
    private var typographyWidth: CGFloat = 0
    private let logo = UIImageView()
    private let scrim = CAGradientLayer()
    private let name = UILabel()
    private let category = UILabel()
    private let summary = UILabel()
    private var artRequest: Operation?
    private var logoRequest: Operation?
    private var model: HomeSpotlightItem?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        accessibilityTraits = .button
        contentView.clipsToBounds = true
        contentView.backgroundColor = ReferenceAppearance.page
        art.contentMode = .scaleAspectFill
        logo.contentMode = .scaleAspectFit
        logo.isHidden = true
        scrim.colors = [UIColor.black.withAlphaComponent(0.2).cgColor, UIColor.clear.cgColor,
                        ReferenceAppearance.page.withAlphaComponent(0.58).cgColor, ReferenceAppearance.page.cgColor]
        scrim.locations = [0, 0.32, 0.76, 1]
        name.font = .preferredFont(forTextStyle: .title1)
        category.font = .preferredFont(forTextStyle: .footnote)
        summary.font = .preferredFont(forTextStyle: .subheadline)
        name.numberOfLines = 2
        category.numberOfLines = 2
        summary.numberOfLines = 3
        for label in [name, category, summary] {
            label.textColor = .white
            label.adjustsFontForContentSizeCategory = true
        }
        [logo, name, category, summary].forEach(details.addArrangedSubview)
        details.axis = .vertical
        details.alignment = .leading
        details.spacing = 5
        art.translatesAutoresizingMaskIntoConstraints = false
        details.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(art)
        contentView.layer.addSublayer(scrim)
        contentView.addSubview(details)
        let leading = details.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 30)
        let center = details.centerXAnchor.constraint(equalTo: contentView.centerXAnchor)
        let width = details.widthAnchor.constraint(equalTo: contentView.widthAnchor, multiplier: 0.9)
        let logoHeight = logo.heightAnchor.constraint(equalToConstant: 60)
        detailLeading = leading
        detailCenter = center
        detailWidth = width
        self.logoHeight = logoHeight
        NSLayoutConstraint.activate([
            center, width, logoHeight,
            art.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            art.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            art.topAnchor.constraint(equalTo: contentView.topAnchor),
            art.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            details.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -51),
            logo.widthAnchor.constraint(equalTo: details.widthAnchor, multiplier: 0.72),
            name.widthAnchor.constraint(equalTo: details.widthAnchor),
            category.widthAnchor.constraint(equalTo: details.widthAnchor),
            summary.widthAnchor.constraint(equalTo: details.widthAnchor)
        ])
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        scrim.frame = contentView.bounds
        CATransaction.commit()
        let width = contentView.bounds.width
        guard width > 0, typographyWidth != width else { return }
        typographyWidth = width
        let unit = ReferenceAppearance.pointsPerUnit(width: window?.bounds.width ?? width)
        let wide = width >= 620
        detailCenter?.isActive = !wide
        detailLeading?.constant = 64 * unit
        detailLeading?.isActive = wide
        detailWidth?.isActive = false
        let limit = details.widthAnchor.constraint(equalTo: contentView.widthAnchor, multiplier: wide ? 0.49 : 0.9)
        limit.isActive = true
        detailWidth = limit
        details.alignment = wide ? .leading : .center
        logo.contentMode = .scaleAspectFit
        logo.clipsToBounds = true
        logoHeight?.constant = (wide ? 145 : 103) * unit
        for label in [name, category, summary] { label.textAlignment = wide ? .natural : .center }
        name.font = ReferenceAppearance.font(46 * unit, weight: 800, textStyle: .title1)
        category.font = ReferenceAppearance.font(23 * unit, weight: 600, textStyle: .footnote)
        summary.font = ReferenceAppearance.font(24 * unit, weight: 400, textStyle: .subheadline)
        category.textColor = UIColor.white.withAlphaComponent(0.80)
        summary.textColor = UIColor.white.withAlphaComponent(0.82)
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        artRequest?.cancel()
        logoRequest?.cancel()
        art.image = nil
        logo.image = nil
        logo.isHidden = true
        name.isHidden = false
        model = nil
    }

    func show(_ item: HomeSpotlightItem, artwork: PosterArtwork) {
        guard item != model else { return }
        let previous = model
        model = item
        name.text = item.title
        category.text = item.category
        summary.text = item.summary
        accessibilityLabel = [item.title, item.category, item.summary].joined(separator: ", ")
        if previous?.backdrop != item.backdrop {
            artRequest?.cancel()
            artRequest = artwork.request(poster: "", backdrop: item.backdrop, pixels: 860) { [weak self] result in
                guard let self, self.model?.backdrop == item.backdrop else { return }
                self.art.image = result?.image
            }
        }
        if previous?.logo != item.logo {
            logoRequest?.cancel()
            logo.isHidden = true
            name.isHidden = false
            logoRequest = artwork.request(poster: item.logo, backdrop: "", pixels: 400) { [weak self] result in
                guard let self, self.model?.logo == item.logo else { return }
                self.logo.image = result?.image
                self.logo.isHidden = result == nil
                self.name.isHidden = result != nil
            }
        }
    }
}
