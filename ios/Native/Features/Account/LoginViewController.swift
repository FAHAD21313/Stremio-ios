import UIKit

@MainActor
private final class LoginViewController: UIViewController, UITextFieldDelegate {
    private let scroll = UIScrollView()
    private let columns = UIStackView()
    private let heading = UIStackView()
    private let form = UIStackView()
    private let email = UITextField()
    private let password = UITextField()
    private let continueButton = UIButton(type: .system)
    private let reset = UIButton(type: .system)
    private let register = UIButton(type: .system)
    private let skip = UIButton(type: .system)
    private let links = UIStackView()
    private let errors = (0..<3).map { _ in UILabel() }
    private let notice = NativePageNotice()
    private var firstRefresh = true
    private var busy = false
    private var currentError = ""
    private var currentErrorField: Int32 = -1
    private var keyboardVisible = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.overrideUserInterfaceStyle = .dark
        view.backgroundColor = UIColor(red: 12 / 255, green: 11 / 255, blue: 17 / 255, alpha: 1)
        view.tintColor = .systemPurple
        view.semanticContentAttribute = i18n_rtl() != 0 ? .forceRightToLeft : .forceLeftToRight
        scroll.keyboardDismissMode = .interactive
        scroll.alwaysBounceVertical = true
        columns.spacing = 28
        heading.axis = .vertical
        heading.spacing = 12
        form.axis = .vertical
        form.spacing = 10
        let mark = OriginMark(radius: 24)
        let badge = UIStackView(arrangedSubviews: [mark, label("ORIGIN", style: .headline)])
        badge.alignment = .center
        badge.spacing = 6
        heading.addArrangedSubview(badge)
        let title = label(panelText("Sign in"), style: .largeTitle, color: .label)
        title.accessibilityTraits = .header
        heading.addArrangedSubview(title)
        heading.addArrangedSubview(label(panelText("Use your Stremio account"), style: .subheadline))

        configure(email, title: "Email")
        email.textContentType = .username
        email.keyboardType = .emailAddress
        email.returnKeyType = .next
        email.clearButtonMode = .whileEditing
        configure(password, title: "Password")
        password.textContentType = .password
        password.isSecureTextEntry = true
        password.returnKeyType = .go

        for error in errors {
            error.textColor = .systemRed
            error.font = .preferredFont(forTextStyle: .footnote)
            error.adjustsFontForContentSizeCategory = true
            error.numberOfLines = 0
            error.isHidden = true
        }
        let fields: [UIView] = [email, errors[0], password, errors[1]]
        fields.forEach(form.addArrangedSubview)
        var configuration = UIButton.Configuration.filled()
        configuration.title = panelText("Continue")
        configuration.image = UIImage(systemName: "chevron.forward")
        configuration.imagePlacement = .trailing
        configuration.imagePadding = 8
        configuration.cornerStyle = .large
        continueButton.configuration = configuration
        continueButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        continueButton.addAction(UIAction { [weak self] _ in self?.submit() }, for: .touchUpInside)
        configure(reset, title: "Forgot password?") { [weak self] in
            guard let self else { return }
            sb_login_native_edit(0, self.normalizedEmail)
            sb_login_native_link(1)
            self.refresh()
            if self.currentError.isEmpty { self.view.endEditing(true) }
        }
        form.addArrangedSubview(continueButton)
        form.addArrangedSubview(errors[2])
        form.addArrangedSubview(reset)
        configure(register, title: "Create account") { sb_login_native_link(0) }
        configure(skip, title: "Not now") { sb_login_native_skip() }
        links.distribution = .fillEqually
        links.addArrangedSubview(register)
        links.addArrangedSubview(skip)
        form.addArrangedSubview(links)
        columns.addArrangedSubview(heading)
        columns.addArrangedSubview(form)

