import UIKit

@MainActor
final class OriginMark: UIView {
    init(radius: CGFloat) {
        super.init(frame: .zero)
        let brand = UIImage(named: "splash_mark")
        let artwork = UIImageView(image: brand ?? UIImage(systemName: "play.circle.fill"))
        artwork.contentMode = .scaleAspectFit
        artwork.tintColor = .systemPurple
        artwork.translatesAutoresizingMaskIntoConstraints = false
        addSubview(artwork)
        let diameter = radius * 2
        let imageWidth = brand == nil ? diameter : diameter / 0.47
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: diameter),
            heightAnchor.constraint(equalToConstant: diameter),
            artwork.widthAnchor.constraint(equalToConstant: imageWidth),
            artwork.heightAnchor.constraint(equalToConstant: imageWidth),
            artwork.centerXAnchor.constraint(equalTo: centerXAnchor),
            artwork.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        isAccessibilityElement = false
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { nil }
}

@MainActor
private final class SplashViewController: UIViewController {
    private let copy = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private var isLoadingSession: Bool?
    private var ending = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.overrideUserInterfaceStyle = .dark
        view.backgroundColor = UIColor(red: 12 / 255, green: 11 / 255, blue: 17 / 255, alpha: 1)
        view.accessibilityViewIsModal = true
        copy.textColor = .label
        copy.numberOfLines = 0
        copy.font = .preferredFont(forTextStyle: .title2)
        copy.adjustsFontForContentSizeCategory = true
        copy.textAlignment = .center
        copy.accessibilityTraits = .header
        let mark = OriginMark(radius: 65)
        let stack = UIStackView(arrangedSubviews: [mark, copy, spinner])
        stack.axis = .vertical
        stack.spacing = 20
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: safe.centerYAnchor),
            stack.widthAnchor.constraint(lessThanOrEqualTo: safe.widthAnchor, multiplier: 0.85)
        ])
    }

    func update(loading: Bool, finished: Bool) {
        loadViewIfNeeded()
        if isLoadingSession != loading {
            isLoadingSession = loading
            copy.text = loading ? panelText("Signing in…") : "ORIGIN"
            if loading { spinner.startAnimating() } else { spinner.stopAnimating() }
        }
        if ending != finished {
            ending = finished
            if finished, !UIAccessibility.isReduceMotionEnabled {
                UIView.animate(withDuration: 0.25) { self.copy.alpha = 0; self.spinner.alpha = 0 }
            } else {
                copy.alpha = 1
                spinner.alpha = 1
            }
        }
    }
}

@_cdecl("sb_native_splash_create")
@MainActor
func makeSplash() -> UnsafeMutableRawPointer { Unmanaged.passRetained(SplashViewController()).toOpaque() }

@_cdecl("sb_native_splash_update")
@MainActor
func updateSplash(_ address: UnsafeMutableRawPointer, _ loading: Int32, _ finished: Int32) {
    Unmanaged<SplashViewController>.fromOpaque(address).takeUnretainedValue().update(loading: loading != 0, finished: finished != 0)
}
