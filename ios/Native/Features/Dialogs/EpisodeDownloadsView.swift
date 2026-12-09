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
            let regular = sizeClass == .regular
            ZStack(alignment: regular ? .center : .bottom) {
                Color.black.opacity(0.52).ignoresSafeArea()
                    .onTapGesture { model.close() }
                    .accessibilityHidden(true)
                VStack(spacing: 0) {
                    HStack {
                        Text(panelText("Download episodes"))
                            .font(.headline)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        Button { model.close() } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title3)
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(panelText("Close"))
                    }
                    .padding(.leading, 16)
                    .padding(.trailing, 6)
                    .gesture(DragGesture(minimumDistance: 20).onEnded { gesture in
                        if gesture.translation.height > 80 { model.close() }
                    })
                    Divider()
                    ScrollViewReader { scroll in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 12) {
                                header.id("start")
                                if !snapshot.ready {
                                    ProgressView(panelText("Loading…")).frame(maxWidth: .infinity).padding(18)
                                } else {
                                    selectionControls
                                    LazyVStack(spacing: 0) {
                                        ForEach(snapshot.rows) { row in episode(row) }
                                    }
                                }
                            }
                            .padding(12)
                        }
                        .onChange(of: snapshot.season) { _ in scroll.scrollTo("start", anchor: .top) }
                    }
                    Divider()
                    footer.padding(10)
                }
                .frame(width: max(1, min(600, proxy.size.width - 20)), height: max(1, min(730, proxy.size.height - 16)))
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
                try? await Task.sleep(nanoseconds: 850_000_000)
            }
        }
    }

    private var header: some View {
        ZStack(alignment: .bottomLeading) {
            EpisodeArtwork(url: snapshot.backdrop, artwork: model.artwork, width: 576, height: 106, fill: true)
                .frame(maxWidth: .infinity)
            LinearGradient(colors: [.clear, .black.opacity(0.90)], startPoint: .top, endPoint: .bottom)
            if snapshot.logo.isEmpty {
                Text(snapshot.title).font(.title3.bold()).foregroundStyle(.white).lineLimit(2).padding(12)
            } else {
                EpisodeArtwork(url: snapshot.logo, artwork: model.artwork, width: 160, height: 44, fill: false)
                    .padding(12)
            }
        }
        .frame(height: 106)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityLabel(snapshot.title)
    }

    @ViewBuilder private var selectionControls: some View {
        if snapshot.seasons.count > 1 {
            Menu {
                ForEach(snapshot.seasons) { season in
                    Button { model.action(SB_EPISODE_SEASON, index: season.id) } label: {
                        Label(seasonLabel(season), systemImage: season.id == snapshot.season ? "checkmark" : "rectangle.stack")
                    }
                }
            } label: {
                Label(snapshot.seasons.first { $0.id == snapshot.season }.map(seasonLabel) ?? "", systemImage: "chevron.up.chevron.down")
                    .font(.headline)
                    .frame(minHeight: 44)
            }
        }
        if !snapshot.rows.isEmpty {
            Text(panelCountedText("{a} of {b} selected", ("a", snapshot.picked), ("b", snapshot.available)))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            let all = snapshot.available > 0 && snapshot.picked == snapshot.available
            HStack {
                Button(panelText(all ? "Clear" : "Select all")) { model.action(all ? SB_EPISODE_CLEAR : SB_EPISODE_ALL) }
                if snapshot.unwatched {
                    Button { model.action(SB_EPISODE_UNWATCHED) } label: {
                        Label(panelText("Unwatched only"), systemImage: snapshot.mode == 1 ? "checkmark" : "eye.slash")
                    }
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(snapshot.available == 0 || snapshot.busy)
        }
    }

    private func seasonLabel(_ season: EpisodeChoice) -> String {
        let title = panelCountedText("Season {n}", ("n", season.number))
        return season.selected == 0 ? title : "\(title) · \(season.selected.formatted())"
    }

    private func episode(_ row: EpisodeDownload) -> some View {
        let ready = row.state == SB_DL_DONE
        let selectable = row.state < 0 && !snapshot.busy
        let title = row.title.isEmpty ? panelCountedText("Episode {n}", ("n", row.number)) : row.title
        return Button { model.action(SB_EPISODE_TOGGLE, index: row.id) } label: {
            HStack(spacing: 10) {
                EpisodeArtwork(url: row.artwork, artwork: model.artwork, width: 92, height: 55, fill: true)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.body.weight(.medium))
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
                    Image(systemName: ready ? "arrow.down.circle.fill" : row.picked ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!selectable)
        .accessibilityAddTraits(row.picked ? .isSelected : [])
    }

    @ViewBuilder private var footer: some View {
        if snapshot.busy {
            ProgressView(value: Double(snapshot.found), total: Double(max(1, snapshot.finding))) {
                Text(panelCountedText("Finding streams  {a} of {b}", ("a", snapshot.found), ("b", snapshot.finding)))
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
                .disabled(snapshot.total == 0)
            }
        }
    }
}

@MainActor
private struct EpisodeArtwork: View {
    let url: String
    let artwork: PosterArtwork
    let width: CGFloat
    let height: CGFloat
    let fill: Bool
    @State private var image: UIImage?
    @State private var request: Operation?

    var body: some View {
        GeometryReader { proxy in
            if let image {
                Image(uiImage: image).resizable()
                    .aspectRatio(contentMode: fill ? .fill : .fit)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
            } else if fill {
                Color(uiColor: NativeStyle.surface)
            }
        }
        .frame(maxWidth: width)
        .frame(height: height)
        .onAppear { load() }
        .onChange(of: url) { _ in load() }
        .onDisappear { request?.cancel(); request = nil }
        .accessibilityHidden(true)
    }

    private func load() {
        request?.cancel()
        image = nil
        request = artwork.request(poster: url, backdrop: "", pixels: Int(width * 2)) { result in image = result?.image }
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
