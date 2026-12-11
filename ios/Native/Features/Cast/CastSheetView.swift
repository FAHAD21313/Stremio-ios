import CoreText
import SwiftUI
import UIKit

@MainActor
final class CastSheetModel: ObservableObject {
    struct Discovery: Equatable {
        var mode = -1
        var code = ""
        var scanning = false
        var wrong = 0
        var locked = false
        var sent = false
        var rows: [PanelRow] = []
    }

    struct Remote: Equatable {
        var active = false
        var receiver = ""
        var title = ""
        var artwork = ""
        var logo = ""
        var description = ""
        var channel = ""
        var stream = ""
        var peers = ""
        var syncStatus = ""
        var generation: UInt32 = 0
        var position: Double = 0
        var duration: Double = 0
        var page = 0
        var idle = true
        var playing = false
        var loading = false
        var error = false
        var live = false
        var channels = 0
        var tracks = false
        var delay = 0
        var canSync = false
        var syncing = false
        var previews = -1
        var rows: [PanelRow] = []
    }

    @Published private(set) var discovery = Discovery()
    @Published private(set) var remote = Remote()
    let isRemote: Bool
    let artwork = PosterArtwork()
    private let session = sb_native_sheet_session()

    init(isRemote: Bool) { self.isRemote = isRemote }

    func refresh() {
        guard isCurrent else { return }
        let rows = PanelSnapshot()
        let context = Unmanaged.passUnretained(rows).toOpaque()
        if isRemote {
            let state = sb_cast_remote_state(session)
            sb_cast_remote_rows(session, PanelSnapshot.emit, context)
            let next = Remote(active: state.active != 0, receiver: panelString(state.name), title: panelString(state.title),
                              artwork: panelString(state.artwork), logo: panelString(state.logo),
                              description: panelString(state.description), channel: panelString(state.channel),
                              stream: panelString(state.stream), peers: panelString(state.peers), syncStatus: panelString(state.sync_status),
                              generation: state.generation, position: state.position.rounded(.down), duration: state.duration,
                              page: Int(state.page), idle: state.idle != 0, playing: state.playing != 0, loading: state.loading != 0,
                              error: state.error != 0, live: state.live != 0, channels: Int(state.channels), tracks: state.tracks != 0,
                              delay: Int(state.delay), canSync: state.can_sync != 0, syncing: state.syncing != 0,
                              previews: Int(state.previews), rows: rows.sections.flatMap(\.rows))
            if remote != next { remote = next }
        } else {
            var code = [CChar](repeating: 0, count: 24)
            let capacity = code.count
            let state = sb_cast_discovery_state(session, &code, capacity)
            if state.mode < 0 { sb_cast_discovery_rows(session, PanelSnapshot.emit, context) }
            let next = Discovery(mode: Int(state.mode), code: String(cString: code), scanning: state.scanning != 0,
                                 wrong: Int(state.wrong), locked: state.locked != 0, sent: state.sent != 0,
                                 rows: rows.sections.flatMap(\.rows))
            if discovery.wrong != next.wrong && next.wrong > 0 { UINotificationFeedbackGenerator().notificationOccurred(.error) }
            if discovery != next { discovery = next }
        }
    }

    private var isCurrent: Bool {
        sb_native_sheet_session() == session && sb_native_sheet_kind() == (isRemote ? SB_SHEET_CAST_REMOTE : SB_SHEET_CAST_DISCOVERY)
    }

    func action(_ action: Int, _ argument: Int32 = 0) {
        guard isCurrent else { return }
        sb_cast_sheet_action(session, Int32(action), argument)
        refresh()
    }

    func seek(_ position: Double, generation: UInt32) {
        sb_cast_remote_seek(session, generation, position)
        refresh()
    }

    func track(_ id: String, generation: UInt32) {
        sb_cast_remote_track(session, generation, id)
        refresh()
    }

    func style(_ key: String, value: String) {
        guard let index = Int32(value) else { return }
        sb_cast_remote_style(session, key, index)
        refresh()
    }

    func close() {
        if isCurrent { sb_native_sheet_close() }
    }
}

