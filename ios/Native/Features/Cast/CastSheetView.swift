import SwiftUI
import UIKit

@MainActor
private final class CastSheetModel: ObservableObject {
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

    var body: some View {
        GeometryReader { proxy in
            let regular = sizeClass == .regular
            ZStack(alignment: regular ? .center : .bottom) {
                Color.black.opacity(0.54).ignoresSafeArea().onTapGesture { model.close() }.accessibilityHidden(true)
                VStack(spacing: 0) {
                    HStack {
                        Text(panelText(model.isRemote ? "Remote" : "Cast to TV"))
                            .font(.headline)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        Button { model.close() } label: {
                            Image(systemName: "xmark.circle.fill").font(.title3).frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(panelText("Close"))
                    }
                    .padding(.leading, 16)
                    .padding(.trailing, 6)
                    .gesture(DragGesture(minimumDistance: 20).onEnded { gesture in
                        if gesture.translation.height > 80 { model.close() }
                    })
                    Divider()
                    if model.isRemote { CastRemoteView(model: model) }
                    else { CastDiscoveryView(model: model) }
                }
                .frame(width: max(1, min(600, proxy.size.width - 20)), height: max(1, min(690, proxy.size.height - 16)))
                .background(Color(uiColor: .systemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(.bottom, regular ? 0 : 6)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .environment(\.colorScheme, .dark)
        .environment(\.layoutDirection, i18n_rtl() != 0 ? .rightToLeft : .leftToRight)
        .accessibilityAction(.escape) { model.close() }
        .task {
            while !Task.isCancelled {
                model.refresh()
                try? await Task.sleep(nanoseconds: 300_000_000)
            }
        }
    }
}

@MainActor
private struct CastDiscoveryView: View {
    @ObservedObject var model: CastSheetModel
    private var state: CastSheetModel.Discovery { model.discovery }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if state.mode < 0 { devices }
                else { keypad }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
        }
    }

    @ViewBuilder private var devices: some View {
        Button { model.action(SB_CAST_REFRESH) } label: {
            HStack {
                Label(panelText("Refresh"), systemImage: "arrow.clockwise")
                if state.scanning { ProgressView() }
            }
            .frame(minHeight: 40)
        }
        .disabled(state.scanning)
        if state.rows.isEmpty {
            Image(systemName: "tv").font(.system(size: 45, weight: .light))
                .frame(maxWidth: .infinity).foregroundStyle(.secondary).padding(22)
                .accessibilityHidden(true)
        }
        ForEach(state.rows, id: \.argument) { device in
            HStack {
                Button { model.action(SB_CAST_DEVICE, device.argument) } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(device.title).font(.headline)
                            if !device.detail.isEmpty { Text(device.detail).font(.footnote).foregroundStyle(.secondary) }
                        }
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    } icon: { Image(systemName: device.symbol) }
                }
                .buttonStyle(.plain)
                .disabled(device.has(Int32(SB_PANEL_DISABLED)))
                if device.has(Int32(SB_PANEL_DISABLED)) { ProgressView() }
                if device.has(Int32(SB_PANEL_SELECTED)) {
                    Button(panelText("Disconnect")) { model.action(SB_CAST_DISCONNECT) }
                }
            }
            Divider()
        }
        Button(panelText("Add a TV by its address")) { model.action(SB_CAST_ADD_ADDRESS) }
            .frame(minHeight: 44)
    }

