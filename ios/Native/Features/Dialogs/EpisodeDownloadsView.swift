import SwiftUI
import UIKit

private struct EpisodeChoice: Identifiable, Equatable {
    let id: Int32
    let number: Int
    let selected: Int
}

private struct EpisodeDownload: Identifiable, Equatable {
    let id: Int32
    let title: String
    let artwork: String
    let season: Int
    let number: Int
    let picked: Bool
    let watched: Bool
    let state: Int
    let progress: Int
}

private final class EpisodeRows {
    var values: [EpisodeDownload] = []

    static let emit: SBEpisodeDownloadEmit = { context, source in
        guard let context, let row = source?.pointee else { return }
        let rows = Unmanaged<EpisodeRows>.fromOpaque(context).takeUnretainedValue()
        let progress = min(1, max(0, row.progress))
        rows.values.append(EpisodeDownload(id: row.index, title: panelString(row.title), artwork: panelString(row.artwork),
                                           season: Int(row.season), number: Int(row.episode), picked: row.picked != 0,
                                           watched: row.watched != 0, state: Int(row.state), progress: Int(progress * 100)))
    }
}

@MainActor
private final class EpisodeDownloadsModel: ObservableObject {
    struct Snapshot: Equatable {
        var title = ""
        var backdrop = ""
        var logo = ""
        var ready = false
        var season: Int32 = 0
        var seasons: [EpisodeChoice] = []
        var rows: [EpisodeDownload] = []
        var available = 0
        var picked = 0
        var total = 0
        var unwatched = false
        var mode: Int32 = 0
        var autoPick = false
        var busy = false
        var found = 0
        var finding = 0
    }

    @Published private(set) var snapshot = Snapshot()
    let artwork = PosterArtwork()
    private let session: UInt32

    init(session: UInt32) { self.session = session }

    func refresh() {
        guard isCurrent else { return }
        let state = sb_episode_download_state(session)
        let seasons = (0..<state.seasons).map { index in
            var picked: Int32 = 0
            let season = sb_episode_download_season(session, index, &picked)
            return EpisodeChoice(id: index, number: Int(season), selected: Int(picked))
        }
        let rows = EpisodeRows()
        sb_episode_download_rows(session, EpisodeRows.emit, Unmanaged.passUnretained(rows).toOpaque())
        let next = Snapshot(title: panelString(state.title), backdrop: panelString(state.backdrop), logo: panelString(state.logo),
                            ready: state.ready != 0, season: state.season, seasons: seasons, rows: rows.values,
                            available: Int(state.available), picked: Int(state.picked), total: Int(state.total),
                            unwatched: state.unwatched_option != 0, mode: state.mode, autoPick: state.auto_pick != 0,
                            busy: state.busy != 0, found: Int(state.found), finding: Int(state.finding))
        if snapshot != next { snapshot = next }
    }

    private var isCurrent: Bool {
        sb_native_sheet_session() == session && sb_native_sheet_kind() == SB_SHEET_EPISODES
    }

    func action(_ action: Int, index: Int32 = 0) {
        guard isCurrent else { return }
        sb_episode_download_action(session, Int32(action), index)
        refresh()
    }

    func close() { if isCurrent { sb_native_sheet_close() } }
}

@MainActor
private struct EpisodeDownloadsView: View {
    @ObservedObject var model: EpisodeDownloadsModel
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var snapshot: EpisodeDownloadsModel.Snapshot { model.snapshot }

