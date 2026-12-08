import UIKit

struct DownloadID: Hashable {
    let title: String
    let video: String
}

struct DownloadGroup: Hashable {
    let owner: String
    let name: String
}

struct DownloadEntry: Equatable {
    let id: DownloadID
    let group: DownloadGroup?
    let collection: Bool
    let groupName: String
    let groupPoster: String
    let name: String
    let episode: String
    let episodeNumber: Int
    let poster: String
    let status: String
    let peers: String
    let received: Int64
    let total: Int64
    let speed: Int64
    let state: Int32
    let hasStream: Bool

    init(_ row: SBDownloadRow) {
        id = DownloadID(title: panelString(row.id), video: panelString(row.video))
        collection = row.collection != 0
        let groupKey = panelString(row.group)
        group = groupKey.isEmpty ? nil : DownloadGroup(owner: collection ? "" : id.title, name: groupKey)
        groupName = panelString(row.group_name)
        groupPoster = panelString(row.group_poster)
        name = panelString(row.name)
        episode = panelString(row.episode)
        episodeNumber = Int(row.episode_number)
        poster = panelString(row.poster)
        status = panelString(row.status)
        peers = panelString(row.peers)
        received = row.received
        total = row.total
        speed = row.speed
        state = row.state
        hasStream = row.playable != 0
    }

    var finished: Bool { state == SB_DL_DONE }
    var inPack: Bool { state == SB_DL_INPACK }
    var choosing: Bool { state == SB_DL_CHOOSING }
    var running: Bool { state == SB_DL_RUNNING || state == SB_DL_QUEUED }
    var failed: Bool { state == SB_DL_FAILED || state == SB_DL_NOSTREAM }
    var canPlay: Bool { finished || inPack || hasStream && (running || state == SB_DL_PAUSED) }
    var canToggle: Bool { !finished && !inPack && !choosing }
}

private final class DownloadSnapshot {
    var entries: [DownloadEntry] = []
}

func readDownloads() -> [DownloadEntry] {
    let snapshot = DownloadSnapshot()
    sb_downloads_snapshot({ context, row in
        guard let context, let row else { return }
        Unmanaged<DownloadSnapshot>.fromOpaque(context).takeUnretainedValue().entries.append(DownloadEntry(row.pointee))
    }, Unmanaged.passUnretained(snapshot).toOpaque())
    return snapshot.entries
}

func downloadText(_ key: String, _ replacements: (String, Int)...) -> String {
    replacements.reduce(panelText(key)) { text, pair in
        text.replacingOccurrences(of: "{\(pair.0)}", with: pair.1.formatted())
    }
}

struct DownloadProgress {
    let received: Int64
    let total: Int64
    let speed: Int64
    let peers: String

    var fraction: Float? {
        guard total > 0, received < total else { return nil }
        return min(1, max(0, Float(received) / Float(total)))
    }

    var summary: [String] {
        var parts: [String] = []
        if total > 0 {
            let size = Self.bytes(total)
            parts.append(received >= total ? size : "\(Self.bytes(received)) \(panelText("of")) \(size)")
        }
        if !peers.isEmpty { parts.append(peers) }
        if speed > 0 && total > received {
            let rate = speed >= 1_000_000
                ? "\((Double(speed) / 1_000_000).formatted(.number.precision(.fractionLength(1)))) MB/s"
                : "\((Double(speed) / 1_000).formatted(.number.precision(.fractionLength(0)))) KB/s"
            let seconds = (total - received) / speed
            let eta: String
            if seconds >= 3600 {
                eta = downloadText("{n} h left", ("n", Int(seconds / 3600)))
            } else if seconds >= 60 {
                eta = downloadText("{m} min left", ("m", Int(seconds / 60)))
            } else {
                eta = panelText("Less than a minute left")
            }
            parts += [rate, eta]
        }
        return parts
    }

    static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: max(0, value), countStyle: .file)
    }
}