    private var keypad: some View {
        let address = state.mode == SB_CAST_PAD_IP
        let hex = state.mode == SB_CAST_PAD_HEX
        let pin = state.mode == SB_CAST_PAD_PIN
        let digits = hex ? [1, 2, 3, 10, 4, 5, 6, 11, 7, 8, 9, 12, 13, 0, 14, 15, -1] :
                          [1, 2, 3, 4, 5, 6, 7, 8, 9, address ? -4 : -2, 0, -1]
        return VStack(spacing: 14) {
            Text(panelText(address ? "The TV’s address" : pin ? "Enter the PIN shown on the TV" : "Enter the code shown on the TV"))
                .font(.title3.bold()).multilineTextAlignment(.center)
            if address { Text(panelText("On the TV: Settings, Network, Wi-Fi, Advanced")).foregroundStyle(.secondary) }
            if state.locked || (state.wrong > 0 && state.code.isEmpty) {
                Text(panelText(state.locked ? "Too many tries: wait a minute, then refresh" : "Wrong code, try again"))
                    .font(.footnote).foregroundStyle(.red)
            }
            Text(state.code.isEmpty ? (address ? "192.168.0.0" : (hex ? "○ ○ ○ ○ ○ ○" : "○ ○ ○ ○")) : state.code)
                .font(.title2.monospaced()).foregroundStyle(state.code.isEmpty ? .secondary : .primary)
                .frame(minHeight: 36)
                .environment(\.layoutDirection, .leftToRight)
            if state.sent { ProgressView() }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: hex ? 4 : 3), spacing: 8) {
                ForEach(digits, id: \.self) { digit in
                    if digit == -2 { Color.clear.accessibilityHidden(true) }
                    else {
                        Button { model.action(SB_CAST_DIGIT, Int32(digit)) } label: {
                            if digit == -1 { Image(systemName: "delete.backward").frame(maxWidth: .infinity, minHeight: 38) }
                            else { Text(digit == -4 ? "." : String(digit, radix: 16, uppercase: true)).frame(maxWidth: .infinity, minHeight: 38) }
                        }
                        .buttonStyle(.bordered)
                        .accessibilityLabel(digit == -1 ? panelText("Backspace") : digit == -4 ? "." : String(digit, radix: 16, uppercase: true))
                    }
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            .disabled(state.locked || state.sent)
            if address || pin {
                HStack {
                    if address { Button(panelText("Cancel")) { model.action(SB_CAST_CANCEL_ADDRESS) } }
                    Button(panelText(address ? "Add" : "OK")) { model.action(SB_CAST_DIGIT, -3) }
                        .buttonStyle(.borderedProminent)
                        .disabled(state.code.isEmpty)
                }
            }
        }
        .frame(maxWidth: 390)
        .frame(maxWidth: .infinity)
    }
}

