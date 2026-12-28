import Foundation
import Observation
import UIKit

@MainActor
@Observable
final class AppModel {
    let api = APIClient.shared

    var selectedTab: AppTab = .search
    var autoRefresh = true

    var status: ServerStatus?
    var statusError: String?
    var tasks: [DownloadTask] = []
    var tasksError: String?
    var libraryFiles: [LibraryFile] = []
    var libraryDirs: [String] = []
    var libraryWarning: String?
    var libraryError: String?
    /// 当前浏览的文件库相对目录（空串=根目录）
    var libraryPath = ""

    var libraryPathParts: [(title: String, path: String)] {
        var parts: [(title: String, path: String)] = [("文件库", "")]
        guard !libraryPath.isEmpty else { return parts }
        var acc = ""
        for seg in libraryPath.split(separator: "/").map(String.init) {
            acc = acc.isEmpty ? seg : "\(acc)/\(seg)"
            parts.append((seg, acc))
        }
        return parts
    }

    var searchQuery = ""
    var searchScope: SearchScope = .global
    /// 搜索来源：家里电脑（eD2k）或手机直连公开 BT 站点。
    var searchNetwork: SearchNetwork = .ed2k
    var searchResults: [SearchResult] = []
    var searchKeyword = ""
    var isSearching = false
    var searchError: String?
    var searchFilter = ""
    var searchSort: SearchSort = .sources
    var searchPage = 1

    var btResults: [BTSearchResult] = []
    var btKeyword = ""
    var isBTSearching = false
    var btSearchError: String?

    var toast: String?
    var playerItem: PlayerItem?
    var shareItem: ShareItem?
    var quickLookItem: QuickLookItem?
    var extractedDir: String?

    private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    private var isRefreshingDownloads = false
    private var isRefreshingLibrary = false

    var statusTitle: String {
        if let status {
            if status.ready {
                let base = status.ed2k.contains("HighID") ? "eD2k HighID" : "eD2k 已连接"
                return "\(base) · \(status.kad)"
            }
            return status.ed2k
        }
        return statusError == nil ? "检查连接…" : "服务不可达"
    }

    var statusOK: Bool { status?.ready == true }

    var totalSpeed: Double {
        tasks.reduce(0) { $0 + $1.speed }
    }

    var totalSources: Int {
        tasks.reduce(0) { $0 + $1.srcTotal }
    }

    var averageProgress: Double {
        guard !tasks.isEmpty else { return 0 }
        return tasks.reduce(0) { $0 + $1.percent } / Double(tasks.count)
    }

    func bootstrap() async {
        // 先探测可用端点：局域网优先，失败自动切到花生壳域名（外出场景）
        await api.detectServer()
        await refreshStatus()
        await refreshDownloads()
        await refreshLibrary()
    }

    func refreshAll() async {
        // 网络可能已从 Wi-Fi 切到 4G（或反之），重新探测可用端点
        await api.detectServer()
        await refreshStatus()
        await refreshDownloads()
        await refreshLibrary()
    }

    func refreshStatus() async {
        do {
            let value = try await api.serverStatus()
            status = value
            statusError = nil
        } catch {
            status = nil
            statusError = error.localizedDescription
        }
    }

    func refreshDownloads() async {
        guard !isRefreshingDownloads else { return }
        isRefreshingDownloads = true
        defer { isRefreshingDownloads = false }

        do {
            let response = try await api.downloads()
            tasks = response.tasks
            tasksError = nil
        } catch {
            tasksError = error.localizedDescription
        }
    }

    func refreshLibrary() async {
        guard !isRefreshingLibrary else { return }
        isRefreshingLibrary = true
        defer { isRefreshingLibrary = false }

        let path = libraryPath
        do {
            let response = try await api.library(dir: path)
            guard path == libraryPath else { return }
            libraryFiles = response.items
            libraryDirs = response.dirs
            libraryWarning = response.warning
            libraryError = nil
        } catch {
            guard path == libraryPath else { return }
            libraryError = error.localizedDescription
        }
    }

    func enterLibraryDir(_ file: LibraryFile) {
        guard file.isDir else { return }
        libraryPath = file.name
        libraryError = nil
        Task { await refreshLibrary() }
    }

    func navigateLibrary(to path: String) {
        libraryPath = path
        libraryError = nil
        Task { await refreshLibrary() }
    }

    func goLibraryParent() {
        guard !libraryPath.isEmpty else { return }
        let parts = libraryPath.split(separator: "/")
        let parent = parts.count > 1 ? parts.dropLast().joined(separator: "/") : ""
        navigateLibrary(to: parent)
    }

    func pollDownloads() async {
        while !Task.isCancelled {
            do {
                try await Task.sleep(nanoseconds: 2_000_000_000)
            } catch {
                return
            }
            if autoRefresh {
                await refreshDownloads()
            }
        }
    }

