import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

struct NativeQRCode: View {
    let value: String
    let size: CGFloat
    @State private var rendered: UIImage?
    @State private var request = UUID()

    var body: some View {
        Group {
            if value.isEmpty {
                Text(panelText("No internet connection")).multilineTextAlignment(.center)
            } else if let rendered {
                Image(uiImage: rendered).interpolation(.none).resizable().scaledToFit()
                    .padding(10).background(Color.white, in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityLabel(panelText("QR code"))
            } else {
                ProgressView()
            }
        }
        .frame(width: size, height: size)
        .onAppear { load() }
        .onChange(of: value) { _ in load() }
        .onDisappear { request = UUID() }
    }

    private func load() {
        let task = UUID()
        request = task
        rendered = nil
        guard !value.isEmpty else { return }
        let input = Data(value.utf8)
        DispatchQueue.global(qos: .utility).async {
            let filter = CIFilter.qrCodeGenerator()
            filter.message = input
            let image = filter.outputImage.flatMap { CIContext().createCGImage($0, from: $0.extent) }
            DispatchQueue.main.async {
                if request == task { rendered = image.map { UIImage(cgImage: $0) } }
            }
        }
    }
}

@MainActor
private struct QRCodeCard: View {
    private let session = sb_native_qr_state().session
    @State private var title = ""
    @State private var message = ""
    @State private var url = ""
    @State private var shown = ""
    @State private var code = false
    @State private var done = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.56).ignoresSafeArea().onTapGesture { close() }.accessibilityHidden(true)
            ScrollView {
                VStack(spacing: 14) {
                    if done { Image(systemName: "checkmark.circle.fill").font(.system(size: 48)).foregroundStyle(.green) }
                    Text(title).font(code ? .largeTitle.monospaced().bold() : .title2.bold()).textSelection(.enabled)
                        .accessibilityAddTraits(.isHeader)
                    if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
                    if !done {
                        NativeQRCode(value: url, size: 190)
                        if !code && !shown.isEmpty, let link = URL(string: url) {
                            Link(shown, destination: link).font(.footnote)
                        }
                    }
                    Button(panelText("Close")) { close() }.buttonStyle(.bordered)
                }
                .multilineTextAlignment(.center)
                .padding(20)
                .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: 440, maxHeight: done ? 260 : 468)
            .background(Color(uiColor: .systemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
            .padding(18)
        }
        .environment(\.colorScheme, .dark)
        .environment(\.layoutDirection, i18n_rtl() != 0 ? .rightToLeft : .leftToRight)
        .accessibilityAction(.escape) { close() }
        .task {
            while !Task.isCancelled {
                let state = sb_native_qr_state()
                guard state.active != 0, state.session == session else { return }
                title = panelString(state.title)
                message = panelString(state.message)
                url = panelString(state.url)
                shown = panelString(state.shown)
                code = state.code != 0
                done = state.done != 0
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
        }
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