@MainActor
private struct CastRemoteView: View {
    @ObservedObject var model: CastSheetModel
    @State private var sliderPosition: Double = 0
    @State private var seekGeneration: UInt32?
    @State private var group = ""
    private var state: CastSheetModel.Remote { model.remote }

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Color.clear.frame(height: 0).id("start")
                    if state.page == 0 { overview }
                    else { options }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: state.page) { _ in scroll.scrollTo("start", anchor: .top) }
        }
        .onChange(of: state.position) { newValue in if seekGeneration == nil { sliderPosition = newValue } }
        .onAppear { sliderPosition = state.position }
    }

    @ViewBuilder private var overview: some View {
        HStack {
            Label(state.receiver, systemImage: "tv.fill").font(.headline)
            Spacer()
            Button(panelText("Disconnect")) { model.action(SB_CAST_DISCONNECT) }.frame(minHeight: 44)
        }
        if state.idle {
            Image(systemName: "tv.fill").font(.system(size: 62, weight: .light))
                .frame(maxWidth: .infinity).padding(.vertical, 60).foregroundStyle(.secondary)
                .accessibilityHidden(true)
        } else {
            banner
            if state.live {
                HStack {
                    Label(state.channel.isEmpty ? panelText("LIVE") : state.channel, systemImage: "dot.radiowaves.left.and.right")
                    Spacer()
                    if state.channels > 1 { Button(panelText("Channels")) { model.action(SB_CAST_REMOTE_PAGE, 4) } }
                }
            } else if state.duration > 0 && state.duration.isFinite {
                Slider(value: $sliderPosition, in: 0...state.duration, onEditingChanged: seeking)
                    .accessibilityLabel(panelText("Seek"))
                HStack {
                    Text(time(sliderPosition))
                    Spacer()
                    Text("−\(time(max(0, state.duration - sliderPosition)))")
                }
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                .environment(\.layoutDirection, .leftToRight)
            }
            HStack(spacing: 5) {
                iconButton("Subtitles and audio", "captions.bubble") { model.action(SB_CAST_REMOTE_PAGE, 1) }.disabled(!state.tracks)
                jump(-1)
                iconButton(state.playing ? "Pause" : "Play", state.playing ? "pause.fill" : "play.fill") { model.action(SB_CAST_TOGGLE) }
                jump(1)
                iconButton("Stop", "stop.fill") { model.action(SB_CAST_STOP) }
            }
            .buttonStyle(.bordered)
            .environment(\.layoutDirection, .leftToRight)
        }
    }

    private var banner: some View {
        ZStack(alignment: .bottomLeading) {
            NativeThumbnail(url: state.artwork, artwork: model.artwork, width: 600, height: 160, fill: true)
            LinearGradient(colors: [.clear, .black.opacity(0.92)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 4) {
                if !state.logo.isEmpty { NativeThumbnail(url: state.logo, artwork: model.artwork, width: 148, height: 34, fill: false) }
                Text(state.title).font(.title3.bold()).lineLimit(2)
                if !state.description.isEmpty { Text(state.description).font(.footnote) }
                if !state.stream.isEmpty { Text(state.stream).font(.caption) }
                if !state.peers.isEmpty { Text(state.peers).font(.caption) }
                if state.previews >= 0 {
                    ProgressView(value: Double(min(100, state.previews)), total: 100) {
                        Text((Double(state.previews) / 100).formatted(.percent)).font(.caption)
                    }
                }
                if state.loading { ProgressView().accessibilityLabel(panelText("Loading…")) }
                if state.error { Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.red).accessibilityLabel(panelText("Could not play")) }
            }
            .padding(10)
            .foregroundStyle(.white)
        }
        .frame(minHeight: 160, alignment: .bottomLeading)
        .background(Color(uiColor: NativeStyle.surface))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder private var options: some View {
        Button { model.action(SB_CAST_REMOTE_PAGE) } label: { Label(panelText("Back"), systemImage: "chevron.backward").frame(minHeight: 44) }
        if state.page == 4 {
            Text(panelText("Channels")).font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(state.rows, id: \.argument) { row in
                choice(row) { model.action(SB_CAST_CHANNEL, row.argument) }
            }
        } else {
            Picker(panelText("Tracks"), selection: Binding(get: { state.page }, set: { model.action(SB_CAST_REMOTE_PAGE, Int32($0)) })) {
                Text(panelText("Subtitles")).tag(1)
                Text(panelText("Audio")).tag(2)
                Text(panelText("Style")).tag(3)
            }
            .pickerStyle(.segmented)
            if state.page == 3 { styleChoices }
            else { trackChoices }
        }
    }

    @ViewBuilder private var trackChoices: some View {
        let groups = subtitleGroups
        let currentGroup = groups.contains(group) ? group :
            state.rows.first { !$0.symbol.isEmpty && $0.has(Int32(SB_PANEL_SELECTED)) }?.symbol ?? groups.first ?? ""
        if state.page == 1 && !groups.isEmpty {
            Menu {
                ForEach(groups, id: \.self) { source in
                    Button { group = source } label: {
                        Label(groupTitle(source), systemImage: source == currentGroup ? "checkmark" : "folder")
                    }
                }
            } label: { Label(groupTitle(currentGroup), systemImage: "chevron.up.chevron.down").frame(minHeight: 40) }
        }
        let rows = state.page == 1 ? state.rows.filter { $0.key == "off" || $0.symbol == currentGroup }.sorted(by: trackOrder) : state.rows
        if rows.isEmpty || (rows.count == 1 && rows[0].key == "off") { ProgressView().accessibilityLabel(panelText("Loading…")) }
        LazyVStack(spacing: 4) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                choice(row) { model.track(row.key, generation: state.generation) }
            }
        }
        if state.page == 1 {
            Divider()
            HStack {
                iconButton("Earlier", "minus") { model.action(SB_CAST_DELAY, -100) }
                Button(String(format: "%+.1f s", Double(state.delay) / 1000)) { model.action(SB_CAST_DELAY) }
                    .accessibilityLabel(panelText("Reset subtitle delay"))
                iconButton("Later", "plus") { model.action(SB_CAST_DELAY, 100) }
            }
            .buttonStyle(.bordered)
            Button { model.action(SB_CAST_SYNC) } label: {
                Label(panelText("Auto sync"), systemImage: "waveform")
                if state.syncing { ProgressView() }
            }
            .frame(minHeight: 44)
            .disabled(!state.canSync || state.syncing)
            if !state.syncStatus.isEmpty { Text(state.syncStatus).font(.caption).foregroundStyle(.secondary) }
        }
    }

    private var subtitleGroups: [String] {
        var result: [String] = []
        let embedded = panelText("In the file")
        for row in state.rows where !row.symbol.isEmpty && !result.contains(row.symbol) {
            if row.symbol == embedded { result.insert(row.symbol, at: 0) }
            else { result.append(row.symbol) }
        }
        return result
    }

    private func groupTitle(_ group: String) -> String {
        let count = state.rows.filter { $0.symbol == group }.count
        return "\(group) · \(count.formatted())"
    }

    private func trackOrder(_ left: PanelRow, _ right: PanelRow) -> Bool {
        if left.key == "off" || right.key == "off" { return left.key == "off" && right.key != "off" }
        if left.argument != right.argument { return left.argument > right.argument }
        return left.detail.localizedStandardCompare(right.detail) == .orderedAscending
    }

    @ViewBuilder private var styleChoices: some View {
        ForEach(Array(state.rows.enumerated()), id: \.offset) { _, row in
            if row.options.isEmpty { Text(row.title).font(.footnote).foregroundStyle(.secondary) }
            else {
                Menu {
                    ForEach(Array(row.options.enumerated()), id: \.offset) { index, option in
                        Button { model.style(row.key, value: option.value) } label: {
                            if index == Int(row.argument) { Label(option.title, systemImage: "checkmark") }
                            else { Text(option.title) }
                        }
                    }
                } label: {
                    HStack {
                        Text(row.title)
                        Spacer()
                        let index = Int(row.argument)
                        if row.options.indices.contains(index) { Text(row.options[index].title).foregroundStyle(.secondary) }
                    }
                    .frame(minHeight: 44)
                }
                .disabled(row.has(Int32(SB_PANEL_DISABLED)))
            }
        }
    }

    private func choice(_ row: PanelRow, action: @escaping () -> Void) -> some View {
        let checked = row.has(Int32(SB_PANEL_SELECTED))
        return Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(row.title)
                    if !row.detail.isEmpty { Text(row.detail).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                if checked { Image(systemName: "checkmark") }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(checked ? .isSelected : [])
    }

    private func iconButton(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon).frame(maxWidth: .infinity, minHeight: 36) }
            .accessibilityLabel(panelText(title))
    }

    private func jump(_ direction: Int32) -> some View {
        let title = state.live ? (direction < 0 ? "Previous channel" : "Next channel") : direction < 0 ? "Back 10 seconds" : "Forward 10 seconds"
        let icon = state.live ? (direction < 0 ? "backward.end" : "forward.end") : direction < 0 ? "gobackward.10" : "goforward.10"
        return iconButton(title, icon) { model.action(SB_CAST_JUMP, direction) }.disabled(state.live && state.channels < 2)
    }

    private func seeking(_ isEditing: Bool) {
        if isEditing { seekGeneration = state.generation }
        else if let seekGeneration {
            self.seekGeneration = nil
            model.seek(sliderPosition, generation: seekGeneration)
            sliderPosition = model.remote.position
        }
    }

    private func time(_ value: Double) -> String {
        guard value.isFinite else { return "--:--" }
        let seconds = Int(max(0, min(value, 36_000_000)))
        return seconds >= 3600 ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60) :
            String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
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
