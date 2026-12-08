import UIKit

@MainActor
final class DownloadDetailsViewController: UIViewController {
    private let metadata: String
    private let lines: [String]
    private let file: String
    private let playOnTV: (() -> Void)?

    init(title: String, metadata: String, lines: [String], file: String, playOnTV: (() -> Void)?) {
        self.metadata = metadata
        self.lines = lines
        self.file = file
        self.playOnTV = playOnTV
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak self] _ in
            self?.dismiss(animated: true)
        })
        let scroll = UIScrollView()
        let content = UIStackView()
        content.axis = .vertical
        content.spacing = 14
        func label(_ text: String, style: UIFont.TextStyle = .body) {
            guard !text.isEmpty else { return }
            let label = UILabel()
            label.text = text
            label.numberOfLines = 0
            label.lineBreakMode = .byCharWrapping
            label.font = .preferredFont(forTextStyle: style)
            label.adjustsFontForContentSizeCategory = true
            content.addArrangedSubview(label)
        }
        label(metadata, style: .subheadline)
        if let playOnTV {
            let button = UIButton(type: .system)
            button.setTitle(panelText("Play on TV"), for: .normal)
            button.addAction(UIAction { _ in playOnTV() }, for: .touchUpInside)
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            content.addArrangedSubview(button)
        }
        if lines.isEmpty || lines.allSatisfy(\.isEmpty) { label(panelText("No details kept for this download.")) }
        else {
            label(lines[0], style: .headline)
            if lines.count > 1 { label(lines[1]) }
            if lines.count > 2 && !lines[2].isEmpty {
                label(panelText("DETAILS"), style: .headline)
                label(lines[2])
            }
        }
        if !file.isEmpty {
            label(panelText("FILE"), style: .headline)
            label(file)
        }
        scroll.translatesAutoresizingMaskIntoConstraints = false
        content.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        scroll.addSubview(content)
        let safe = view.safeAreaLayoutGuide
        let area = scroll.contentLayoutGuide
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: safe.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: safe.bottomAnchor),
            content.topAnchor.constraint(equalTo: area.topAnchor, constant: 16),
            content.leadingAnchor.constraint(equalTo: area.leadingAnchor, constant: 20),
            content.trailingAnchor.constraint(equalTo: area.trailingAnchor, constant: -20),
            content.bottomAnchor.constraint(equalTo: area.bottomAnchor, constant: -20),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -40)
        ])
    }
}
