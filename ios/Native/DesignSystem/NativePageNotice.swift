import UIKit

@MainActor
final class NativePageNotice: UILabel {
    override init(frame: CGRect) {
        super.init(frame: frame)
        numberOfLines = 0
        font = .preferredFont(forTextStyle: .footnote)
        adjustsFontForContentSizeCategory = true
        textAlignment = .center
        backgroundColor = .secondarySystemGroupedBackground
        isUserInteractionEnabled = false
        layer.cornerRadius = 12
        clipsToBounds = true
        isHidden = true
    }

    required init?(coder: NSCoder) { nil }

    func update() {
        let message = panelString(sb_native_notice())
        guard text != message else { return }
        text = message
        isHidden = message.isEmpty
        if !message.isEmpty { UIAccessibility.post(notification: .announcement, argument: message) }
    }
}
