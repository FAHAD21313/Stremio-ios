import SwiftUI
import UIKit

@MainActor
struct CastRemoteView: View {
    @ObservedObject var model: CastSheetModel
    let unit: CGFloat
    @Environment(\.verticalSizeClass) private var verticalSizeClass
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
        if state.idle {
            idleBanner
        } else {
            if verticalSizeClass == .compact { streamInformation }
            else { banner }
            playbackPosition
            if verticalSizeClass == .compact { transport }
        }
    }

    private var idleBanner: some View {
        let accent = Color(uiColor: NativeStyle.color(sb_panel_accent()))
        return VStack(spacing: 12) {
            castIcon("ph_cast_on", fallback: "airplay.video", size: 60 * unit)
            Text(state.receiver)
                .font(ReferenceAppearance.swiftFont(34 * unit, weight: 800, textStyle: .title2))
                .multilineTextAlignment(.center)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .frame(height: 370 * unit)
        .background {
            ZStack {
                Color(uiColor: ReferenceAppearance.page)
                RadialGradient(colors: [accent.opacity(0.52), .clear],
                               center: .bottomTrailing, startRadius: 5, endRadius: 220)
                RadialGradient(colors: [accent.opacity(0.24), .clear],
                               center: .topLeading, startRadius: 5, endRadius: 130)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 30 * unit, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 30 * unit, style: .continuous)
                .strokeBorder(.white.opacity(0.095), lineWidth: 0.75)
        }
    }

    @ViewBuilder private var playbackPosition: some View {
        if state.live {
            HStack {
                Label(state.channel.isEmpty ? panelText("LIVE") : state.channel, systemImage: "dot.radiowaves.left.and.right")
                Spacer()
                if state.channels > 1 { Button(panelText("Channels")) { model.action(SB_CAST_REMOTE_PAGE, 4) } }
            }
        } else if state.duration > 0 && state.duration.isFinite {
            Slider(value: $sliderPosition, in: 0...state.duration, onEditingChanged: seeking)
                .tint(.white)
                .accessibilityLabel(panelText("Seek"))
            HStack {
                Text(time(sliderPosition))
                Spacer()
                Text("−\(time(max(0, state.duration - sliderPosition)))")
            }
            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            .environment(\.layoutDirection, .leftToRight)
        }
    }

    private var transport: some View {
        HStack(spacing: 10 * unit) {
            roundControl("Subtitles and audio", "p_subs", fallback: "captions.bubble") {
                model.action(SB_CAST_REMOTE_PAGE, 1)
            }
            .disabled(!state.tracks)
            jump(-1)
            roundControl(state.playing ? "Pause" : "Play", state.playing ? "p_pause" : "p_play",
                         fallback: state.playing ? "pause.fill" : "play.fill", primary: true) {
                model.action(SB_CAST_TOGGLE)
            }
            jump(1)
            roundControl("Stop", "ph_stop", fallback: "stop.fill") { model.action(SB_CAST_STOP) }
        }
        .frame(maxWidth: .infinity)
        .environment(\.layoutDirection, .leftToRight)
    }

    private var banner: some View {
        GeometryReader { proxy in
            ZStack {
                NativeThumbnail(url: state.artwork, artwork: model.artwork, width: proxy.size.width,
                                height: proxy.size.height, fill: true)
                if state.artwork.isEmpty {
                    castIcon("ph_film", fallback: "film", size: 64 * unit)
                        .foregroundStyle(.white.opacity(0.35))
                }
                LinearGradient(stops: [
                    .init(color: .black.opacity(0.68), location: 0),
                    .init(color: .black.opacity(0.24), location: 0.44),
                    .init(color: .black.opacity(0.88), location: 1)
                ], startPoint: .top, endPoint: .bottom)
                transport
                VStack(alignment: .leading) {
                    if !state.logo.isEmpty {
                        NativeThumbnail(url: state.logo, artwork: model.artwork, width: 162, height: 34, fill: false)
                            .accessibilityLabel(state.title)
                    } else {
                        Text(state.title).font(ReferenceAppearance.swiftFont(34 * unit, weight: 800, textStyle: .title2)).lineLimit(2)
                    }
                    Spacer()
                    streamInformation
                }
                .font(.footnote)
                .padding(13)
                .allowsHitTesting(false)
            }
        }
        .frame(height: max(200, 414 * unit))
        .clipShape(RoundedRectangle(cornerRadius: 30 * unit, style: .continuous))
    }

    private var streamInformation: some View {
        VStack(alignment: .leading, spacing: 3) {
            if verticalSizeClass == .compact { Text(state.title).font(.headline).lineLimit(2) }
            if !state.description.isEmpty { Text(state.description).font(.footnote).lineLimit(2) }
            if !state.stream.isEmpty { Text(state.stream).font(.caption).lineLimit(2) }
            if !state.peers.isEmpty { Text(state.peers).font(.caption) }
            if state.previews >= 0 {
                ProgressView(value: Double(min(100, state.previews)), total: 100) {
                    Text((Double(state.previews) / 100).formatted(.percent)).font(.caption)
                }
            }
            if state.loading { ProgressView().accessibilityLabel(panelText("Loading…")) }
            if state.error {
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(.red).accessibilityLabel(panelText("Could not play"))
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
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

    private func roundControl(_ title: String, _ icon: String, fallback: String, primary: Bool = false,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            castIcon(icon, fallback: fallback, size: (primary ? 43 : 32) * unit)
                .foregroundStyle(primary ? .black : .white)
                .frame(width: max(44, (primary ? 100 : 72) * unit), height: max(44, (primary ? 100 : 72) * unit))
                .background(.white.opacity(primary ? 0.94 : 0.16), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(panelText(title))
    }

    private func jump(_ direction: Int32) -> some View {
        let title = state.live ? (direction < 0 ? "Previous channel" : "Next channel") : direction < 0 ? "Back 10 seconds" : "Forward 10 seconds"
        let icon = state.live ? (direction < 0 ? "ps_chl" : "ps_chr") : direction < 0 ? "p_rw" : "p_ff"
        let fallback = state.live ? (direction < 0 ? "backward.end" : "forward.end") : direction < 0 ? "gobackward.10" : "goforward.10"
        return roundControl(title, icon, fallback: fallback) { model.action(SB_CAST_JUMP, direction) }
            .disabled(state.live && state.channels < 2)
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
