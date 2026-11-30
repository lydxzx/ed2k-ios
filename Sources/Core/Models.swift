import Foundation

enum AppTab: String, CaseIterable, Identifiable {
    case search
    case downloads
    case library

    var id: String { rawValue }

    var title: String {
        switch self {
        case .search: return "搜索"
        case .downloads: return "下载管理"
        case .library: return "文件库"
        }
    }

    var icon: String {
        switch self {
        case .search: return "magnifyingglass"
        case .downloads: return "arrow.down.circle"
        case .library: return "folder"
        }
    }
}

struct PlayerItem: Identifiable {
    let id = UUID()
    let url: URL
    let title: String
    let detail: String
}

struct ServerStatus: Decodable {
    let ed2k: String
    let kad: String
    let ready: Bool
}

struct SearchResponse: Decodable {
    let keyword: String
    let type: String
    let count: Int
    let results: [SearchResult]
}

struct SearchResult: Decodable, Identifiable, Equatable {
    let hash: String
    let name: String
    let size: Int64
    let sources: Int

    var id: String { hash.uppercased() + "|" + name }
}

struct DownloadsResponse: Decodable {
    let raw: [String]?
    let tasks: [DownloadTask]
}

struct DownloadTask: Decodable, Identifiable, Equatable {
    let hash: String
    let name: String
    let size: Int64
    let transferred: Int64
    let speed: Double
    let percent: Double
    let status: String
    let srcTotal: Int
    let srcOn: Int
    let priority: String
    let ed2kLink: String

    var id: String { hash }

    enum CodingKeys: String, CodingKey {
        case hash, name, size, transferred, speed, percent, status, priority
        case srcTotal = "src_total"
        case srcOn = "src_on"
        case ed2kLink = "ed2k_link"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        hash = try container.decode(String.self, forKey: .hash)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? hash
        size = try container.decodeIfPresent(Int64.self, forKey: .size) ?? 0
        transferred = try container.decodeIfPresent(Int64.self, forKey: .transferred) ?? 0
        speed = try container.decodeIfPresent(Double.self, forKey: .speed) ?? 0
        percent = try container.decodeIfPresent(Double.self, forKey: .percent) ?? 0
        status = try container.decodeIfPresent(String.self, forKey: .status) ?? "?"
        srcTotal = try container.decodeIfPresent(Int.self, forKey: .srcTotal) ?? 0
        srcOn = try container.decodeIfPresent(Int.self, forKey: .srcOn) ?? 0
        priority = try container.decodeIfPresent(String.self, forKey: .priority) ?? "normal"
        ed2kLink = try container.decodeIfPresent(String.self, forKey: .ed2kLink) ?? ""
    }
}

struct LibraryResponse: Decodable {
    let dirs: [String]
    let files: [LibraryFile]
    let warning: String?
}

struct LibraryFile: Decodable, Identifiable, Equatable {
    let name: String
    let dir: String
    let size: Int64
    let mtime: Int64
    let video: Bool
    let native: Bool
    let ext: String

    var id: String { name }
}

struct AddDownloadResponse: Decodable {
    let ok: Bool
    let link: String?
    let output: String?
    let error: String?
}

struct SimpleResponse: Decodable {
    let ok: Bool
    let error: String?
}

struct DeleteAllResponse: Decodable {
    let ok: Bool
    let deleted: Int?
    let total: Int?
    let error: String?
}

struct PreviewInfo: Decodable {
    let ok: Bool
    let native: Bool?
    let watchURL: String?
    let name: String?
    let percent: Double?
    let ready: Bool?
    let error: String?

    enum CodingKeys: String, CodingKey {
        case ok, native, name, percent, ready, error
        case watchURL = "watch_url"
    }
}

enum MediaType {
    static let videoExtensions: Set<String> = [
        "mp4", "m4v", "mov", "webm", "mkv", "avi", "ts",
        "wmv", "flv", "rmvb", "rm", "mpg", "mpeg"
    ]

    static let audioExtensions: Set<String> = ["mp3", "flac", "wav", "m4a", "ape", "ogg", "aac"]
    static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "gif", "bmp", "webp"]
    static let archiveExtensions: Set<String> = ["zip", "rar", "7z", "tar", "gz"]
    static let discExtensions: Set<String> = ["iso", "bin"]

    static func ext(_ name: String) -> String {
        (name as NSString).pathExtension.lowercased()
    }

    static func isVideo(_ name: String) -> Bool {
        videoExtensions.contains(ext(name))
    }
}