@MainActor
private struct CastSheetView: View {
    @ObservedObject var model: CastSheetModel
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulls: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            let wide = sizeClass == .regular
            let unit = ReferenceAppearance.pointsPerUnit(width: proxy.size.width)
            let height = panelHeight(unit: unit, room: proxy.size.height)
            ZStack(alignment: wide ? .center : .bottom) {
                Color.black.opacity(0.51).ignoresSafeArea()
                    .opacity(1 - min(0.8, pulls / max(1, height)))
                    .onTapGesture { model.close() }.accessibilityHidden(true)
                VStack(spacing: 0) {
                    if !wide {
                        Capsule().fill(.white.opacity(0.27))
                            .frame(width: 60 * unit, height: 3)
                            .padding(.top, 7)
                            .accessibilityHidden(true)
                    }
                    if model.isRemote {
                        if model.remote.page == 0 {
                            receiverHeader(unit: unit)
                        } else {
                            Color.clear.frame(height: 9).accessibilityHidden(true)
                        }
                        CastRemoteView(model: model, unit: unit)
                    } else {
                        discoveryHeader(unit: unit)
                        CastDiscoveryView(model: model, unit: unit)
                    }
                }
                .frame(width: max(1, min(880 * unit, proxy.size.width - 16)), height: height)
                .background { ReferenceSheetBackground(radius: 44 * unit) }
                .clipShape(RoundedRectangle(cornerRadius: 44 * unit, style: .continuous))
                .padding(.bottom, wide ? 0 : 7)
                .offset(y: pulls)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: height)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .environment(\.colorScheme, .dark)
        .environment(\.layoutDirection, i18n_rtl() != 0 ? .rightToLeft : .leftToRight)
        .accessibilityAction(.escape) { model.close() }
        .accessibilityAction(named: Text(panelText("Close"))) { model.close() }
        .task {
            while !Task.isCancelled {
                model.refresh()
                try? await Task.sleep(nanoseconds: 300_000_000)
            }
        }
    }

    private func panelHeight(unit: CGFloat, room: CGFloat) -> CGFloat {
        let state = model.discovery
        let desired: CGFloat
        if model.isRemote {
            desired = model.remote.page == 0 && model.remote.idle ? 622 * unit : min(690, room * 0.88)
        } else if state.mode < 0 {
            desired = (236 + max(180, CGFloat(state.rows.count) * 102)) * unit
        } else if state.mode == SB_CAST_PAD_HEX {
            desired = 960 * unit
        } else {
            let referenceHeight: CGFloat = state.mode == SB_CAST_PAD_CODE ? 860 : 970
            desired = referenceHeight * unit
        }
        return max(1, min(room - 16, desired))
    }

    private func discoveryHeader(unit: CGFloat) -> some View {
        HStack {
            Text(panelText("Cast to TV"))
                .font(castFont(34 * unit, weight: 800, textStyle: .title2))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if model.discovery.mode < 0 {
                Button { model.action(SB_CAST_REFRESH) } label: {
                    CastScanIndicator(scanning: model.discovery.scanning, unit: unit)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(panelText("Refresh"))
                .disabled(model.discovery.scanning)
            }
        }
        .frame(minHeight: max(44, 80 * unit))
        .padding(.horizontal, 22 * unit)
        .padding(.top, 6)
        .contentShape(Rectangle())
        .simultaneousGesture(pull)
    }

    private func receiverHeader(unit: CGFloat) -> some View {
        let accent = Color(uiColor: NativeStyle.color(sb_panel_accent()))
        return HStack {
            HStack(spacing: 8) {
                castIcon("ph_cast_on", fallback: "airplay.video", size: 32 * unit)
                    .foregroundStyle(accent)
                Text(model.remote.receiver)
                    .font(castFont(23 * unit, weight: 700, textStyle: .headline))
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(accent.opacity(0.18), in: Capsule())
            Spacer()
            Button(panelText("Disconnect")) { model.action(SB_CAST_DISCONNECT) }
                .font(castFont(22 * unit, weight: 700, textStyle: .subheadline))
                .foregroundStyle(.white.opacity(0.7))
                .frame(minHeight: 44)
                .buttonStyle(.plain)
        }
        .padding(.horizontal, 22 * unit)
        .contentShape(Rectangle())
        .simultaneousGesture(pull)
    }

    private var pull: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                if value.translation.height > abs(value.translation.width) { pulls = value.translation.height }
            }
            .onEnded { value in
                if pulls > 80 || (pulls > 24 && value.predictedEndTranslation.height > 150) {
                    model.close()
                } else {
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { pulls = 0 }
                }
            }
    }
}

@MainActor
private struct CastScanIndicator: View {
    let scanning: Bool
    let unit: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().fill(.white.opacity(0.063)).frame(width: 60 * unit, height: 60 * unit)
                .overlay {
                    if scanning && !reduceMotion { CastScanSymbol(size: 32 * unit) }
                    else { castIcon("st_sync", fallback: "arrow.clockwise", size: 32 * unit) }
                }
        }
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
    }
}

@MainActor
private struct CastScanSymbol: View {
    let size: CGFloat
    @State private var spinning = false

    var body: some View {
        castIcon("st_sync", fallback: "arrow.clockwise", size: size)
            .rotationEffect(.degrees(spinning ? 360 : 0))
            .animation(.linear(duration: 1.2).repeatForever(autoreverses: false), value: spinning)
            .onAppear { spinning = true }
    }
}

@MainActor
func castFont(_ size: CGFloat, weight: Int, textStyle: UIFont.TextStyle) -> Font {
    let font = ReferenceAppearance.font(size, weight: weight, textStyle: textStyle)
    var attributes: [String: Any] = [kCTFontNameAttribute as String: font.fontName]
    if let variation = font.fontDescriptor.object(forKey: .init(rawValue: kCTFontVariationAttribute as String)) {
        attributes[kCTFontVariationAttribute as String] = variation
    }
    let descriptor = CTFontDescriptorCreateWithAttributes(attributes as CFDictionary)
    return Font(CTFontCreateWithFontDescriptor(descriptor, font.pointSize, nil))
}

@MainActor
func castIcon(_ name: String, fallback: String, size: CGFloat) -> some View {
    Group {
        if let image = ReferenceAppearance.icon(name, size: size) { Image(uiImage: image).renderingMode(.template) }
        else { Image(systemName: fallback).font(.system(size: size * 0.78)) }
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
}

@MainActor @_cdecl("sb_native_cast_create")
func createCastSheet() -> UnsafeMutableRawPointer {
    let model = CastSheetModel(isRemote: sb_native_sheet_kind() == SB_SHEET_CAST_REMOTE)
    model.refresh()
    let controller = UIHostingController(rootView: CastSheetView(model: model))
    controller.view.backgroundColor = .clear
    controller.view.accessibilityViewIsModal = true
    return Unmanaged.passRetained(controller).toOpaque()
}
