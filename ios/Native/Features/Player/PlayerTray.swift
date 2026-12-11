import SwiftUI

@MainActor
struct PlayerTray: View {
    let model: PlayerModel
    let state: PlayerModel.State
    @State private var sourceGroup: Int32?
    @State private var selectedSource: Source?
    @State private var showStyle = false

    private struct Row {
        let index: Int32
        let column: Int32
        let kind: Int32
        let name: String, key: String, episode: String, detail: String, value: String, tag: String, artwork: String
        let selected: Bool, pending: Bool, disabled: Bool, spoiler: Bool, upcoming: Bool
        let download: Int32
        let progress: Float

        init(index: Int32, column: Int32) {
            self.index = index
            self.column = column
            let raw = sb_player_row(column, index)
            kind = raw.kind
            name = panelString(raw.name)
            key = panelString(raw.key)
            episode = panelString(raw.episode)
            detail = panelString(raw.subtitle)
            value = panelString(raw.value)
            tag = panelString(raw.tag)
            artwork = panelString(raw.artwork)
            selected = raw.selected != 0
            pending = raw.pending != 0
            disabled = raw.disabled != 0
            spoiler = raw.spoiler != 0
            upcoming = raw.upcoming != 0
            download = raw.download
            progress = raw.progress
        }
    }

    private struct Source: Identifiable {
        let id: Int32
        let group: Int32
        let kind: Int32
        let name: String
        let description: String
        let file: String
        let identity: String
        let selected: Bool

