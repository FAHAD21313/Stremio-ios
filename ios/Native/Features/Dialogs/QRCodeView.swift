import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

private enum QRRenderer {
    static let queue = DispatchQueue(label: "app.stremioorigin.qrcode", qos: .utility)
    static let context = CIContext(options: [.cacheIntermediates: false])
}

@MainActor
struct NativeQRCode: View {
    let value: String
    let size: CGFloat
    @State private var rendered: UIImage?
    @State private var unavailable = false
    @State private var request = UUID()

    var body: some View {
        Group {
            if value.isEmpty || unavailable {
                Text(panelText("No internet connection"))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color(uiColor: ReferenceAppearance.page))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
                    .padding(6)
            } else if let rendered {
                Image(uiImage: rendered).interpolation(.none).resizable().scaledToFit()
                    .padding(size / 9)
                    .accessibilityLabel(panelText("QR code"))
            } else {
                ProgressView().tint(.black)
            }
        }
        .frame(width: size, height: size)
        .background(Color.white, in: RoundedRectangle(cornerRadius: size * 18 / 280))
        .onAppear { load() }
        .onChange(of: value) { _ in load() }
        .onDisappear { request = UUID() }
    }

    private func load() {
        let task = UUID()
        request = task
        rendered = nil
        unavailable = false
        guard !value.isEmpty else { return }
        let input = Data(value.utf8)
        QRRenderer.queue.async {
            let filter = CIFilter.qrCodeGenerator()
            filter.message = input
            let image = filter.outputImage.flatMap { QRRenderer.context.createCGImage($0, from: $0.extent) }
            DispatchQueue.main.async {
                guard request == task else { return }
                rendered = image.map { UIImage(cgImage: $0) }
                unavailable = rendered == nil
            }
        }
    }
}

private struct QRCardHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

@MainActor
private struct QRCodeCard: View {
    private struct StateValue: Equatable {
        let title: String
        let message: String
        let url: String
        let shown: String
        let badge: String
        let badgeColor: UInt32
        let code: Bool
        let done: Bool
        let closing: Bool

        init(_ value: SBNativeQR) {
            title = panelString(value.title)
            message = panelString(value.message)
            url = panelString(value.url)
            shown = panelString(value.shown)
            badge = panelString(value.badge)
            badgeColor = value.badge_color
            code = value.code != 0
            done = value.done != 0
            closing = value.closing != 0
        }
    }

    private let session: UInt32
    @State private var state: StateValue
    @State private var appeared = false
    @State private var contentHeight: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init() {
        let start = sb_native_qr_state()
        session = start.session
        _state = State(initialValue: StateValue(start))
    }