    var body: some View {
        GeometryReader { proxy in
            let regular = sizeClass == .regular && proxy.size.width >= 660
            let unit = ReferenceAppearance.pointsPerUnit(width: proxy.size.width)
            let accent = Color(uiColor: NativeStyle.color(sb_panel_accent()))
            let cardWidth = max(1, min((regular ? 736 : 820) * unit, proxy.size.width - 16))
            let artHeight = 236 * unit
            let pickedHint: CGFloat = snapshot.total > 1 && !snapshot.autoPick ? 70 * unit : 0
            let estimated = artHeight + (snapshot.seasons.count > 1 ? 76 * unit : 0)
                + 192 * unit + CGFloat(max(1, snapshot.rows.count)) * 128 * unit + pickedHint
            ZStack(alignment: regular ? .center : .bottom) {
                Color.black.opacity(0.52).ignoresSafeArea()
                    .onTapGesture { model.close() }
                    .accessibilityHidden(true)
                VStack(spacing: 0) {
                    ScrollViewReader { scroll in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 12) {
                                header(height: artHeight, width: cardWidth, unit: unit).id("start")
                                if !snapshot.ready {
                                    ProgressView(panelText("Loading…")).frame(maxWidth: .infinity).padding(18)
                                } else {
                                    selectionControls(unit: unit, accent: accent)
                                        .padding(.horizontal, 16 * unit)
                                    LazyVStack(spacing: 12 * unit) {
                                        ForEach(snapshot.rows) { row in episode(row, unit: unit, accent: accent) }
                                    }
                                    .padding(.horizontal, 16 * unit)
                                }
                            }
                            .padding(.bottom, 9)
                        }
                        .onChange(of: snapshot.season) { _ in scroll.scrollTo("start", anchor: .top) }
                    }
                    Divider()
                    footer(unit: unit, accent: accent).padding(14 * unit)
                }
                .frame(width: cardWidth, height: max(1, min(max(310, estimated), proxy.size.height - 16)))
                .background(Color(uiColor: NativeStyle.color(0x14121c)))
                .clipShape(RoundedRectangle(cornerRadius: 44 * unit, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 44 * unit, style: .continuous).strokeBorder(.white.opacity(0.09), lineWidth: 0.75))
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
                try? await Task.sleep(nanoseconds: 850_000_000)
            }
        }
    }

    private func header(height: CGFloat, width: CGFloat, unit: CGFloat) -> some View {
        ZStack {
            NativeThumbnail(url: snapshot.backdrop, artwork: model.artwork, width: width, height: height, fill: true)
            LinearGradient(stops: [
                .init(color: .black.opacity(0.42), location: 0),
                .init(color: .black.opacity(0.25), location: 0.46),
                .init(color: Color(uiColor: NativeStyle.color(0x14121c)), location: 1)
            ], startPoint: .top, endPoint: .bottom)
            VStack(spacing: 7) {
                if snapshot.logo.isEmpty {
                    Text(snapshot.title).font(Font(ReferenceAppearance.font(38 * unit, weight: 800, textStyle: .title2)))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .accessibilityHidden(true)
                } else {
                    NativeThumbnail(url: snapshot.logo, artwork: model.artwork, width: width * 0.5, height: 86 * unit, fill: false)
                }
                Text(panelText("Download episodes"))
                    .font(Font(ReferenceAppearance.font(25 * unit, weight: 800, textStyle: .headline)))
                    .accessibilityAddTraits(.isHeader)
            }
            .foregroundStyle(Color(uiColor: ReferenceAppearance.text))
            .padding(.top, 24 * unit)
            VStack {
                Button { model.close() } label: {
                    Capsule().fill(.white.opacity(0.4))
                        .frame(width: 60 * unit, height: max(3, 6 * unit))
                        .frame(minWidth: 44, minHeight: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(panelText("Close"))
                Spacer(minLength: 0)
            }
        }
        .frame(height: height)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 20).onEnded { gesture in
            if gesture.translation.height > 80 && gesture.translation.height > abs(gesture.translation.width) { model.close() }
        })
    }

    @ViewBuilder
    private func selectionControls(unit: CGFloat, accent: Color) -> some View {
        if snapshot.seasons.count > 1 {
            ScrollViewReader { scroll in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10 * unit) {
                        ForEach(snapshot.seasons) { season in
                            let selected = season.id == snapshot.season
                            Button { model.action(SB_EPISODE_SEASON, index: season.id) } label: {
                                Text(seasonLabel(season))
                                    .font(Font(ReferenceAppearance.font(22 * unit, weight: 700, textStyle: .subheadline)))
                                    .foregroundStyle(selected ? .black : .white)
                                    .padding(.horizontal, 22 * unit)
                                    .frame(minHeight: 44)
                                    .background(selected ? .white : .white.opacity(0.055), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                            .id(season.id)
                        }
                    }
                }
                .onAppear { scroll.scrollTo(snapshot.season, anchor: .center) }
                .onChange(of: snapshot.season) { _ in scroll.scrollTo(snapshot.season, anchor: .center) }
            }
        }
        if !snapshot.rows.isEmpty {
            let all = snapshot.available > 0 && snapshot.picked == snapshot.available
            HStack(spacing: 5) {
                Text(panelCountedText("{a} of {b} selected", ("a", snapshot.picked), ("b", snapshot.available)))
                    .font(Font(ReferenceAppearance.font(21 * unit, weight: 700, textStyle: .footnote)))
                    .foregroundStyle(.secondary)
                    .layoutPriority(1)
                Spacer(minLength: 0)
                if snapshot.unwatched {
                    Button(panelText("Unwatched only")) { model.action(SB_EPISODE_UNWATCHED) }
                        .buttonStyle(.bordered)
                        .tint(snapshot.mode == 1 ? accent : .secondary)
                }
                Button(panelText(all ? "Clear" : "Select all")) { model.action(all ? SB_EPISODE_CLEAR : SB_EPISODE_ALL) }
                    .buttonStyle(.borderedProminent)
                    .tint(all ? .secondary : accent)
            }
            .buttonBorderShape(.capsule)
            .disabled(snapshot.available == 0 || snapshot.busy)
        }
    }

    private func seasonLabel(_ season: EpisodeChoice) -> String {
        let title = panelCountedText("Season {n}", ("n", season.number))
        return season.selected == 0 ? title : "\(title) · \(season.selected.formatted())"
    }

    private func episode(_ row: EpisodeDownload, unit: CGFloat, accent: Color) -> some View {
        let ready = row.state == SB_DL_DONE
        let selectable = row.state < 0 && !snapshot.busy
        let title = row.title.isEmpty ? panelCountedText("Episode {n}", ("n", row.number)) : row.title
        return Button { model.action(SB_EPISODE_TOGGLE, index: row.id) } label: {
            HStack(spacing: 10) {
                NativeThumbnail(url: row.artwork.isEmpty ? snapshot.backdrop : row.artwork, artwork: model.artwork,
                                width: 168 * unit, height: 96 * unit, fill: true)
                    .clipShape(RoundedRectangle(cornerRadius: 14 * unit))
                    .overlay(alignment: .topLeading) {
                        Text(row.number.formatted())
                            .font(Font(ReferenceAppearance.font(17 * unit, weight: 900, textStyle: .caption2)))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5).padding(.vertical, 2)
                            .background(.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 5))
                            .padding(4)
                    }
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(Font(ReferenceAppearance.font(25 * unit, weight: 700, textStyle: .body))).lineLimit(3)
                    Text("S\(row.season) E\(row.number)").font(.caption).foregroundStyle(.secondary)
                    if ready || row.watched {
                        Text(panelText(ready ? "Downloaded" : "Watched")).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                if row.state >= 0 && !ready {
                    Text((Double(row.progress) / 100).formatted(.percent.precision(.fractionLength(0))))
                        .font(.caption.monospacedDigit())
                } else {
                    Circle().strokeBorder(row.picked ? accent : .white.opacity(0.3), lineWidth: 1.5)
                        .background(row.picked ? accent : .clear, in: Circle())
                        .frame(width: 34 * unit, height: 34 * unit)
                        .overlay {
                            if ready || row.picked {
                                let name = ready ? "ph_down" : "ph_check"
                                if let icon = ReferenceAppearance.icon(name, size: 23 * unit) { Image(uiImage: icon).foregroundStyle(.white) }
                            }
                        }
                        .accessibilityHidden(true)
                }
            }
            .padding(9 * unit)
            .frame(maxWidth: .infinity, minHeight: 116 * unit, alignment: .leading)
            .background(row.picked ? accent.opacity(0.16) : .white.opacity(0.028), in: RoundedRectangle(cornerRadius: 22 * unit))
            .overlay(RoundedRectangle(cornerRadius: 22 * unit).strokeBorder(row.picked ? accent.opacity(0.58) : .clear, lineWidth: 0.8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!selectable)
        .accessibilityAddTraits(row.picked ? .isSelected : [])
    }

    @ViewBuilder private func footer(unit: CGFloat, accent: Color) -> some View {
        if snapshot.busy {
            let progress = min(1, max(0, CGFloat(snapshot.found) / CGFloat(max(1, snapshot.finding))))
            Text(panelCountedText("Finding streams  {a} of {b}", ("a", snapshot.found), ("b", snapshot.finding)))
                .font(Font(ReferenceAppearance.font(23 * unit, weight: 800, textStyle: .callout)))
                .frame(maxWidth: .infinity, minHeight: max(44, 84 * unit))
                .background {
                    GeometryReader { frame in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.08))
                            Capsule().fill(accent).frame(width: frame.size.width * progress)
                        }
                    }
                }
        } else {
            VStack(spacing: 6) {
                if snapshot.total <= 1 {
                    Text(panelText(snapshot.total == 0 ? "Pick the episodes to download" : "1 episode"))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if !snapshot.autoPick && snapshot.total > 1 {
                    Text(panelText("Each one gets its best stream. To choose a stream yourself, download episodes one at a time."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Button { model.action(SB_EPISODE_START) } label: {
                    Label(snapshot.total > 1 ? panelCountedText("Download {n} episodes", ("n", snapshot.total)) : panelText("Download"),
                          systemImage: "arrow.down")
                        .frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .tint(accent)
                .disabled(snapshot.total == 0)
            }
        }
    }
}

@MainActor @_cdecl("sb_native_episode_downloads_create")
func createEpisodeDownloads() -> UnsafeMutableRawPointer {
    let model = EpisodeDownloadsModel(session: sb_native_sheet_session())
    model.refresh()
    let controller = UIHostingController(rootView: EpisodeDownloadsView(model: model))
    controller.view.backgroundColor = .clear
    controller.view.accessibilityViewIsModal = true
    return Unmanaged.passRetained(controller).toOpaque()
}
