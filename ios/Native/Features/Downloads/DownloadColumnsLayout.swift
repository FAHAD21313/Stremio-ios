import UIKit

@MainActor
final class DownloadColumnsLayout: UICollectionViewLayout {
    private struct Band {
        let top: CGFloat
        let bottom: CGFloat
        let items: Range<Int>
    }

    private var frames: [UICollectionViewLayoutAttributes] = []
    private var bands: [Band] = []
    private var size = CGSize.zero
    private var lengths: [Int] = []
    private var unit: CGFloat = 0.57
    private var contentSizeCategory = UIContentSizeCategory.large
    private var needsFrames = true

    override var flipsHorizontallyInOppositeLayoutDirection: Bool { true }
    override var collectionViewContentSize: CGSize { size }

    func update(unit: CGFloat, contentSizeCategory: UIContentSizeCategory, lengths: [Int]) {
        guard self.unit != unit || self.contentSizeCategory != contentSizeCategory || self.lengths != lengths else { return }
        self.unit = unit
        self.contentSizeCategory = contentSizeCategory
        self.lengths = lengths
        needsFrames = true
        invalidateLayout()
    }

    override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool {
        newBounds.width != size.width
    }

    override func prepare() {
        super.prepare()
        guard let collectionView else { return }
        let count = collectionView.numberOfSections == 0 ? 0 : collectionView.numberOfItems(inSection: 0)
        let width = collectionView.bounds.width
        guard needsFrames || size.width != width || frames.count != count else { return }
        needsFrames = false
        frames.removeAll(keepingCapacity: true)
        bands.removeAll(keepingCapacity: true)
        size = CGSize(width: width, height: 0)
        guard count > 0, width > 0 else { return }

        let cards = lengths.reduce(0, +) == count ? lengths : Array(repeating: 1, count: count)
        let margin = 20 * unit
        let gap = 24 * unit
        let column = max(1, (width - 2 * margin - gap) / 2)
        let body = ReferenceAppearance.font(22 * unit, weight: 700, textStyle: .headline).lineHeight
        let detail = ReferenceAppearance.font(20 * unit, weight: 600, textStyle: .footnote).lineHeight
        let cardHeight = max(236 * unit, body * 2 + detail * 4 + 24)
        let episodeHeight = max(88 * unit, body + detail * 2 + 12)
        var y = 6 * unit
        var item = 0
        for pair in stride(from: 0, to: cards.count, by: 2) {
            let start = item
            var bottom = y
            for index in pair..<min(cards.count, pair + 2) {
                let x = margin + CGFloat(index - pair) * (column + gap)
                var nextY = y
                for offset in 0..<cards[index] {
                    let child = offset != 0
                    let inset = child ? 8 * unit : 0
                    let height = child ? episodeHeight : cardHeight
                    let attributes = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: item, section: 0))
                    attributes.frame = CGRect(x: x + inset, y: nextY, width: max(1, column - 2 * inset), height: height)
                    frames.append(attributes)
                    item += 1
                    nextY += height + (child ? 8 : 4) * unit
                }
                bottom = max(bottom, nextY)
            }
            bands.append(Band(top: y, bottom: bottom, items: start..<item))
            y = bottom + 16 * unit
        }
        size.height = y
    }

    override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        guard indexPath.section == 0, frames.indices.contains(indexPath.item) else { return nil }
        return frames[indexPath.item]
    }

    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        var first = 0
        var end = bands.count
        while first < end {
            let middle = (first + end) / 2
            if bands[middle].bottom < rect.minY { first = middle + 1 }
            else { end = middle }
        }
        var visible: [UICollectionViewLayoutAttributes] = []
        for band in bands[first...] {
            if band.top > rect.maxY { break }
            visible.append(contentsOf: frames[band.items].filter { $0.frame.intersects(rect) })
        }
        return visible
    }
}

@MainActor
final class DownloadCardCell: ArtworkListCell {
    private let reveal = UIView()
    private let bin = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        reveal.isUserInteractionEnabled = false
        reveal.isAccessibilityElement = false
        reveal.backgroundColor = NativeStyle.color(0xe53e3e)
        reveal.layer.cornerRadius = 12
        reveal.clipsToBounds = true
        bin.image = ReferenceAppearance.icon("ph_trash", size: 24)
        bin.tintColor = .white
        bin.contentMode = .center
        bin.frame = reveal.bounds
        bin.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        reveal.addSubview(bin)
        addSubview(reveal)
        clearSwipe()
    }

    required init?(coder: NSCoder) { nil }

    override func prepareForReuse() {
        super.prepareForReuse()
        clearSwipe()
    }

    func revealDelete(distance: CGFloat, rtl: Bool) {
        let width = min(bounds.width, distance)
        reveal.frame = CGRect(x: rtl ? 0 : bounds.width - width, y: 2, width: width, height: max(0, bounds.height - 4))
        reveal.isHidden = width <= 0
        bin.alpha = min(1, width / 30)
        contentView.transform = CGAffineTransform(translationX: rtl ? width : -width, y: 0)
    }

    func clearSwipe() {
        contentView.transform = .identity
        reveal.isHidden = true
    }
}
