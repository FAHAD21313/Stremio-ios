import ImageIO
import SwiftUI
import UIKit

@MainActor
final class PlayerModel: ObservableObject {
    struct State: Equatable {
        var session: UInt32 = 0
        var controls = false, locked = false, showLock = false, paused = false, playing = false
        var loading = true, waiting = false, failed = false, retry = false, live = false, channels = false
        var next = false, episodes = false, trailer = false, fitOnly = false, airplay = false, filmWindow = false
        var downloadInfo = false, canPauseDownload = false, credits = false, external = false, playNow = false, tuning = false
        var panelEpoch: UInt32 = 0
        var panel: Int32 = 0, sources: Int32 = 0, cast: Int32 = 0, download: Int32 = 0, downloadState: Int32 = -1
        var levelKind: Int32 = 0, seekStep: Int32 = 10, previewProgress: Int32 = -1, prompt: Int32 = 0
        var speed: Float = 1, downloadProgress: Float = 0, level: Float = 0, position: Float = 0, promptProgress: Float = -1
        var time = 0.0, duration = 0.0, buffered = 0.0, delay = 0.0, downloadBuffer = 0.0
        var title = "", logo = "", backdrop = "", status = "", aspect = "", first = "", second = "", rating = "", channel = ""
        var facts = "", peers = "", downloadText = "", specs = "", warning = "", externalName = "", notice = ""
        var marks: [ClosedRange<Double>] = []

        init() {}

        init(_ raw: SBPlayerState) {
            session = raw.session
            controls = raw.controls != 0
            locked = raw.locked != 0
            showLock = raw.show_lock != 0
            paused = raw.paused != 0
            playing = raw.playing != 0
            loading = raw.loading != 0
            waiting = raw.waiting != 0
            failed = raw.failed != 0
            retry = raw.retry != 0
            live = raw.live != 0
            channels = raw.channels != 0
            next = raw.next != 0
            episodes = raw.episodes != 0
            trailer = raw.trailer != 0
            fitOnly = raw.fit_only != 0
            panel = raw.panel
            sources = raw.sources
            cast = raw.cast_state
            airplay = raw.airplay != 0
            filmWindow = raw.film_window != 0
            download = raw.download
            downloadState = raw.download_state
            downloadInfo = raw.download_info != 0
            canPauseDownload = raw.can_pause_download != 0
            credits = raw.credits != 0
            external = raw.external == 1
            playNow = raw.play_now != 0
            tuning = raw.tuning != 0
            downloadBuffer = Double(raw.download_buffer)
            prompt = raw.prompt
            previewProgress = raw.preview_progress
            seekStep = raw.seek_step
            promptProgress = raw.prompt_progress
            speed = raw.speed
            downloadProgress = raw.download_progress
            position = raw.subtitle_position
            level = raw.level
            levelKind = raw.level_kind
            time = raw.time.isFinite ? max(0, raw.time) : 0
            duration = raw.duration.isFinite ? max(0, raw.duration) : 0
            buffered = raw.buffered.isFinite ? max(0, raw.buffered) : 0
            delay = raw.subtitle_delay
            title = panelString(raw.title)
            logo = panelString(raw.logo)
            backdrop = panelString(raw.backdrop)
            status = panelString(raw.status)
            aspect = panelString(raw.aspect)
            first = panelString(raw.prompt_first)
            second = panelString(raw.prompt_second)
            rating = panelString(raw.rating)
            channel = panelString(raw.channel)
        }
    }

    @Published private(set) var state = State()
    @Published private(set) var previews: [Int32: CGImage] = [:]
    @Published private(set) var scrubTime: Double?
    private(set) var scrubOrigin: Double?
    let artwork = PosterArtwork()
    private var refreshAt: TimeInterval = 0
    private var previewAt: TimeInterval = 0
    private var previewKeys: [Int32: Int32] = [:]
    private var previewGeneration = 0
    private let previewQueue = DispatchQueue(label: "app.origin.player.preview", qos: .userInitiated)
    private var previewBuffer = [UInt8](repeating: 0, count: 128 * 1024)