        scroll.translatesAutoresizingMaskIntoConstraints = false
        columns.translatesAutoresizingMaskIntoConstraints = false
        notice.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        scroll.addSubview(columns)
        view.addSubview(notice)
        let safe = view.safeAreaLayoutGuide
        let content = scroll.contentLayoutGuide
        let frame = scroll.frameLayoutGuide
        let columnWidth = columns.widthAnchor.constraint(equalTo: frame.widthAnchor, constant: -40)
        columnWidth.priority = .defaultHigh
        let minimumHeight = content.heightAnchor.constraint(greaterThanOrEqualTo: frame.heightAnchor)
        let centerVertically = columns.centerYAnchor.constraint(equalTo: content.centerYAnchor)
        centerVertically.priority = .defaultHigh
        let fixedHeight = content.heightAnchor.constraint(equalTo: frame.heightAnchor)
        fixedHeight.priority = .defaultLow
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: safe.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            content.widthAnchor.constraint(equalTo: frame.widthAnchor), minimumHeight, fixedHeight,
            columns.topAnchor.constraint(greaterThanOrEqualTo: content.topAnchor, constant: 24),
            columns.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor, constant: -24),
            columns.centerXAnchor.constraint(equalTo: content.centerXAnchor), centerVertically,
            columns.widthAnchor.constraint(lessThanOrEqualToConstant: 780), columnWidth,
            notice.bottomAnchor.constraint(equalTo: scroll.bottomAnchor, constant: -8),
            notice.centerXAnchor.constraint(equalTo: scroll.centerXAnchor),
            notice.widthAnchor.constraint(equalTo: columns.widthAnchor, multiplier: 0.85),
            notice.heightAnchor.constraint(greaterThanOrEqualToConstant: 38)
        ])
        let dismiss = UITapGestureRecognizer(target: self, action: #selector(didTapBackground))
        dismiss.cancelsTouchesInView = false
        dismiss.delegate = self
        scroll.addGestureRecognizer(dismiss)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let wide = view.bounds.width >= 730 && !traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        let axis: NSLayoutConstraint.Axis = wide ? .horizontal : .vertical
        if columns.axis != axis {
            columns.axis = axis
            columns.distribution = wide ? .fillEqually : .fill
            columns.alignment = wide ? .center : .fill
        }
        let active = email.isFirstResponder ? email : password.isFirstResponder ? password : nil
        if let active, keyboardVisible {
            let box = active.convert(active.bounds.insetBy(dx: 0, dy: -12), to: scroll)
            scroll.scrollRectToVisible(box, animated: false)
        }
    }

    func refresh() {
        loadViewIfNeeded()
        notice.update()
        let model = sb_login_native_state()
        if firstRefresh {
            firstRefresh = false
            email.text = panelString(model.email)
        }
        let isBusy = model.busy != 0
        if busy != isBusy {
            busy = isBusy
            continueButton.configuration?.title = panelText(busy ? "Signing in…" : "Continue")
            continueButton.configuration?.showsActivityIndicator = busy
            let controls: [UIControl] = [email, password, continueButton, reset, register, skip]
            for control in controls { control.isEnabled = !busy }
        }
        let error = panelString(model.error)
        if error != currentError || model.error_field != currentErrorField {
            currentError = error
            currentErrorField = model.error_field
            for (index, label) in errors.enumerated() {
                label.text = index == Int(model.error_field) ? error : nil
                label.isHidden = label.text?.isEmpty ?? true
            }
            if !error.isEmpty { UIAccessibility.post(notification: .announcement, argument: error) }
        }
    }

    func pause(reset: Bool) {
        viewIfLoaded?.endEditing(true)
        if reset {
            password.text = nil
            firstRefresh = true
        }
    }

    func resign() -> Bool { view.endEditing(true) }

    private var normalizedEmail: String {
        (email.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func submit() {
        guard !busy else { return }
        sb_login_native_submit(normalizedEmail, password.text ?? "")
        refresh()
        if busy { view.endEditing(true) }
    }

    private func label(_ text: String, style: UIFont.TextStyle, color: UIColor = .secondaryLabel) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = color
        label.font = .preferredFont(forTextStyle: style)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        return label
    }

    private func configure(_ field: UITextField, title: String) {
        field.borderStyle = .roundedRect
        field.placeholder = panelText(title)
        field.accessibilityLabel = field.placeholder
        field.font = .preferredFont(forTextStyle: .body)
        field.adjustsFontForContentSizeCategory = true
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        field.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        field.delegate = self
        field.addTarget(self, action: #selector(edit(_:)), for: .editingChanged)
    }

    private func configure(_ button: UIButton, title: String, action: @escaping () -> Void) {
        button.setTitle(panelText(title), for: .normal)
        button.titleLabel?.font = .preferredFont(forTextStyle: .subheadline)
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        button.titleLabel?.numberOfLines = 0
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
    }

    @objc private func edit(_ field: UITextField) {
        sb_login_native_edit(field === email ? 0 : 1, normalizedEmail)
        refresh()
    }

    @objc private func didTapBackground() { view.endEditing(true) }

    func textFieldDidBeginEditing(_ textField: UITextField) {
        keyboardVisible = true
        links.isHidden = true
        sb_panel_activity()
        view.setNeedsLayout()
    }

    func textFieldDidEndEditing(_ textField: UITextField) {
        keyboardVisible = email.isFirstResponder || password.isFirstResponder
        links.isHidden = keyboardVisible
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if textField === email { password.becomeFirstResponder() }
        else { submit() }
        return false
    }

    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString text: String) -> Bool {
        let current = textField.text ?? ""
        guard let selection = Range(range, in: current) else { return false }
        return current.replacingCharacters(in: selection, with: text).utf8.count < 128
    }
}

extension LoginViewController: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var touched = touch.view
        while let view = touched {
            if view is UIControl { return false }
            touched = view.superview
        }
        return true
    }
}

@_cdecl("sb_native_login_create")
@MainActor
func makeLogin() -> UnsafeMutableRawPointer { Unmanaged.passRetained(LoginViewController()).toOpaque() }

@_cdecl("sb_native_login_update")
@MainActor
func updateLogin(_ address: UnsafeMutableRawPointer) {
    Unmanaged<LoginViewController>.fromOpaque(address).takeUnretainedValue().refresh()
}

@_cdecl("sb_native_login_pause")
@MainActor
func pauseLogin(_ address: UnsafeMutableRawPointer, _ reset: Int32) {
    Unmanaged<LoginViewController>.fromOpaque(address).takeUnretainedValue().pause(reset: reset != 0)
}

@_cdecl("sb_native_login_resign")
@MainActor
func resignLogin(_ address: UnsafeMutableRawPointer) -> Int32 {
    Unmanaged<LoginViewController>.fromOpaque(address).takeUnretainedValue().resign() ? 1 : 0
}
