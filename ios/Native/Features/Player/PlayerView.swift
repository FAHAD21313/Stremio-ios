import AVKit
import SwiftUI
import UIKit

@MainActor
private final class PlayerViewController: UIHostingController<PlayerView> {
    let model: PlayerModel

    init() {
        let model = PlayerModel()
        self.model = model
        super.init(rootView: PlayerView(model: model))
        view.backgroundColor = .clear
    }

    @MainActor required dynamic init?(coder: NSCoder) { fatalError("Programmatic initialization") }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
}

@_cdecl("sb_native_player_create")
@MainActor func sbNativePlayerCreate() -> UnsafeMutableRawPointer {
    Unmanaged.passRetained(PlayerViewController()).toOpaque()
}

@_cdecl("sb_native_player_update")
@MainActor func sbNativePlayerUpdate(_ pointer: UnsafeMutableRawPointer) {
    Unmanaged<PlayerViewController>.fromOpaque(pointer).takeUnretainedValue().model.refresh()
}

@_cdecl("sb_native_player_pause")
@MainActor func sbNativePlayerPause(_ pointer: UnsafeMutableRawPointer) {
    Unmanaged<PlayerViewController>.fromOpaque(pointer).takeUnretainedValue().model.pause()
}

@MainActor
private struct PlayerView: View {
    @ObservedObject var model: PlayerModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var state: PlayerModel.State { model.state }
    private var direction: LayoutDirection { i18n_rtl() != 0 ? .rightToLeft : .leftToRight }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                PlayerGestures(model: model).ignoresSafeArea()
                if state.loading || state.failed || state.external {
                    loadingArtwork(width: geometry.size.width, height: geometry.size.height)
                }
                if state.controls && state.panel == 0 && !state.locked {
                    chrome(in: geometry.size)
                        .transition(.opacity)
                } else if state.showLock {
                    HStack {
                        Spacer()
                        Text(panelText("Hold to unlock")).font(.footnote.weight(.semibold))
                        playerIcon("lock.fill", "Hold to unlock") { model.action(SB_PLAYER_CONTROLS) }
                            .simultaneousGesture(LongPressGesture(minimumDuration: 0.9).onEnded { _ in model.action(SB_PLAYER_UNLOCK) })
                            .accessibilityAction(named: Text(panelText("Unlock"))) { model.action(SB_PLAYER_UNLOCK) }
                    }
                    .padding(14)
                    .frame(maxHeight: .infinity, alignment: .top)
                } else if !state.playing && !state.locked {
                    HStack {
                        playerIcon("chevron.backward", "Back") { model.action(SB_PLAYER_BACK) }
                        Spacer()
                    }
                    .padding(14)
                    .frame(maxHeight: .infinity, alignment: .top)
                }
                if state.panel != 0 && !state.locked {
                    tray(in: geometry.size)
                        .transition(.opacity)
                }
                if let time = model.scrubTime {
                    scrubPreview(time)
                        .frame(maxHeight: .infinity, alignment: .center)
                        .allowsHitTesting(false)
                } else if state.waiting && state.playing && !state.paused {
                    VStack(spacing: 8) {
                        ProgressView()
                        if !state.status.isEmpty { Text(state.status).font(.footnote) }
                    }
                    .padding(14)
                    .background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 14))
                    .allowsHitTesting(false)
                }
                if state.tuning && state.panel == 0 && !state.channel.isEmpty {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(state.channel).font(.subheadline.weight(.semibold))
                            Text(panelText("Tuning in…")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(10).background(.black.opacity(0.78), in: Capsule())
                    .padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .allowsHitTesting(false)
                }
                if state.levelKind != 0 { level }
                if !state.notice.isEmpty {
                    Text(state.notice).font(.callout.weight(.semibold)).multilineTextAlignment(.center)
                        .padding(10).background(.black.opacity(0.85), in: Capsule())
                        .frame(maxHeight: .infinity, alignment: .top)
                        .padding(.top, 55).allowsHitTesting(false)
                }
                if !state.warning.isEmpty && !state.controls {
                    Text(state.warning).font(.caption.weight(.semibold))
                        .padding(8).background(.black.opacity(0.72), in: Capsule())
                        .padding(14)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .allowsHitTesting(false)
                }
                if !state.controls && !state.locked && state.panel == 0 && (state.prompt != 0 || state.credits) {
                    prompts
                        .padding(14)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: state.controls)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: state.panel)
        }
        .foregroundStyle(.white)
        .environment(\.layoutDirection, direction)
        .preferredColorScheme(.dark)
        .accessibilityAction(.escape) { model.action(SB_PLAYER_BACK) }
    }

    private func chrome(in size: CGSize) -> some View {
        let unit = ReferenceAppearance.pointsPerUnit(width: size.width)
        return ZStack {
            VStack(spacing: 5) {
                header(width: size.width, unit: unit)
                Spacer(minLength: 0)
                if state.playing { prompts }
                if state.playing || state.failed { footer(unit: unit, wide: size.width > 640) }
            }
            .padding(.horizontal, max(16, 40 * unit))
            .padding(.vertical, max(8, 22 * unit))
            if state.playing && model.scrubTime == nil {
                transport(unit: unit, availableWidth: size.width)
                    .position(x: size.width / 2, y: size.height / 2 - 20 * unit)
            }
        }
        .background {
            VStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(0.76), .clear], startPoint: .top, endPoint: .bottom)
                Spacer(minLength: 0)
                LinearGradient(colors: [.clear, .black.opacity(0.82)], startPoint: .top, endPoint: .bottom)
            }
            .ignoresSafeArea().allowsHitTesting(false)
        }
    }

    private func header(width: CGFloat, unit: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 6) {
                playerIcon("chevron.backward", "Back") { model.action(SB_PLAYER_BACK) }
                VStack(alignment: .leading, spacing: 4) {
                    Text(state.title).font(Font(ReferenceAppearance.font(36 * unit, weight: 800, textStyle: .headline))).lineLimit(1)
                    HStack(spacing: 5) {
                        if !state.facts.isEmpty { Text(state.facts).font(.caption).lineLimit(1).foregroundStyle(.secondary) }
                        if !state.rating.isEmpty {
                            Text(state.rating).font(.caption2.weight(.bold))
                                .padding(4).overlay(RoundedRectangle(cornerRadius: 4).stroke(.white.opacity(0.5)))
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if state.airplay { PlayerAirPlay().frame(width: 44, height: 44) }
                if state.filmWindow { playerIcon("macwindow.badge.plus", "Open in new window") { model.action(SB_PLAYER_WINDOW) } }
                downloadButton
                playerIcon(state.cast == 3 ? "tv.fill" : "tv", "Cast to TV", reference: state.cast == 3 ? "ph_cast_on" : "ph_cast") { model.action(SB_PLAYER_CAST) }
                if state.playing { playerIcon("lock", "Lock") { model.action(SB_PLAYER_LOCK) } }
            }
            if !state.warning.isEmpty {
                Text(state.warning).font(.caption).padding(6).background(.black.opacity(0.7), in: Capsule()).allowsHitTesting(false)
            }
            if !state.peers.isEmpty { Text(state.peers).font(.caption).allowsHitTesting(false) }
            if !state.external && !state.externalName.isEmpty {
                Text(state.externalName).font(.caption).padding(6)
                    .background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 8)).allowsHitTesting(false)
            }
            if state.downloadInfo { downloadDetails.frame(maxWidth: min(320, width * 0.7)) }
        }
    }

    @ViewBuilder private var downloadButton: some View {
        if state.download == 3 {
            playerIcon("checkmark.circle.fill", "Downloads") { model.action(SB_PLAYER_DOWNLOADS) }
        } else if state.download == 1 || state.download == 2 {
            let symbol = state.downloadState == 2 ? "checkmark.circle" : state.downloadState == 4 ? "pause.circle" : "arrow.down.to.line"
            playerIcon(symbol, "Downloads") { model.action(SB_PLAYER_DOWNLOAD) }
                .overlay {
                    if state.downloadProgress > 0 && state.downloadProgress < 1 {
                        Circle().trim(from: 0, to: CGFloat(state.downloadProgress))
                            .stroke(.tint, lineWidth: 2).rotationEffect(.degrees(-90))
                            .allowsHitTesting(false)
                    }
                }
                .contextMenu {
                    if state.downloadState >= 0 {
                        Button(panelText("Details")) { model.action(SB_PLAYER_DOWNLOAD_INFO) }
                    }
                    Button(panelText("Downloads")) { model.action(SB_PLAYER_DOWNLOADS) }
                }
        }
    }

    private var downloadDetails: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(state.downloadText).font(.caption)
                Spacer(minLength: 0)
                playerIcon("xmark", "Close") { model.action(SB_PLAYER_DOWNLOAD_INFO) }
            }
            ProgressView(value: Double(state.downloadProgress))
            if state.canPauseDownload {
                Button(panelText(state.downloadState == 4 ? "Resume" : "Pause")) { model.action(SB_PLAYER_DOWNLOAD_PAUSE) }
            }
        }
        .padding(10).background(.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 14))
    }

    private func transport(unit: CGFloat, availableWidth: CGFloat) -> some View {
        let center = max(54, 172 * unit)
        let side = max(44, 128 * unit)
        let gap = min(290 * unit, availableWidth * 0.34)
        let spacing = max(12, gap - (center + side) / 2)
        return HStack(spacing: spacing) {
            if state.channels {
                playerIcon("chevron.left", "Previous channel", size: side, reference: "p_next", flipped: true) {
                    model.action(SB_PLAYER_ZAP, -1)
                }
            } else if !state.live {
                playerIcon("gobackward", "Back", value: "\(state.seekStep) s", size: side,
                           reference: "p_rw", centerText: "\(state.seekStep)") {
                    model.action(SB_PLAYER_JUMP, -1)
                }
            }
            playerIcon(state.paused ? "play.fill" : "pause.fill", state.paused ? "Play" : "Pause", size: center,
                       reference: state.paused ? "p_play" : "p_pause") {
                model.action(SB_PLAYER_PLAY)
            }
            if state.channels {
                playerIcon("chevron.right", "Next channel", size: side, reference: "p_next") {
                    model.action(SB_PLAYER_ZAP, 1)
                }
            } else if !state.live {
                playerIcon("goforward", "Forward", value: "\(state.seekStep) s", size: side,
                           reference: "p_ff", centerText: "\(state.seekStep)") {
                    model.action(SB_PLAYER_JUMP, 1)
                }
            }
        }
    }

    private func footer(unit: CGFloat, wide: Bool) -> some View {
        VStack(alignment: .trailing, spacing: 6) {
            if state.playing {
                if state.live {
                    HStack {
                        Capsule().fill(Color(red: 1, green: 0.30, blue: 0.30)).frame(height: 10 * unit)
                        Text(panelText("LIVE")).foregroundStyle(.red)
                            .font(Font(ReferenceAppearance.font(26 * unit, weight: 800, textStyle: .caption1)))
                    }
                } else if state.duration > 0 {
                    PlayerTimeline(model: model, state: state, selection: model.scrubTime, unit: unit)
                }
            }
            if wide {
                HStack {
                    playbackSpecs(unit: unit)
                    Spacer(minLength: 14)
                    footerControls(unit: unit)
                        .fixedSize(horizontal: true, vertical: false)
                        .layoutPriority(1)
                }
            } else {
                playbackSpecs(unit: unit)
                ScrollView(.horizontal, showsIndicators: false) {
                    footerControls(unit: unit)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func playbackSpecs(unit: CGFloat) -> some View {
        Text(state.specs)
            .font(Font(ReferenceAppearance.font(22 * unit, weight: 600, textStyle: .caption1)))
            .foregroundStyle(.white.opacity(0.76)).lineLimit(1)
            .allowsHitTesting(false)
    }

    private func footerControls(unit: CGFloat) -> some View {
        let size = max(44, 78 * unit)
        let width = 96 * unit
        return HStack(spacing: max(5, 12 * unit)) {
            if state.channels { playerIcon("tv", "Channels", size: size, reference: "wn_live", pillWidth: width) { model.action(SB_PLAYER_PANEL, 9) } }
            if state.next { playerIcon("forward.end.fill", "Next episode", size: size, reference: "p_next", pillWidth: width) { model.action(SB_PLAYER_NEXT) } }
            if state.episodes { playerIcon("rectangle.stack", "Episodes", size: size, reference: "p_eps", pillWidth: width) { model.action(SB_PLAYER_PANEL, 1) } }
            if state.playing {
                playerIcon("captions.bubble", "Audio & subtitles", size: size, reference: "p_cc", extra: "p_spk", pillWidth: 128 * unit) {
                    model.action(SB_PLAYER_PANEL, 4)
                }
            }
            if !state.trailer { playerIcon("list.bullet", "Sources", size: size, reference: "p_src", pillWidth: width) { model.action(SB_PLAYER_PANEL, 2) } }
            if state.playing && !state.live {
                Button { model.action(SB_PLAYER_PANEL, 6) } label: {
                    Text("\(state.speed.formatted())×")
                        .font(Font(ReferenceAppearance.font(27 * unit, weight: 700, textStyle: .subheadline)))
                        .padding(.horizontal, 16)
                        .frame(minWidth: size, minHeight: size)
                }
                .buttonStyle(ReferencePlayerControlStyle())
                .accessibilityLabel(panelText("Speed"))
                .accessibilityValue("\(state.speed.formatted())×")
            }
            if state.playing && !state.fitOnly {
                let label = state.aspect == "fill" ? "Fill the screen" : state.aspect == "zoom" ? "Zoom" : "Original"
                playerIcon("aspectratio", "Picture size", value: panelText(label), size: size, reference: "p_asp", pillWidth: width) {
                    model.action(SB_PLAYER_ASPECT)
                }
            }
        }
    }

    @ViewBuilder private var prompts: some View {
        if state.credits || state.prompt != 0 {
            VStack(alignment: .trailing, spacing: 6) {
                if state.credits {
                    HStack(spacing: 6) {
                        playerIcon("hand.thumbsdown", "Not for me") { model.action(SB_PLAYER_MARK, 0) }
                        playerIcon("hand.thumbsup", "Like") { model.action(SB_PLAYER_MARK, 1) }
                        playerIcon("heart", "Love") { model.action(SB_PLAYER_MARK, 2) }
                    }
                }
                if state.prompt != 0 {
                    HStack {
                        if !state.first.isEmpty { prompt(state.first, index: 0, progress: state.second.isEmpty ? state.promptProgress : -1) }
                        if !state.second.isEmpty { prompt(state.second, index: 1, progress: state.promptProgress) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private func prompt(_ title: String, index: Int32, progress: Float) -> some View {
        Button { model.action(SB_PLAYER_PROMPT, index) } label: {
            VStack(spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                if progress >= 0 { ProgressView(value: Double(min(progress, 1))) }
            }
            .padding(.horizontal, 12).frame(minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
    }

    private func loadingArtwork(width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            Color.black
            if !state.backdrop.isEmpty {
                NativeThumbnail(url: state.backdrop, artwork: model.artwork, width: min(1600, width), height: height, fill: true)
                    .opacity(0.42)
            }
            VStack(spacing: 12) {
                if !state.logo.isEmpty {
                    NativeThumbnail(url: state.logo, artwork: model.artwork, width: min(280, width * 0.55), height: 78, fill: false)
                }
                Text(state.title).font(.title2.bold()).lineLimit(2).multilineTextAlignment(.center)
                if state.trailer { Text(panelText("Trailer")).font(.subheadline) }
                if state.playNow && state.previewProgress >= 0 {
                    ProgressView(value: Double(state.previewProgress), total: 100).frame(maxWidth: 240)
                } else if state.loading && !state.failed { ProgressView() }
                if state.external {
                    Text(state.externalName).font(.callout)
                } else if !state.status.isEmpty {
                    Text(state.status).font(.callout).multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 40)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .overlay(alignment: .bottom) {
            if state.retry {
                Button(panelText("Try next stream")) { model.action(SB_PLAYER_RETRY) }.buttonStyle(.borderedProminent).padding(12)
            } else if state.playNow {
                Button(panelText("Play now")) { model.action(SB_PLAYER_PLAY_NOW) }.buttonStyle(.bordered).padding(12)
            }
        }
    }

    private func scrubPreview(_ time: Double) -> some View {
        VStack(spacing: 5) {
            if let image = model.previews[0] {
                HStack(spacing: 4) {
                    previewImage(model.previews[-1], width: 72)
                    previewImage(image, width: 152)
                    previewImage(model.previews[1], width: 72)
                }
                .environment(\.layoutDirection, .leftToRight)
            }
            Text(playerTime(time)).font(.headline.monospacedDigit())
            if (0...99).contains(state.previewProgress) {
                Text(panelCountedText("Previews {n}%", ("n", Int(state.previewProgress))))
                    .font(.caption)
            }
        }
        .padding(10)
        .background(.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder private func previewImage(_ image: CGImage?, width: CGFloat) -> some View {
        if let image {
            Image(decorative: image, scale: 1)
                .resizable().aspectRatio(contentMode: .fit)
                .frame(width: width)
                .clipShape(RoundedRectangle(cornerRadius: 6))
        } else {
            Color.clear.frame(width: width, height: 42)
        }
    }

    private var level: some View {
        let left = state.levelKind == 2
        return VStack(spacing: 5) {
            Image(systemName: left ? "sun.max" : "speaker.wave.2")
            ProgressView(value: Double(min(1, state.level))).frame(width: 72)
            Text("\(Int(state.level * 100))%").font(.caption.monospacedDigit())
        }
        .padding(10).background(.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: left ? .leading : .trailing)
        .allowsHitTesting(false)
    }

    private func tray(in size: CGSize) -> some View {
        let portrait = size.height > size.width
        let landscapeFraction: CGFloat = UIDevice.current.userInterfaceIdiom == .pad ? 0.44 : 0.52
        let width = min(portrait ? size.width - 20 : size.width * landscapeFraction, 520)
        let height = min(portrait ? size.height * 0.54 : size.height - 20, 760)
        return PlayerTray(model: model, state: state)
            .environment(\.layoutDirection, direction)
            .frame(width: max(1, width), height: max(1, height))
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: portrait ? .bottom : .trailing)
            .environment(\.layoutDirection, .leftToRight)
    }
}

@MainActor
struct PlayerTimeline: View {
    let model: PlayerModel
    let state: PlayerModel.State
    let selection: Double?
    let unit: CGFloat
    @State private var dragging = false

    var body: some View {
        let time = selection ?? state.time
        let accent = Color(uiColor: NativeStyle.color(sb_panel_accent()))
        let highlight = Color(uiColor: NativeStyle.color(sb_library_accent()))
        let bar = max(4, (dragging ? 14 : 10) * unit)
        let knob = max(12, (dragging ? 48 : 32) * unit)
        return HStack(spacing: max(9, 24 * unit)) {
            Text(playerTime(time))
            GeometryReader { geometry in
                let width = geometry.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.22)).frame(height: bar)
                    Capsule().fill(.white.opacity(0.35)).frame(width: width * fraction(state.buffered), height: bar)
                    if state.downloadBuffer > 0 && state.downloadBuffer < 1 {
                        Capsule().fill(highlight.opacity(0.45)).frame(width: width * CGFloat(state.downloadBuffer), height: bar)
                    }
                    Capsule().fill(accent).frame(width: width * fraction(time), height: bar)
                    ForEach(state.marks, id: \.self) { mark in
                        let start = width * fraction(mark.lowerBound)
                        Capsule().fill(highlight.opacity(0.55))
                            .frame(width: max(3, width * (fraction(mark.upperBound) - fraction(mark.lowerBound))), height: bar + 1)
                            .offset(x: start)
                        Rectangle().fill(.white.opacity(0.78))
                            .frame(width: max(1, 2.5 * unit), height: bar + 8 * unit)
                            .offset(x: start)
                    }
                    Circle().fill(.white.opacity(0.98)).frame(width: knob, height: knob)
                        .shadow(color: .black.opacity(0.4), radius: 4, y: 2)
                        .offset(x: width * fraction(time) - knob / 2)
                }
                .frame(height: geometry.size.height)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                    model.scrub(dragging ? 1 : 0, at: Double(value.location.x / max(1, width)) * state.duration)
                    dragging = true
                }.onEnded { value in
                    model.scrub(2, at: Double(value.location.x / max(1, width)) * state.duration)
                    dragging = false
                })
            }
            .frame(height: 34)
            .accessibilityLabel(panelText("Seek"))
            .accessibilityValue(playerTime(time))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: model.action(SB_PLAYER_JUMP, 1)
                case .decrement: model.action(SB_PLAYER_JUMP, -1)
                @unknown default: break
                }
            }
            Text("−" + playerTime(state.duration - time))
        }
        .font(Font(ReferenceAppearance.font(26 * unit, weight: 700, textStyle: .caption1)).monospacedDigit())
        .environment(\.layoutDirection, .leftToRight)
    }

    private func fraction(_ seconds: Double) -> CGFloat {
        guard state.duration > 0 else { return 0 }
        return CGFloat(min(1, max(0, seconds / state.duration)))
    }
}

@MainActor
func playerIcon(_ icon: String, _ title: String, value: String = "", size: CGFloat = 44,
                reference: String? = nil, extra: String? = nil, flipped: Bool = false,
                centerText: String? = nil, pillWidth: CGFloat? = nil, action: @escaping () -> Void) -> some View {
    let name = reference ?? ["chevron.backward": "ph_back", "xmark": "ph_x", "lock": "pf_lock",
                             "lock.fill": "pf_lock", "checkmark.circle.fill": "ph_check", "arrow.down": "ph_down",
                             "info.circle": "st_about", "heart": "ph_heart"][icon]
    let iconSize = size * (centerText == nil ? 0.54 : 0.72)
    let main = name.flatMap { ReferenceAppearance.icon($0, size: iconSize, mirrored: $0 == "ph_back") }
    let support = extra.flatMap { ReferenceAppearance.icon($0, size: iconSize) }
    return Button(action: action) {
        HStack(spacing: 5) {
            ZStack {
                if let main {
                    Image(uiImage: main).rotationEffect(.degrees(flipped ? 180 : 0))
                } else {
                    Image(systemName: icon).font(.system(size: iconSize * 0.8, weight: .semibold))
                }
                if let centerText {
                    Text(centerText).font(Font(ReferenceAppearance.font(size * 0.15, weight: 800, textStyle: .caption2)))
                        .offset(y: size * 0.042)
                }
            }
            if let support { Image(uiImage: support) }
        }
        .frame(width: max(size, pillWidth ?? size), height: size)
    }
    .buttonStyle(ReferencePlayerControlStyle())
    .accessibilityLabel(panelText(title))
    .accessibilityValue(value)
}

private struct ReferencePlayerControlStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                Capsule().fill(LinearGradient(colors: [
                    .white.opacity(configuration.isPressed ? 0.25 : 0.10),
                    .black.opacity(configuration.isPressed ? 0.30 : 0.56)
                ], startPoint: .top, endPoint: .bottom))
            }
            .overlay { Capsule().strokeBorder(.white.opacity(configuration.isPressed ? 0.34 : 0.20), lineWidth: 0.8) }
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

private struct PlayerAirPlay: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .white
        view.activeTintColor = .systemPurple
        view.prioritizesVideoDevices = true
        return view
    }

    func updateUIView(_ view: AVRoutePickerView, context: Context) {}
}
