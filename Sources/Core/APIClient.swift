import Foundation

enum APIError: LocalizedError {
    case invalidURL
    case network
    case http(Int)
    case server(String)
    case decoding

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "服务地址无效"
        case .network:
            return "无法连接 192.168.1.28:8777。请确认电脑已运行 start.sh、手机与电脑在同一 Wi-Fi，并在系统设置中允许本 App 访问本地网络"
        case let .http(code):
            return "服务返回 HTTP \(code)"
        case let .server(message):
            return message
        case .decoding:
            return "服务返回的数据无法解析"
        }
    }
}

struct APIClient {
    static let shared = APIClient()

    /// 固定连接家里这台电脑的局域网服务，不提供地址设置。
    static let serverAddress = "http://192.168.1.28:8777"

    let baseURL: URL
    private let session: URLSession
    private let decoder = JSONDecoder()

    init() {
        baseURL = URL(string: Self.serverAddress)!
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 90
        configuration.waitsForConnectivity = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: configuration)
    }

    // MARK: - 对外接口

    func serverStatus() async throws -> ServerStatus {
        let (data, code) = try await perform("GET", url: url("api/status"), timeout: 10)
        if (code == 200 || code == 503),
           let value = try? decoder.decode(ServerStatus.self, from: data) {
            return value
        }
        throw error(from: data, code: code)
    }

    func search(query: String, type: String) async throws -> SearchResponse {
        var components = URLComponents(url: url("api/search"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "type", value: type)
        ]
        guard let searchURL = components?.url else { throw APIError.invalidURL }
        return try await get(searchURL, timeout: 60)
    }

    func downloads() async throws -> DownloadsResponse {
        try await get(url("api/downloads"), timeout: 20)
    }

    func addDownload(hash: String, name: String, size: Int64) async throws -> AddDownloadResponse {
        try await post(
            url("api/download"),
            body: ["hash": hash, "name": name, "size": size],
            timeout: 25
        )
    }

    func taskAction(hash: String, action: String) async throws -> SimpleResponse {
        try await post(url("api/task/\(hash.lowercased())/\(action)"), body: nil, timeout: 15)
    }

    func clearCompleted() async throws -> SimpleResponse {
        try await post(url("api/clear-completed"), body: nil, timeout: 15)
    }

    func deleteAllDownloads() async throws -> DeleteAllResponse {
        try await request("DELETE", url: url("api/downloads"), timeout: 25)
    }

    func library() async throws -> LibraryResponse {
        try await get(url("api/library"), timeout: 20)
    }

    func deleteLibrary(name: String) async throws -> SimpleResponse {
        try await post(url("libdelete").appendingPathComponent(name), body: nil, timeout: 20)
    }

    func previewInfo(hash: String) async throws -> PreviewInfo {
        try await get(url("api/preview-info/\(hash.lowercased())"), timeout: 15)
    }

    func playOnComputer(name: String) async throws -> SimpleResponse {
        try await post(url("api/play"), body: ["name": name], timeout: 20)
    }

    func openOnComputer(name: String) async throws -> SimpleResponse {
        try await post(url("api/open"), body: ["name": name], timeout: 20)
    }

    func openOnComputer(dir: String) async throws -> SimpleResponse {
        try await post(url("api/open"), body: ["dir": dir], timeout: 20)
    }

    func extractOnComputer(name: String) async throws -> ExtractResponse {
        try await post(url("api/extract"), body: ["name": name], timeout: 30)
    }

    func streamURL(hash: String) -> URL {
        url("stream/\(hash.lowercased())")
    }

    func libraryStreamURL(name: String) -> URL {
        url("libstream").appendingPathComponent(name)
    }

    // MARK: - 内部实现

    private func url(_ path: String) -> URL {
        path.split(separator: "/").reduce(baseURL) { partial, component in
            partial.appendingPathComponent(String(component))
        }
    }

    private func perform(
        _ method: String,
        url: URL,
        body: [String: Any]? = nil,
        timeout: TimeInterval
    ) async throws -> (Data, Int) {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        do {
            let (data, response) = try await session.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            return (data, code)
        } catch {
            throw APIError.network
        }
    }

    private func get<T: Decodable>(_ url: URL, timeout: TimeInterval) async throws -> T {
        let (data, code) = try await perform("GET", url: url, timeout: timeout)
        return try decode(data, code: code)
    }

    private func post<T: Decodable>(
        _ url: URL,
        body: [String: Any]?,
        timeout: TimeInterval
    ) async throws -> T {
        let (data, code) = try await perform("POST", url: url, body: body, timeout: timeout)
        return try decode(data, code: code)
    }

    private func request<T: Decodable>(
        _ method: String,
        url: URL,
        timeout: TimeInterval
    ) async throws -> T {
        let (data, code) = try await perform(method, url: url, timeout: timeout)
        return try decode(data, code: code)
    }

    private func decode<T: Decodable>(_ data: Data, code: Int) throws -> T {
        guard (200..<300).contains(code) else {
            throw error(from: data, code: code)
        }
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw APIError.decoding
        }
    }

    private func error(from data: Data, code: Int) -> APIError {
        if let body = try? decoder.decode(ErrorBody.self, from: data),
           let message = body.error,
           !message.isEmpty {
            return .server(message)
        }
        return .http(code)
    }

    private struct ErrorBody: Decodable {
        let error: String?
    }
}