    func refresh(force: Bool = false) {
        let now = CACurrentMediaTime()
        guard force || now >= refreshAt else { return }
        let raw = sb_player_state()
        var next = State(raw)
        let controlsVisible = next.controls && next.panel == 0
        refreshAt = now + (next.panel != 0 ? 0.25 : controlsVisible || next.loading || next.waiting || next.prompt != 0 ? 0.10 : 0.20)
        if next.panel != 0 { next.panelEpoch = state.panelEpoch &+ 1 }
        if next.session != state.session {
            scrubOrigin = nil
            scrubTime = nil
            clearPreview()
        }
        if controlsVisible || next.loading || next.external { next.facts = readPlayerText(0) }
        if controlsVisible {
            next.peers = readPlayerText(1)
            next.specs = readPlayerText(4)
            for index: Int32 in 0..<3 {
                let mark = sb_player_mark(index)
                if mark.end > mark.start { next.marks.append(mark.start...mark.end) }
            }
        }
        if next.downloadInfo { next.downloadText = readPlayerText(3) }
        if raw.external != 0 { next.externalName = readPlayerText(6) }
        next.notice = panelString(sb_native_notice())
        if raw.has_warning != 0 { next.warning = readPlayerText(5) }
        if !controlsVisible && scrubTime == nil {
            next.time = state.time
            next.buffered = state.buffered
        }
        if next != state { state = next }
        if let scrubTime { updatePreview(scrubTime, now: now) }
    }

    func action(_ action: Int, _ value: Int32 = 0, _ extra: Int32 = 0) {
        sb_player_action(state.session, Int32(action), value, extra)
        refresh(force: true)
    }

    func scrub(_ phase: Int32, at time: Double) {
        let position = min(max(0, time), state.duration)
        sb_player_scrub(state.session, phase, position)
        if phase < 2 {
            if scrubOrigin == nil { scrubOrigin = state.time }
            scrubTime = position
            updatePreview(position, now: CACurrentMediaTime())
        } else {
            scrubOrigin = nil
            scrubTime = nil
            clearPreview()
            refresh(force: true)
        }
    }

    func pause() {
        if let scrubTime { scrub(3, at: scrubTime) }
        clearPreview()
        refreshAt = 0
    }

    private func clearPreview() {
        previewGeneration &+= 1
        previewAt = 0
        previewKeys.removeAll()
        previews.removeAll()
    }

    private func updatePreview(_ time: Double, now: TimeInterval) {
        guard now >= previewAt else { return }
        previewAt = now + 0.12
        let capacity = previewBuffer.count
        let generation = previewGeneration
        for offset: Int32 in [0, -1, 1] {
            var key = previewKeys[offset] ?? -1
            let size = previewBuffer.withUnsafeMutableBufferPointer {
                sb_player_preview(time, offset, $0.baseAddress, capacity, &key)
            }
            if key < 0 {
                previewKeys.removeValue(forKey: offset)
                if previews[offset] != nil { previews.removeValue(forKey: offset) }
            }
            guard size > 0 else { continue }
            previewKeys[offset] = key
            let bitmapKey = key
            let data = Data(previewBuffer.prefix(size))
            previewQueue.async { [weak self] in
                guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                      let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else { return }
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.previewGeneration == generation, self.previewKeys[offset] == bitmapKey else { return }
                    self.previews[offset] = image
                }
            }
        }
    }
}

func readPlayerText(_ kind: Int32, index: Int32 = 0) -> String {
    var text = [CChar](repeating: 0, count: 2048)
    let size = text.count
    sb_player_text(kind, index, &text, size)
    return String(cString: text)
}

func playerTime(_ time: Double) -> String {
    let value = Int(min(359_999_999, max(0, time.isFinite ? time : 0)))
    if value >= 3600 { return String(format: "%d:%02d:%02d", value / 3600, value / 60 % 60, value % 60) }
    return String(format: "%d:%02d", value / 60, value % 60)
}