    var body: some View {
        GeometryReader { proxy in
            let unit = ReferenceAppearance.pointsPerUnit(width: proxy.size.width)
            let width = max(1, min(proxy.size.width - 20, 776 * unit))
            let referenceHeight: CGFloat = state.done ? 280 : 690
            let measured = contentHeight > 0 ? contentHeight : referenceHeight * unit
            let height = max(1, min(proxy.size.height - 24, measured))
            let visible = appeared && !state.closing
            ZStack {
                Color.black.opacity(0.56).ignoresSafeArea().onTapGesture { close() }.accessibilityHidden(true)
                ScrollView {
                    cardContent(unit: unit, width: width)
                        .background {
                            GeometryReader { content in
                                Color.clear.preference(key: QRCardHeight.self, value: content.size.height)
                            }
                        }
                }
                .frame(width: width, height: height)
                .background { ReferenceSheetBackground(radius: 32 * unit) }
                .clipShape(RoundedRectangle(cornerRadius: 32 * unit, style: .continuous))
                .shadow(color: .black.opacity(0.28), radius: 26 * unit, y: 18 * unit)
                .scaleEffect(reduceMotion || visible ? 1 : 0.97)
                .offset(y: visible || reduceMotion ? 0 : 18 * unit)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .opacity(visible ? 1 : 0)
            .animation(reduceMotion ? nil : .easeOut(duration: visible ? 0.30 : 0.18), value: visible)
            .onPreferenceChange(QRCardHeight.self) { value in
                if abs(contentHeight - value) > 0.5 { contentHeight = value }
            }
        }
        .environment(\.colorScheme, .dark)
        .environment(\.layoutDirection, i18n_rtl() != 0 ? .rightToLeft : .leftToRight)
        .accessibilityAction(.escape) { close() }
        .accessibilityAction(named: Text(panelText("Close"))) { close() }
        .onAppear { appeared = true }
        .task {
            while !Task.isCancelled {
                let value = sb_native_qr_state()
                guard value.active != 0, value.session == session else { return }
                let next = StateValue(value)
                if state != next { state = next }
                try? await Task.sleep(nanoseconds: 80_000_000)
            }
        }
    }

    private func cardContent(unit: CGFloat, width: CGFloat) -> some View {
        let color = state.badgeColor == 0 ? sb_panel_accent() : state.badgeColor
        let tint = Color(uiColor: NativeStyle.color(color))
        return VStack(spacing: 0) {
            if state.done {
                glyph("check", fallback: "checkmark", size: 56 * unit)
                    .frame(width: 96 * unit, height: 96 * unit)
                    .background(tint, in: Circle())
                    .padding(.bottom, 22 * unit)
            } else if state.code, !state.badge.isEmpty {
                glyph(state.badge, fallback: "link", size: 46 * unit)
                    .frame(width: 76 * unit, height: 76 * unit)
                    .background(tint, in: RoundedRectangle(cornerRadius: 17 * unit))
                    .padding(.bottom, 26 * unit)
            }
            title(unit: unit)
            if !state.message.isEmpty {
                Text(state.message)
                    .font(ReferenceAppearance.swiftFont(24 * unit, weight: 500, textStyle: .body))
                    .foregroundStyle(.white.opacity(state.code && !state.done ? 0.78 : 0.84))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10 * unit)
            }
            if !state.done {
                NativeQRCode(value: state.url, size: max(1, min(280 * unit, width - 96 * unit)))
                    .padding(.top, 27 * unit)
                if !state.code && !state.shown.isEmpty, let link = URL(string: state.url) {
                    Link(state.shown, destination: link)
                        .font(ReferenceAppearance.swiftFont(23 * unit, weight: 500, textStyle: .footnote))
                        .foregroundStyle(.white.opacity(0.75))
                        .padding(.top, 18 * unit)
                }
                closeButton(unit: unit).padding(.top, 12 * unit)
            }
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(.white)
        .padding(.horizontal, 48 * unit)
        .padding(.top, 48 * unit)
        .padding(.bottom, 42 * unit)
        .frame(maxWidth: .infinity)
    }

    private func title(unit: CGFloat) -> some View {
        let code = state.code && !state.done
        let size: CGFloat = code ? 64 : 38
        let tracking: CGFloat = code ? 6 : -0.4
        return Text(state.title)
            .font(ReferenceAppearance.swiftFont(size * unit, weight: code ? 800 : 700, textStyle: .title2))
            .tracking(tracking * unit)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .environment(\.layoutDirection, code ? .leftToRight : i18n_rtl() != 0 ? .rightToLeft : .leftToRight)
    }

    private func closeButton(unit: CGFloat) -> some View {
        Button { close() } label: {
            HStack(spacing: 6 * unit) {
                glyph("ph_x", fallback: "xmark", size: 22 * unit)
                Text(panelText("Close"))
                    .font(ReferenceAppearance.swiftFont(22 * unit, weight: 700, textStyle: .footnote))
            }
            .foregroundStyle(.white.opacity(0.82))
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func glyph(_ name: String, fallback: String, size: CGFloat) -> some View {
        Group {
            if let image = ReferenceAppearance.icon(name, size: size) { Image(uiImage: image).renderingMode(.template) }
            else { Image(systemName: fallback).font(.system(size: size * 0.8)) }
        }
        .foregroundStyle(.white)
        .accessibilityHidden(true)
    }

    private func close() { sb_native_qr_close(session) }
}

@MainActor @_cdecl("sb_native_qr_create")
func createNativeQR() -> UnsafeMutableRawPointer {
    let controller = UIHostingController(rootView: QRCodeCard())
    controller.view.backgroundColor = .clear
    controller.view.accessibilityViewIsModal = true
    return Unmanaged.passRetained(controller).toOpaque()
}
