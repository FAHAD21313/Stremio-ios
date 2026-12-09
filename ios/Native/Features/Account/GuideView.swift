import SwiftUI
import UIKit

@MainActor
private final class GuideModel: ObservableObject {
    struct Page: Equatable {
        var title = ""
        var eyebrow = ""
        var lead = ""
        var artwork = ""
        var logo = ""
        var speed = ""
        var support = ""
        var supportURL = ""
        var index = 0
        var total = 0
        var category = 0
        var best = false
        var checking = false
        var version = false
        var code = 0
        var rows: [PanelRow] = []
    }

    @Published private(set) var page = Page()
    let artwork = PosterArtwork()

    func refresh() {
        let snapshot = PanelSnapshot()
        let state = sb_guide_snapshot(PanelSnapshot.emit, Unmanaged.passUnretained(snapshot).toOpaque())
        guard state.active != 0 else { return }
        let next = Page(title: panelString(state.title), eyebrow: panelString(state.eyebrow), lead: panelString(state.lead),
                        artwork: panelString(state.artwork), logo: panelString(state.logo), speed: panelString(state.speed),
                        support: panelString(state.support), supportURL: panelString(state.support_url), index: Int(state.page),
                        total: Int(state.pages), category: Int(state.category), best: state.best != 0, checking: state.checking != 0,
                        version: state.version_card != 0, code: Int(state.code), rows: snapshot.sections.flatMap(\.rows))
        if page != next { page = next }
    }

    func action(_ action: Int, step: Int32 = 0) {
        sb_guide_action(Int32(action), step)
        refresh()
    }
}

@MainActor
private struct GuideView: View {
    @ObservedObject var model: GuideModel
    private var page: GuideModel.Page { model.page }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(page.eyebrow).font(.subheadline).foregroundStyle(.secondary).id("heading")
                        Text(page.title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                        if !page.lead.isEmpty { Text(page.lead).font(.body) }
                        if page.code > 0 { support }
                        else if !page.version { illustration }
                        ForEach(Array(page.rows.enumerated()), id: \.offset) { _, row in
                            if page.version {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(row.title).font(.headline)
                                    if !row.detail.isEmpty { Text(row.detail).foregroundStyle(.secondary) }
                                }
                            } else { point(row) }
                        }
                        if !page.speed.isEmpty { Text(page.speed).font(.footnote).foregroundStyle(.secondary) }
                    }
                    .padding(20)
                    .frame(maxWidth: 700, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
                .onChange(of: page.index) { _ in scroll.scrollTo("heading", anchor: .top) }
            }
            Divider()
            HStack(spacing: 10) {
                if page.index > 0 { Button(panelText("Back")) { model.action(SB_GUIDE_PREVIOUS) } }
                else if !page.version { Button(panelText("Skip")) { model.action(SB_GUIDE_SKIP) } }
                Spacer()
                if page.index > 0 { Button(panelText("Skip")) { model.action(SB_GUIDE_SKIP) }.foregroundStyle(.secondary) }
                Button(panelText(page.index + 1 >= page.total ? "Done" : "Continue")) { model.action(SB_GUIDE_NEXT_PAGE) }
                    .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 58)
            .frame(maxWidth: 700)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .environment(\.layoutDirection, i18n_rtl() != 0 ? .rightToLeft : .leftToRight)
        .accessibilityAction(.escape) { model.action(SB_GUIDE_SKIP) }
        .task {
            while !Task.isCancelled {
                model.refresh()
                try? await Task.sleep(nanoseconds: 220_000_000)
            }
        }
    }

    private var illustration: some View {
        ZStack(alignment: .bottomLeading) {
            NativeThumbnail(url: page.artwork, artwork: model.artwork, width: 700, height: 150, fill: true)
            LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .top, endPoint: .bottom)
            HStack(alignment: .bottom) {
                NativeThumbnail(url: page.logo, artwork: model.artwork, width: 154, height: 46, fill: false)
                Spacer()
                Image(systemName: symbol).font(.title2.weight(.semibold)).foregroundStyle(.white)
            }
            .padding(12)
        }
        .frame(height: 150)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .accessibilityHidden(true)
    }

    private var symbol: String {
        switch page.category {
        case 0: return "rectangle.split.3x1"
        case 1: return "hand.tap"
        case 2: return "play.circle"
        case 3: return "captions.bubble"
        case 4: return "bolt.horizontal"
        case 5: return "keyboard"
        case 6: return "qrcode"
        case 7: return "heart"
        default: return "slider.horizontal.3"
        }
    }

    private var support: some View {
        VStack(spacing: 12) {
            if !page.support.isEmpty { Text(page.support).font(.subheadline).foregroundStyle(.secondary) }
            NativeQRCode(value: page.supportURL, size: 136)
            HStack {
                Button(panelText("Support")) { model.action(SB_GUIDE_SUPPORT) }
                Button(panelText("Star on GitHub")) { model.action(SB_GUIDE_GITHUB) }
                Button { model.action(SB_GUIDE_STEP, step: -1) } label: {
                    Image(systemName: "arrow.left.arrow.right").frame(minWidth: 36, minHeight: 36)
                }
                .accessibilityLabel(panelText("Switch"))
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private func point(_ row: PanelRow) -> some View {
        let active = row.has(Int32(SB_PANEL_SELECTED))
        let best = row.has(Int32(SB_PANEL_ACTION_ID))
        return Button { model.action(SB_GUIDE_STEP, step: row.argument) } label: {
            HStack {
                Image(systemName: active ? "circle.fill" : "circle").font(.caption)
                Text(row.title).multilineTextAlignment(.leading)
                Spacer(minLength: 6)
                if best {
                    if page.checking { ProgressView() }
                    else { Image(systemName: page.best ? "checkmark.circle.fill" : "bolt.circle") }
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 46)
            .foregroundStyle(active ? Color.accentColor : Color.primary)
            .background(active ? Color.accentColor.opacity(0.14) : Color.clear, in: RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

@MainActor @_cdecl("sb_native_guide_create")
func createNativeGuide() -> UnsafeMutableRawPointer {
    let model = GuideModel()
    model.refresh()
    let controller = UIHostingController(rootView: GuideView(model: model))
    controller.view.backgroundColor = .systemGroupedBackground
    controller.view.accessibilityViewIsModal = true
    return Unmanaged.passRetained(controller).toOpaque()
}