        init(_ index: Int32) {
            let item = sb_player_source(index)
            id = index
            group = item.group
            kind = item.kind
            name = panelString(item.name)
            description = panelString(item.description)
            file = panelString(item.file)
            identity = panelString(item.identity)
            selected = item.selected != 0
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if state.sources == 5 && selectedSource == nil {
                    playerIcon("chevron.backward", "Episodes") { model.action(SB_PLAYER_EPISODES) }
                }
                Text(title).font(.headline).lineLimit(2)
                Spacer(minLength: 0)
                playerIcon("xmark", "Close") {
                    if selectedSource != nil { selectedSource = nil }
                    else { model.action(SB_PLAYER_BACK) }
                }
            }
            if let selectedSource {
                sourceDetails(selectedSource)
            } else {
                if state.panel == 3 || state.panel == 4 { tracks }
                switch state.panel {
                case 6: rates
                case 9: channels
                default:
                    if state.sources > 0 { sources }
                    else { trayRows }
                }
            }
        }
        .padding(12)
        .background { ReferenceSheetBackground() }
        .onChange(of: state.panel) { _ in reset() }
        .onChange(of: state.sources) { _ in reset() }
        .onChange(of: state.session) { _ in reset() }
    }

    private func reset() {
        showStyle = false
        selectedSource = nil
        sourceGroup = nil
    }

    private var title: String {
        if selectedSource != nil { return panelText("Details") }
        switch state.panel {
        case 2: return panelText("Sources")
        case 3, 4: return panelText("Audio & subtitles")
        case 6: return panelText("Speed")
        case 9: return panelText("Channels")
        default:
            if state.sources == 5 { return panelString(sb_player_panel_title()) }
            return panelText("Episodes")
        }
    }

    private var tracks: some View {
        HStack {
            chip(panelText("Audio"), selected: state.panel == 3) { model.action(SB_PLAYER_PANEL, 3) }
            chip(panelText("Subtitles"), selected: state.panel == 4) { model.action(SB_PLAYER_PANEL, 4) }
        }
    }

    private var rates: some View {
        ScrollView {
            VStack(spacing: 4) {
                ForEach(Array([Float(0.5), 0.75, 1, 1.25, 1.5, 2].enumerated()), id: \.offset) { index, rate in
                    line(rate == 1 ? panelText("Normal") : "\(rate.formatted())×", value: rate == 1 ? "1×" : "", selected: state.speed == rate) {
                        model.action(SB_PLAYER_SPEED, Int32(index))
                    }
                }
            }
        }
    }

    private var trayRows: some View {
        let engineTabs = (state.panel == 1 || state.panel == 4) ? sb_player_tabs() : 0
        let tabs = state.panel == 4 ? max(2, engineTabs) : engineTabs
        let engineColumns = sb_player_columns()
        let columns: [Int32] = engineColumns == 0 ? [-1]
            : engineColumns == 4 && state.panel == 4 ? (showStyle ? [2, 3] : [0, 1])
            : Array(0..<engineColumns)
        return VStack(alignment: .leading, spacing: 8) {
            if tabs > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(0..<tabs, id: \.self) { index in
                            let style = state.panel == 4 && engineTabs < 2 && index == 1
                            let name = engineTabs > 1 ? panelString(sb_player_tab(index)) : panelText(style ? "Sync & style" : "Subtitles")
                            let selected = engineTabs > 1 ? sb_player_selected_tab() == index : showStyle == style
                            chip(name, selected: selected) {
                                if engineTabs > 1 { model.action(SB_PLAYER_TAB, index) }
                                else { showStyle = style }
                            }
                        }
                    }
                }
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 7) {
                    ForEach(columns, id: \.self) { column in
                        let title = panelString(sb_player_column(column))
                        if !title.isEmpty { Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 4) }
                        ForEach(0..<max(0, sb_player_rows(column)), id: \.self) { index in
                            row(Row(index: index, column: column))
                        }
                    }
                }
            }
            .id("\(state.panel):\(sb_player_selected_tab()):\(showStyle)")
        }
    }

    @ViewBuilder private func row(_ row: Row) -> some View {
        let name = row.name
        let key = row.key
        let episode = row.episode
        let detail = row.detail
        let current = row.value
        if row.kind == 0 {
            Text(name).font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(8)
        } else if row.kind == 1 {
            ProgressView().frame(maxWidth: .infinity, minHeight: 44)
        } else if row.kind == 2 {
            Button {
                pick(row, key: key, episode: episode, name: name)
            } label: {
                HStack(spacing: 8) {
                    episodeArtwork(row)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                        if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading) }
                    }
                    Spacer(minLength: 0)
                    if row.selected { Image(systemName: "checkmark") }
                }
                .padding(7).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
            }.buttonStyle(.plain)
        } else if row.kind >= 3 {
            if key == "dlyopen" {
                delayControls(name)
            } else if key == "pos" {
                VStack(alignment: .leading, spacing: 4) {
                    Text(name).font(.subheadline.weight(.semibold))
                    HStack {
                        Slider(value: Binding(get: { Double(state.position) }, set: { model.action(SB_PLAYER_POSITION, Int32($0.rounded())) }),
                               in: 2...30, step: 1)
                        .accessibilityLabel(name)
                        Text("\(Int(state.position))%").font(.caption.monospacedDigit())
                    }
                }.padding(8).disabled(row.disabled)
            } else if ["color", "bg", "bright", "size", "font", "fontar"].contains(key) {
                styleMenu(key: key, name: name, current: current).disabled(row.disabled)
            } else {
                let tag = row.tag
                line(name, detail: detail, value: [current, tag].filter { !$0.isEmpty }.joined(separator: " · "),
                     selected: row.selected, pending: row.pending) {
                    pick(row, key: key, episode: episode, name: name)
                }.disabled(row.disabled)
            }
        }
    }

    private func pick(_ row: Row, key: String, episode: String, name: String) {
        sb_player_pick(state.session, row.column, row.index, key, episode, name)
        model.refresh(force: true)
    }

    private func episodeArtwork(_ value: Row) -> some View {
        NativeThumbnail(url: value.artwork, artwork: model.artwork, width: 96, height: 54, fill: true)
            .blur(radius: value.spoiler ? 9 : 0)
            .overlay {
                if value.spoiler { Image(systemName: "eye.slash.fill").shadow(radius: 3) }
                else if value.upcoming { Text(panelText("Upcoming")).font(.caption2).padding(4).background(.black.opacity(0.7), in: Capsule()) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(alignment: .bottomTrailing) {
                if value.download == 2 {
                    Image(systemName: "arrow.down.circle.fill").font(.callout).padding(3)
                } else if value.download >= 0 {
                    ProgressView(value: Double(value.progress)).frame(width: 27).padding(4)
                }
            }
            .accessibilityHidden(true)
    }

    private func delayControls(_ name: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(name).font(.subheadline.weight(.semibold))
                Spacer()
                Text(String(format: "%+.2f s", state.delay)).font(.caption.monospacedDigit())
            }
            HStack(spacing: 3) {
                ForEach([-100, -25, 0, 25, 100], id: \.self) { step in
                    let label = step == 0 ? panelText("Reset") : String(format: "%+.2g s", Double(step) / 100)
                    Button(label) { model.action(SB_PLAYER_DELAY, Int32(step)) }
                        .frame(minHeight: 44).font(.caption2.weight(.semibold)).frame(maxWidth: .infinity)
                }
            }
        }
        .padding(8).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }

    private func styleMenu(key: String, name: String, current: String) -> some View {
        Menu {
            if key == "font" || key == "fontar" {
                let kind: Int32 = key == "fontar" ? 2 : 1
                ForEach(0..<sb_player_font_count(kind), id: \.self) { index in
                    Button(panelString(sb_player_font_name(kind, index))) { model.action(SB_PLAYER_FONT, kind, index) }
                }
            } else {
                let options = styleOptions(key)
                ForEach(Array(options.names.enumerated()), id: \.offset) { index, option in
                    Button(panelText(option)) { model.action(SB_PLAYER_STYLE, options.kind, Int32(index)) }
                }
            }
        } label: {
            HStack {
                Text(name)
                Spacer()
                Text(current).foregroundStyle(.secondary)
                Image(systemName: "chevron.up.chevron.down").font(.caption)
            }.font(.subheadline).padding(8).frame(minHeight: 44)
        }
        .foregroundStyle(.white)
    }

    private func styleOptions(_ key: String) -> (kind: Int32, names: [String]) {
        switch key {
        case "color": return (1, ["White", "Yellow", "Cyan"])
        case "bg": return (2, ["Off", "Black", "Translucent"])
        case "bright": return (3, ["100%", "80%", "60%", "40%"])
        default: return (0, ["72%", "80%", "100%", "120%", "140%", "160%", "180%"])
        }
    }

    private var sources: some View {
        let rows = (0..<max(0, sb_player_sources())).map(Source.init)
        let groups = rows.filter { $0.kind == 5 }
        let group: Int32? = sourceGroup.flatMap { selected in groups.contains { $0.group == selected } ? selected : nil }
            ?? rows.first { $0.kind == 3 && $0.selected }?.group ?? groups.first?.group
        return VStack(alignment: .leading, spacing: 8) {
            if !groups.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(groups) { source in
                            chip(source.name, selected: group == source.group) { sourceGroup = source.group }
                        }
                    }
                }
            }
            ScrollView {
                LazyVStack(spacing: 5) {
                    if rows.isEmpty { ProgressView().padding() }
                    ForEach(rows.filter { $0.kind != 5 && ($0.group < 0 || group == nil || $0.group == group) }) { source in
                        if source.kind == 3 {
                            HStack(spacing: 4) {
                                line(source.name, detail: source.description, selected: source.selected) {
                                    select(source)
                                }
                                .contextMenu {
                                    Button(panelText("Details")) { selectedSource = source }
                                }
                                playerIcon("info.circle", "Details") { selectedSource = source }
                            }
                        } else if source.kind == 1 {
                            ProgressView().frame(maxWidth: .infinity, minHeight: 44)
                        } else if !source.name.isEmpty {
                            Text(source.name).padding(8).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .id(group)
        }
    }

    private func sourceDetails(_ source: Source) -> some View {
        let current = Source(source.id)
        let same = current.identity == source.identity && current.kind == 3
        return ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(source.name).font(.headline)
                if !source.description.isEmpty { Text(source.description).font(.callout) }
                if !source.file.isEmpty { Text(source.file).font(.caption).textSelection(.enabled) }
                if same {
                    Text(readPlayerText(2, index: source.id)).font(.caption).foregroundStyle(.secondary)
                    Button(panelText("Play")) { select(source) }.buttonStyle(.borderedProminent)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func select(_ source: Source) {
        sb_player_pick_source(state.session, source.id, source.identity)
        selectedSource = nil
        model.refresh(force: true)
    }

    private var channels: some View {
        let grid = sb_live_grid(1)
        return VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(0..<max(0, grid.tabs), id: \.self) { index in
                        let tab = sb_live_tab(grid.revision, index)
                        chip("\(panelString(tab.name)) \(tab.count)", selected: grid.tab == index) {
                            sb_live_select_tab(grid.revision, 1, index)
                            model.refresh(force: true)
                        }
                    }
                }
            }
            ScrollView {
                LazyVStack(spacing: 5) {
                    ForEach(0..<max(0, grid.count), id: \.self) { index in
                        let channel = sb_live_channel(grid.revision, 1, index)
                        channelRow(channel, revision: grid.revision, index: index)
                        .onAppear {
                            var visible = index
                            sb_live_probe(grid.revision, 1, &visible, 1)
                        }
                    }
                }
            }.id(grid.tab)
        }
    }

    private func channelRow(_ channel: SBChannelTile, revision: UInt32, index: Int32) -> some View {
        let playing = channel.playing != 0
        let tuning = channel.tuning != 0
        let favorite = channel.favorite != 0
        let label = panelText(favorite ? "Remove from favorites" : "Add to favorites")
        let detail: String
        if tuning { detail = panelText("Tuning in…") }
        else if playing { detail = panelText("Now playing") }
        else if channel.reach < 0 { detail = panelText("Off air") }
        else { detail = panelString(channel.catalog) }

        return HStack(spacing: 9) {
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: [Color(uiColor: NativeStyle.color(0x2a243e)),
                                        Color(uiColor: NativeStyle.color(0x100e18))],
                               startPoint: .top, endPoint: .bottom)
                NativeThumbnail(url: panelString(channel.artwork), artwork: model.artwork, width: 53, height: 26, fill: false)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if playing || channel.reach > 0 {
                    Circle().fill(Color(uiColor: NativeStyle.color(0xef3b3b))).frame(width: 5, height: 5).padding(5)
                } else if channel.reach < 0 {
                    Image(systemName: "antenna.radiowaves.left.and.right.slash").font(.system(size: 8))
                        .foregroundStyle(.white.opacity(0.62)).padding(4)
                }
            }
            .frame(width: 76, height: 43)
            .clipShape(RoundedRectangle(cornerRadius: 7))
            .accessibilityHidden(true)
            line(panelString(channel.name), detail: detail, selected: playing, pending: tuning) {
                sb_live_action(revision, 1, Int32(SB_LIVE_WATCH), index, 0, 0, 0, 0)
                model.refresh(force: true)
            }
            .contextMenu {
                Button(label) { changeChannelFavorite(revision: revision, index: index) }
                Button(panelText("More")) { sb_live_action(revision, 1, Int32(SB_LIVE_MENU), index, 0, 0, 0, 0) }
            }
            Button { changeChannelFavorite(revision: revision, index: index) } label: {
                Group {
                    if let image = ReferenceAppearance.icon("star", size: 18) { Image(uiImage: image).renderingMode(.template) }
                    else { Image(systemName: "star.fill").font(.footnote) }
                }
                .foregroundStyle(favorite ? Color(uiColor: NativeStyle.color(0xf5c518)) : .white.opacity(0.61))
                .frame(width: 35, height: 35)
                .background(favorite ? Color.yellow.opacity(0.17) : Color.white.opacity(0.07), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
        }
    }

    private func changeChannelFavorite(revision: UInt32, index: Int32) {
        sb_live_action(revision, 1, Int32(SB_LIVE_FAVORITE), index, 0, 0, 0, 0)
        model.refresh(force: true)
    }

    private func chip(_ text: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.caption.weight(.semibold)).lineLimit(1)
                .padding(.horizontal, 10).frame(minHeight: 40)
                .background(selected ? Color.purple : .white.opacity(0.08), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func line(_ title: String, detail: String = "", value: String = "", selected: Bool = false,
                      pending: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 7) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                    if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading) }
                }
                Spacer(minLength: 0)
                if !value.isEmpty { Text(value).font(.caption).foregroundStyle(.secondary) }
                if pending { ProgressView().controlSize(.small) }
                if selected { Image(systemName: "checkmark").font(.subheadline.weight(.semibold)) }
            }
            .padding(8).frame(minHeight: 44)
            .background(selected ? .white.opacity(0.13) : .white.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
