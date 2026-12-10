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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var page: GuideModel.Page { model.page }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let unit = ReferenceAppearance.pointsPerUnit(width: width)
            let wide = width >= 700 && width > proxy.size.height * 1.15
            VStack(spacing: 0) {
                ScrollViewReader { scroll in
                    ScrollView {
                        if wide {
                            HStack(alignment: .center, spacing: 42 * unit) {
                                copy(unit: unit, embeddedMedia: false).frame(maxWidth: width * 0.42, alignment: .leading)
                                media(unit: unit, width: min(width * 0.49, 960 * unit))
                            }
                            .frame(minHeight: max(0, proxy.size.height - 110))
                            .padding(.horizontal, 22)
                        } else {
                            copy(unit: unit, embeddedMedia: true)
                                .frame(maxWidth: 620, alignment: .leading)
                                .padding(18)
                        }
                    }
                    .onChange(of: page.index) { _ in scroll.scrollTo("heading", anchor: .top) }
                }
                navigation(unit: unit)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                Color(uiColor: ReferenceAppearance.page)
                RadialGradient(colors: [Color(uiColor: NativeStyle.color(0x6841da)).opacity(0.28), .clear],
                               center: UnitPoint(x: 0.72, y: 0.25), startRadius: 0, endRadius: 420)
            }
            .ignoresSafeArea()
        }
        .tint(Color(uiColor: NativeStyle.color(sb_library_accent())))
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

    private func copy(unit: CGFloat, embeddedMedia: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14 * unit) {
            if !page.eyebrow.isEmpty {
                Text(page.eyebrow)
                    .font(Font(ReferenceAppearance.font(26 * unit, weight: 800, textStyle: .subheadline)))
                    .foregroundStyle(Color.accentColor).id("heading")
            }
            Text(page.title)
                .font(Font(ReferenceAppearance.font((embeddedMedia ? 59 : 70) * unit, weight: 800, textStyle: .largeTitle)))
                .accessibilityAddTraits(.isHeader)
            if !page.lead.isEmpty {
                Text(page.lead).font(Font(ReferenceAppearance.font(30 * unit, weight: 500, textStyle: .body)))
                    .foregroundStyle(.white.opacity(0.88))
            }
            if embeddedMedia { media(unit: unit, width: 560 * unit) }
            VStack(alignment: .leading, spacing: 7 * unit) {
                ForEach(Array(page.rows.enumerated()), id: \.offset) { _, row in
                    if page.version {
                        HStack(alignment: .top, spacing: 14 * unit) {
                            glyph(row.symbol, fallback: "checkmark", size: 36 * unit)
                                .frame(width: 56 * unit).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(row.title).font(Font(ReferenceAppearance.font(28 * unit, weight: 800, textStyle: .headline)))
                                if !row.detail.isEmpty {
                                    Text(row.detail).font(Font(ReferenceAppearance.font(22 * unit, weight: 500, textStyle: .footnote)))
                                        .foregroundStyle(.white.opacity(0.76))
                                }
                            }
                        }
                    } else { point(row, unit: unit) }
                }
            }
            .padding(.top, 12 * unit)
            if !page.speed.isEmpty { Text(page.speed).font(.footnote).foregroundStyle(.secondary) }
        }
        .foregroundStyle(Color(uiColor: ReferenceAppearance.text))
    }

    @ViewBuilder
    private func media(unit: CGFloat, width: CGFloat) -> some View {
        if page.code > 0 {
            support.frame(maxWidth: width)
        } else if !page.version {
            ZStack(alignment: .bottomLeading) {
                NativeThumbnail(url: page.artwork, artwork: model.artwork, width: width, height: width * 9 / 16, fill: true)
                LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .top, endPoint: .bottom)
                HStack(alignment: .bottom) {
                    NativeThumbnail(url: page.logo, artwork: model.artwork, width: width * 0.32, height: 70 * unit, fill: false)
                    Spacer(minLength: 6)
                    if let selected = page.rows.first(where: { $0.has(Int32(SB_PANEL_SELECTED)) }) {
                        glyph(selected.symbol, fallback: symbol, size: 44 * unit)
                            .padding(10 * unit)
                            .background(.black.opacity(0.55), in: Circle())
                    }
                }
                .padding(24 * unit)
            }
            .frame(maxWidth: width)
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 30 * unit))
            .overlay(RoundedRectangle(cornerRadius: 30 * unit).strokeBorder(.white.opacity(0.13), lineWidth: 0.8))
            .accessibilityHidden(true)
        }
    }

    private func navigation(unit: CGFloat) -> some View {
        let selected = page.rows.last?.has(Int32(SB_PANEL_SELECTED)) == true
        let showsCode = page.category == 6
        let autoPlay = page.rows.last?.has(Int32(SB_PANEL_ACTION_ID)) == true && selected && !page.best
        let action = page.code > 0 ? (page.code == 2 ? "Support on Ko-fi" : "Star on GitHub")
            : showsCode ? "Show the code" : autoPlay ? (page.checking ? "Measuring…" : "Turn on")
            : page.index + 1 >= page.total && (selected || page.version) ? "Close" : "Next"
        return VStack(spacing: 10) {
            if page.total > 1 {
                HStack(spacing: 12 * unit) {
                    ForEach(0..<max(0, page.total), id: \.self) { index in
                        Capsule().fill(.white.opacity(page.index == index ? 0.95 : 0.25))
                            .frame(width: (page.index == index ? 43 : 12) * unit, height: 12 * unit)
                    }
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: page.index)
                .accessibilityHidden(true)
            }
            HStack(spacing: 10) {
                if page.index > 0 {
                    Button { model.action(SB_GUIDE_PREVIOUS) } label: {
                        glyph("ph_back", fallback: "chevron.backward", size: 19).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(panelText("Back"))
                }
                Button(panelText("Skip")) { model.action(SB_GUIDE_SKIP) }
                    .foregroundStyle(.white.opacity(0.72))
                Spacer(minLength: 0)
                if page.index + 1 < page.total {
                    Button(panelText("Next page")) { model.action(SB_GUIDE_NEXT_PAGE) }
                }
                Button(panelText(action)) {
                    if page.code > 0 { model.action(page.code == 2 ? SB_GUIDE_SUPPORT : SB_GUIDE_GITHUB) }
                    else { model.action(SB_GUIDE_STEP, step: -1) }
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .frame(minHeight: 54)
        .frame(maxWidth: 960)
    }

    private func glyph(_ name: String, fallback: String, size: CGFloat) -> some View {
        let aliases = ["@red": "ph_gear", "@green": "ph_search", "@ok": "ph_check", "@back": "ph_back"]
        let resolved = aliases[name] ?? name
        return Group {
            if let image = ReferenceAppearance.icon(resolved, size: size, mirrored: resolved == "ph_back") {
                Image(uiImage: image)
            } else {
                Image(systemName: fallback).font(.system(size: size * 0.8, weight: .semibold))
            }
        }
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

    private func point(_ row: PanelRow, unit: CGFloat) -> some View {
        let active = row.has(Int32(SB_PANEL_SELECTED))
        let best = row.has(Int32(SB_PANEL_ACTION_ID))
        return Button { model.action(SB_GUIDE_STEP, step: row.argument) } label: {
            HStack {
                glyph(row.symbol, fallback: active ? "circle.fill" : "circle", size: 30 * unit)
                    .frame(width: 60 * unit, height: 60 * unit)
                    .background(Color.accentColor.opacity(active ? 0.78 : 0.14), in: RoundedRectangle(cornerRadius: 18 * unit))
                    .foregroundStyle(active ? .white : Color.accentColor)
                Text(row.title).multilineTextAlignment(.leading)
                    .font(Font(ReferenceAppearance.font(27 * unit, weight: 700, textStyle: .body)))
                Spacer(minLength: 6)
                if best {
                    if page.checking { ProgressView() }
                    else { Image(systemName: page.best ? "checkmark.circle.fill" : "bolt.circle") }
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 46)
            .foregroundStyle(.white.opacity(active ? 1 : 0.72))
            .background(active ? Color.white.opacity(0.07) : Color.clear, in: RoundedRectangle(cornerRadius: 12))
            .overlay(alignment: .leading) {
                if active { Capsule().fill(Color.accentColor).frame(width: 3, height: 25 * unit) }
            }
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
    controller.view.backgroundColor = ReferenceAppearance.page
    controller.view.accessibilityViewIsModal = true
    return Unmanaged.passRetained(controller).toOpaque()
}
