import Foundation

/// 手机本地 BT/磁力搜索：直连公开索引，不依赖家里电脑。
/// 电脑关机、人在外面时可用；结果只能复制磁力/分享，不能加入家里下载队列。
enum BTSearchError: LocalizedError {
    case emptyQuery
    case allSourcesFailed

    var errorDescription: String? {
        switch self {
        case .emptyQuery:
            return "关键词为空"
        case .allSourcesFailed:
            return "公开 BT 站点暂时都连不上，请检查手机网络后重试"
        }
    }
}

struct BTSearchResult: Identifiable, Hashable {
    let hash: String
    let name: String
    let size: Int64
    let seeders: Int
    let leechers: Int
    let magnet: String
    let source: String

    var id: String { hash.isEmpty ? magnet : hash }
}

final class BTSearchClient {
    static let shared = BTSearchClient()

    private static let trackers = [
        "udp://tracker.opentrackr.org:1337/announce",
        "udp://open.stealth.si:80/announce",
        "udp://tracker.torrent.eu.org:451/announce",
        "udp://exodus.desync.com:6969/announce"
    ]

    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 20
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    /// 中文口语 → 公开索引能搜到的英文词。与服务端 BT_QUERY_ALIASES 保持一致。
    private static let aliases: [(String, String)] = [
        ("乌班图", "ubuntu"), ("海贼王", "one piece"), ("航海王", "one piece"),
        ("黑客帝国", "matrix"), ("微软", "windows"), ("安卓", "android"),
        ("苹果系统", "macos"), ("蜘蛛侠", "spider man"), ("钢铁侠", "iron man"),
        ("权游", "game of thrones"), ("权力的游戏", "game of thrones")
    ]

    static func normalize(_ query: String) -> String {
        var s = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return s }
        for (zh, en) in aliases {
            if s.contains(zh) { s = s.replacingOccurrences(of: zh, with: en) }
        }
        s = s.components(separatedBy: CharacterSet(charactersIn: "啊呀呢吧嘛哦"))
            .joined()
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: " ,-_"))
        return s.isEmpty ? query.trimmingCharacters(in: .whitespacesAndNewlines) : s
    }

    /// 并发请求 apibay + YTS，合并后按做种数排序、infohash 去重。
    func search(query: String) async throws -> (results: [BTSearchResult], keyword: String) {
        let q = Self.normalize(query)
        guard !q.isEmpty else { throw BTSearchError.emptyQuery }

        async let apibay = searchApibay(q)
        async let yts = searchYTS(q)
        let a = await apibay
        let b = await yts

        var dedup: [String: BTSearchResult] = [:]
        for item in a + b {
            let key = item.hash.isEmpty ? item.magnet : item.hash
            if let old = dedup[key], old.seeders >= item.seeders { continue }
            dedup[key] = item
        }
        let rows = dedup.values.sorted {
            if $0.seeders != $1.seeders { return $0.seeders > $1.seeders }
            return $0.size > $1.size
        }
        if rows.isEmpty { throw BTSearchError.allSourcesFailed }
        return (Array(rows.prefix(120)), q)
    }

    // MARK: - 数据源

    private func searchApibay(_ q: String) async -> [BTSearchResult] {
        var c = URLComponents(string: "https://apibay.org/q.php")!
        c.queryItems = [
            URLQueryItem(name: "q", value: q),
            URLQueryItem(name: "cat", value: "200")
        ]
        guard let url = c.url,
              let (data, response) = try? await session.data(from: url),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let items = try? JSONDecoder().decode([ApibayItem].self, from: data) else {
            return []
        }
        let placeholder = String(repeating: "0", count: 40)
        return items.compactMap { item in
            guard item.info_hash.count == 40,
                  item.info_hash != placeholder,
                  !item.name.isEmpty,
                  item.name != "No results returned" else { return nil }
            return BTSearchResult(
                hash: item.info_hash.lowercased(),
                name: item.name,
                size: Int64(item.size ?? "") ?? 0,
                seeders: Int(item.seeders ?? "") ?? 0,
                leechers: Int(item.leechers ?? "") ?? 0,
                magnet: Self.magnet(item.info_hash, item.name),
                source: "TPB"
            )
        }
    }

    private func searchYTS(_ q: String) async -> [BTSearchResult] {
        var c = URLComponents(string: "https://yts.pw/api/v2/list_movies.json")!
        c.queryItems = [
            URLQueryItem(name: "query_term", value: q),
            URLQueryItem(name: "limit", value: "20")
        ]
        guard let url = c.url,
              let (data, response) = try? await session.data(from: url),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let payload = try? JSONDecoder().decode(YTSPayload.self, from: data) else {
            return []
        }
        var rows: [BTSearchResult] = []
        for movie in payload.data?.movies ?? [] {
            for t in movie.torrents ?? [] {
                let h = t.hash?.lowercased() ?? ""
                guard h.count == 40 else { continue }
                let quality = t.quality ?? ""
                let name = [movie.title, quality].compactMap { $0 }.joined(separator: " ")
                rows.append(BTSearchResult(
                    hash: h,
                    name: name,
                size: t.sizeBytes ?? 0,
                seeders: t.seeds ?? 0,
                leechers: t.peers ?? 0,
                    magnet: Self.magnet(h, name),
                    source: "YTS"
                ))
            }
        }
        return rows
    }

    private static func magnet(_ hash: String, _ name: String) -> String {
        let dn = name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? name
        var m = "magnet:?xt=urn:btih:\(hash)&dn=\(dn)"
        for t in trackers {
            let tr = t.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? t
            m += "&tr=\(tr)"
        }
        return m
    }
}

private struct ApibayItem: Decodable {
    let name: String
    let info_hash: String
    let seeders: String?
    let leechers: String?
    let size: String?
}

private struct YTSPayload: Decodable {
    let data: YTSData?
}

private struct YTSData: Decodable {
    let movies: [YTSMovie]?
}

private struct YTSMovie: Decodable {
    let title: String?
    let torrents: [YTSTorrent]?
}

private struct YTSTorrent: Decodable {
    let hash: String?
    let quality: String?
    let sizeBytes: Int64?
    let seeds: Int?
    let peers: Int?

    enum CodingKeys: String, CodingKey {
        case hash, quality, seeds, peers
        case sizeBytes = "size_bytes"
    }
}
