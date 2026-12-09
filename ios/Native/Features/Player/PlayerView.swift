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
                    chrome(width: geometry.size.width)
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

    private func chrome(width: CGFloat) -> some View {
        VStack(spacing: 8) {
            header(width: width)
            Spacer(minLength: 0)
            if state.playing {
                transport
                Spacer(minLength: 0)
                prompts
            }
            if state.playing || state.failed { footer }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background {
            VStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(0.82), .clear], startPoint: .top, endPoint: .bottom)
                Spacer(minLength: 0)
                LinearGradient(colors: [.clear, .black.opacity(0.88)], startPoint: .top, endPoint: .bottom)
            }
            .ignoresSafeArea().allowsHitTesting(false)
        }
    }

    private func header(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 6) {
                playerIcon("chevron.backward", "Back") { model.action(SB_PLAYER_BACK) }
                VStack(alignment: .leading, spacing: 4) {
                    Text(state.title).font(.headline).lineLimit(1)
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
                playerIcon(state.cast == 3 ? "tv.fill" : "tv", "Cast to TV") { model.action(SB_PLAYER_CAST) }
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

    private var transport: some View {
        HStack(spacing: 20) {
            if state.channels {
                playerIcon("chevron.left", "Previous channel") { model.action(SB_PLAYER_ZAP, -1) }
            } else if !state.live {
                playerIcon("gobackward", "Back", value: "\(state.seekStep) s") { model.action(SB_PLAYER_JUMP, -1) }
            }
            playerIcon(state.paused ? "play.fill" : "pause.fill", state.paused ? "Play" : "Pause", size: 56) {
                model.action(SB_PLAYER_PLAY)
            }
            if state.channels {
                playerIcon("chevron.right", "Next channel") { model.action(SB_PLAYER_ZAP, 1) }
            } else if !state.live {
                playerIcon("goforward", "Forward", value: "\(state.seekStep) s") { model.action(SB_PLAYER_JUMP, 1) }
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .trailing, spacing: 4) {
            if state.playing {
                if state.live {
                    HStack {
                        Capsule().fill(.red).frame(height: 3)
                        Text(panelText("LIVE")).foregroundStyle(.red).font(.caption.weight(.bold))
                    }
                } else if state.duration > 0 {
                    PlayerTimeline(model: model, state: state, selection: model.scrubTime)
                }
            }
            if !state.specs.isEmpty {
                Text(state.specs).font(.caption2).lineLimit(1).foregroundStyle(.secondary).allowsHitTesting(false)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    if state.channels { playerIcon("tv", "Channels") { model.action(SB_PLAYER_PANEL, 9) } }
                    if state.next { playerIcon("forward.end.fill", "Next episode") { model.action(SB_PLAYER_NEXT) } }
                    if state.episodes { playerIcon("rectangle.stack", "Episodes") { model.action(SB_PLAYER_PANEL, 1) } }
                    if state.playing { playerIcon("captions.bubble", "Audio & subtitles") { model.action(SB_PLAYER_PANEL, 4) } }
                    if !state.trailer { playerIcon("list.bullet", "Sources") { model.action(SB_PLAYER_PANEL, 2) } }
                    if state.playing && !state.live {
                        Button { model.action(SB_PLAYER_PANEL, 6) } label: {
                            Text("\(state.speed.formatted())×").font(.subheadline.weight(.semibold))
                                .frame(minWidth: 44, minHeight: 44)
                                .background(.black.opacity(0.7), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(panelText("Speed"))
                        .accessibilityValue("\(state.speed.formatted())×")
                    }
                    if state.playing && !state.fitOnly {
                        playerIcon("aspectratio", "Picture size", value: panelText(state.aspect == "fill" ? "Fill the screen" : state.aspect == "zoom" ? "Zoom" : "Original")) { model.action(SB_PLAYER_ASPECT) }
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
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
    @State private var dragging = false

    var body: some View {
        let time = selection ?? state.time
        HStack(spacing: 8) {
            Text(playerTime(time))
            GeometryReader { geometry in
                let width = geometry.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.24)).frame(height: 4)
                    Capsule().fill(.white.opacity(0.42)).frame(width: width * fraction(state.buffered), height: 4)
                    if state.downloadBuffer > 0 && state.downloadBuffer < 1 {
                        Capsule().fill(.purple.opacity(0.65)).frame(width: width * CGFloat(state.downloadBuffer), height: 4)
                    }
                    Capsule().fill(.white).frame(width: width * fraction(time), height: 4)
                    ForEach(state.marks, id: \.self) { mark in
                        Capsule().fill(.purple.opacity(0.85))
                            .frame(width: max(2, width * (fraction(mark.upperBound) - fraction(mark.lowerBound))), height: 4)
                            .offset(x: width * fraction(mark.lowerBound))
                    }
                    Circle().fill(.white).frame(width: 10, height: 10)
                        .offset(x: max(0, (width - 10) * fraction(time)))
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
        .font(.caption.monospacedDigit())
        .environment(\.layoutDirection, .leftToRight)
    }

    private func fraction(_ seconds: Double) -> CGFloat {
        guard state.duration > 0 else { return 0 }
        return CGFloat(min(1, max(0, seconds / state.duration)))
    }
}

@MainActor
func playerIcon(_ icon: String, _ title: String, value: String = "", size: CGFloat = 44, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Image(systemName: icon)
            .font(.system(size: size > 44 ? 25 : 17, weight: .semibold))
            .frame(width: size, height: size)
            .background(.black.opacity(0.68), in: Circle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(panelText(title))
    .accessibilityValue(value)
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
