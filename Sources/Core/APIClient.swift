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
            return "无法连接服务。请确认：电脑已运行 start.sh，或在外出时允许 App 使用蜂窝网络"
        case let .http(code):
            return "服务返回 HTTP \(code)"
        case let .server(message):
            return message
        case .decoding:
            return "服务返回的数据无法解析"
        }
    }
}

final class APIClient {
    static let shared = APIClient()

    private let session: URLSession
    private let decoder = JSONDecoder()

    /// 当前选中的端点索引：0=局域网，1=花生壳（外网）。
    private var endpointIndex = 0
    private let lock = NSLock()

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 90
        configuration.waitsForConnectivity = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        // 外网 HTTPS 用自签证书 + pinning；局域网 HTTP 不走认证挑战，互不影响。
        session = URLSession(configuration: configuration,
                             delegate: TLSPinningDelegate.shared,
                             delegateQueue: nil)
    }

    // MARK: - 端点选择

    private var baseURL: URL {
        let endpoints = SecretConfig.endpoints
        return endpoints[min(endpointIndex, endpoints.count - 1)]
    }

    /// 探测所有端点，选中第一个可用的：局域网优先，其次花生壳。
    /// 在 App 启动时调用一次；之后每次网络失败会自动切换。
    func detectServer() async {
        let endpoints = SecretConfig.endpoints
        for index in endpoints.indices {
            if await reachable(endpoints[index]) {
                lock.lock(); endpointIndex = index; lock.unlock()
                return
            }
        }
    }

    private func reachable(_ base: URL) async -> Bool {
        var request = URLRequest(url: base.appendingPathComponent("api/health"))
        request.timeoutInterval = 4
        request.setValue(SecretConfig.accessToken, forHTTPHeaderField: "X-ED2K-Token")
        do {
            let (_, response) = try await session.data(for: request)
            return (response as? HTTPURLResponse)?.statusCode == 200
        } catch {
            return false
        }
    }

    /// 网络失败时切换到下一个端点，返回是否发生切换。
    private func switchEndpointIfNeeded() -> Bool {
        let count = SecretConfig.endpoints.count
        guard count > 1 else { return false }
        lock.lock()
        let next = (endpointIndex + 1) % count
        endpointIndex = next
        lock.unlock()
        return true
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

    func library(dir: String = "") async throws -> LibraryResponse {
        var components = URLComponents(url: url("api/library"), resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "dir", value: dir)]
        guard let libraryURL = components?.url else { throw APIError.invalidURL }
        return try await get(libraryURL, timeout: 20)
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

    /// 带证书固定的下载会话，供"打开到手机"等大文件传输使用。
    func downloadSession() -> URLSession { session }

    /// 播放器 URL：附加 token 查询参数（AVPlayer 无法设置自定义 header）。
    func streamURL(hash: String) -> URL {
        SecretConfig.authed(url("stream/\(hash.lowercased())"))
    }

    func libraryStreamURL(name: String) -> URL {
        SecretConfig.authed(url("libstream").appendingPathComponent(name))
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
        timeout: TimeInterval,
        allowRetry: Bool = true
    ) async throws -> (Data, Int) {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(SecretConfig.accessToken, forHTTPHeaderField: "X-ED2K-Token")

        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        do {
            let (data, response) = try await session.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            return (data, code)
        } catch {
            // 网络层失败：切到另一个端点重试一次（局域网断网时自动走花生壳）
            if allowRetry, switchEndpointIfNeeded() {
                return try await perform(method, url: url, body: body, timeout: timeout, allowRetry: false)
            }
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