    func pollStatus() async {
        while !Task.isCancelled {
            do {
                try await Task.sleep(nanoseconds: 15_000_000_000)
            } catch {
                return
            }
            await refreshStatus()
        }
    }

    func pollLibrary() async {
        while !Task.isCancelled {
            do {
                try await Task.sleep(nanoseconds: 30_000_000_000)
            } catch {
                return
            }
            if autoRefresh {
                await refreshLibrary()
            }
        }
    }

    // MARK: - 搜索

    func startSearch() {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isSearching, !isBTSearching else { return }

        searchTask?.cancel()
        searchError = nil
        btSearchError = nil
        searchPage = 1

        switch searchNetwork {
        case .ed2k:
            isSearching = true
            searchResults = []
            searchKeyword = ""
            btResults = []
            btKeyword = ""
            searchTask = Task { @MainActor in
                do {
                    let response = try await self.api.search(query: trimmed, type: self.searchScope.rawValue)
                    guard !Task.isCancelled else { return }
                    self.searchResults = response.results
                    self.searchKeyword = response.keyword
                } catch {
                    guard !Task.isCancelled else { return }
                    self.searchError = error.localizedDescription
                }
                self.isSearching = false
            }
        case .bt:
            isBTSearching = true
            btResults = []
            btKeyword = ""
            searchResults = []
            searchKeyword = ""
            searchTask = Task { @MainActor in
                do {
                    let (results, keyword) = try await BTSearchClient.shared.search(query: trimmed)
                    guard !Task.isCancelled else { return }
                    self.btResults = results
                    self.btKeyword = keyword
                } catch {
                    guard !Task.isCancelled else { return }
                    self.btSearchError = error.localizedDescription
                }
                self.isBTSearching = false
            }
        }
    }

    func copyMagnet(_ result: BTSearchResult) {
        UIPasteboard.general.string = result.magnet
        showToast("磁力链接已复制，可粘贴到 BT 下载工具")
    }

    func shareMagnet(_ result: BTSearchResult) {
        guard let url = URL(string: result.magnet) else { return }
        shareItem = ShareItem(url: url)
    }

    // MARK: - 搜索 → 下载

    func addDownload(_ result: SearchResult) async {
        do {
            let response = try await api.addDownload(
                hash: result.hash,
                name: result.name,
                size: result.size
            )
            if response.ok {
                selectedTab = .downloads
                showToast("已加入下载队列")
                await refreshDownloads()
            } else {
                showToast("添加失败：\(short(response.error ?? response.output ?? "未知错误"))")
            }
        } catch {
            showToast("添加失败：\(error.localizedDescription)")
        }
    }

    // MARK: - 下载任务操作

    func taskAction(_ action: String, task: DownloadTask) async {
        do {
            let response = try await api.taskAction(hash: task.hash, action: action)
            if response.ok {
                showToast(actionMessage(action))
                await refreshDownloads()
            } else {
                showToast(short(response.error ?? "操作失败"))
            }
        } catch {
            showToast("操作失败：\(error.localizedDescription)")
        }
    }

    func clearCompleted() async {
        do {
            let response = try await api.clearCompleted()
            showToast(response.ok ? "已清理已完成任务" : short(response.error ?? "清理失败"))
            await refreshDownloads()
        } catch {
            showToast("清理失败：\(error.localizedDescription)")
        }
    }

    func clearAll() async {
        do {
            let response = try await api.deleteAllDownloads()
            if response.ok {
                showToast("已清空下载队列（\(response.deleted ?? 0) 个）")
            } else {
                showToast(short(response.error ?? "清空失败"))
            }
            await refreshDownloads()
        } catch {
            showToast("清空失败：\(error.localizedDescription)")
        }
    }

    // MARK: - 文件库

    func playLibrary(_ file: LibraryFile) {
        guard file.video else {
            showToast("不是视频文件")
            return
        }
        openPlayer(
            url: api.libraryStreamURL(name: file.name),
            title: file.name,
            detail: "文件库 · \(Fmt.bytes(file.size))"
        )
    }

    func deleteLibrary(_ file: LibraryFile) async {
        do {
            let response = try await api.deleteLibrary(name: file.name)
            showToast(response.ok ? "已删除" : short(response.error ?? "删除失败"))
            await refreshLibrary()
        } catch {
            showToast("删除失败：\(error.localizedDescription)")
        }
    }

    /// 把文件下载到手机临时目录，再交给系统分享面板（WPS、文件、Quick Look 等）
    func openOnPhone(_ file: LibraryFile) async {
        showToast("正在下载到手机…")
        if let url = try? await downloadLibraryFile(file) {
            shareItem = ShareItem(url: url)
        } else {
            showToast("下载失败，请稍后重试")
        }
    }

