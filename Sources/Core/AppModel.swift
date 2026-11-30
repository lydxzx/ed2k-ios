import Foundation
import Observation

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

    var toast: String?
    var playerItem: PlayerItem?

    private var toastTask: Task<Void, Never>?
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
        await refreshStatus()
        await refreshDownloads()
        await refreshLibrary()
    }

    func refreshAll() async {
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

        do {
            let response = try await api.library()
            libraryFiles = response.files
            libraryDirs = response.dirs
            libraryWarning = response.warning
            libraryError = nil
        } catch {
            libraryError = error.localizedDescription
        }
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