    /// 下载文件库文件到手机临时目录（带子路径，文件名冲突时保留层级）
    func downloadLibraryFile(_ file: LibraryFile) async throws -> URL {
        let safe = file.name.replacingOccurrences(of: "/", with: "_")
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent(safe)
        try? FileManager.default.removeItem(at: destination)
        let (tmp, response) = try await api.downloadSession().download(
            from: api.libraryStreamURL(name: file.name)
        )
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw APIError.http(http.statusCode)
        }
        try FileManager.default.moveItem(at: tmp, to: destination)
        return destination
    }

    /// 图片/PDF 等下载到手机后用 QuickLook 全屏预览
    func previewOnPhone(_ file: LibraryFile) async {
        showToast("正在加载…")
        do {
            let url = try await downloadLibraryFile(file)
            quickLookItem = QuickLookItem(url: url, title: file.name)
        } catch {
            showToast("加载失败：\(error.localizedDescription)")
        }
    }

    func openOnComputer(_ file: LibraryFile) async {
        do {
            let response = try await api.openOnComputer(name: file.name)
            showToast(response.ok ? "已在电脑上打开" : short(response.error ?? "打开失败"))
        } catch {
            showToast("打开失败：\(error.localizedDescription)")
        }
    }

    func openOnComputer(dir: String) async {
        do {
            let response = try await api.openOnComputer(dir: dir)
            showToast(response.ok ? "已在电脑上打开目录" : short(response.error ?? "打开失败"))
        } catch {
            showToast("打开失败：\(error.localizedDescription)")
        }
    }

    func playOnComputer(_ file: LibraryFile) async {
        do {
            let response = try await api.playOnComputer(name: file.name)
            showToast(response.ok ? "已在电脑上开始播放" : short(response.error ?? "播放失败"))
        } catch {
            showToast("播放失败：\(error.localizedDescription)")
        }
    }

    /// 压缩包交给电脑解压，不在手机上消耗性能
    func extract(_ file: LibraryFile) async {
        do {
            let response = try await api.extractOnComputer(name: file.name)
            if response.ok {
                extractedDir = response.dir
                showToast("电脑已开始解压，完成后自动刷新")
                // 解压是后台执行的，完成后新目录才会出现；分几轮延迟刷新
                await refreshLibrary()
                for delay in [5.0, 15.0, 30.0] {
                    try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                    if extractedDir == nil { break }
                    await refreshLibrary()
                }
            } else {
                showToast(short(response.error ?? "解压失败"))
            }
        } catch {
            showToast("解压失败：\(error.localizedDescription)")
        }
    }

    // MARK: - 播放

    func preview(_ task: DownloadTask) async {
        guard MediaType.isVideo(task.name) else {
            showToast("不是视频文件")
            return
        }

        do {
            let info = try await api.previewInfo(hash: task.hash)
            guard info.ok else {
                showToast(short(info.error ?? "无法播放"))
                return
            }

            if info.ready == true {
                let percent = Int(info.percent ?? task.percent)
                openPlayer(
                    url: api.streamURL(hash: task.hash),
                    title: task.name,
                    detail: "边下边播 · 已下载 \(percent)%"
                )
            } else {
                let percent = Int(info.percent ?? task.percent)
                showToast("文件头未下载完成（\(percent)%），已设为高优先级")
                _ = try? await api.taskAction(hash: task.hash, action: "high")
                await refreshDownloads()
            }
        } catch {
            showToast("预览失败：\(error.localizedDescription)")
        }
    }

    func preview(_ result: SearchResult) async {
        guard MediaType.isVideo(result.name) else {
            showToast("不是视频文件")
            return
        }
        guard let task = tasks.first(where: {
            $0.hash.caseInsensitiveCompare(result.hash) == .orderedSame
        }) else {
            showToast("请先点「下载」加入队列，等文件头就绪后再预览")
            return
        }
        await preview(task)
    }

    func openPlayer(url: URL, title: String, detail: String) {
        playerItem = PlayerItem(url: url, title: title, detail: detail)
    }

    // MARK: - 提示

    func showToast(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            guard !Task.isCancelled else { return }
            self.toast = nil
        }
    }

    private func actionMessage(_ action: String) -> String {
        switch action {
        case "pause": return "已暂停"
        case "resume": return "已恢复"
        case "high": return "已设为高优先级"
        case "normal": return "已设为普通优先级"
        case "low": return "已设为低优先级"
        case "delete": return "已删除"
        default: return "操作成功"
        }
    }

    private func short(_ text: String) -> String {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.count > 160 else { return value }
        return String(value.prefix(160)) + "…"
    }
}
