import SwiftUI

@MainActor
struct DownloadsScreen: View {
    private enum PendingAlert: Identifiable {
        case delete(DownloadTask)
        case clearAll

        var id: String {
            switch self {
            case let .delete(task): return "delete-\(task.hash)"
            case .clearAll: return "clear-all"
            }
        }
    }

    @Environment(AppModel.self) private var model

    @State private var pendingAlert: PendingAlert?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                summary
                actionRow

                if let error = model.tasksError {
                    ErrorBanner(text: error) {
                        Task { await model.refreshDownloads() }
                    }
                }

                if model.tasks.isEmpty {
                    EmptyStateView(
                        icon: "arrow.down.circle",
                        title: "队列为空",
                        subtitle: "去「搜索」页找点资源，点「下载」后会出现在这里"
                    )
                } else {
                    ForEach(model.tasks) { task in
                        taskCard(task)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .background(Theme.background)
        .refreshable {
            await model.refreshDownloads()
        }
        .alert(item: $pendingAlert) { alert in
            switch alert {
            case let .delete(task):
                return Alert(
                    title: Text("删除任务？"),
                    message: Text("「\(task.name)」\n已下载的数据也会清除。"),
                    primaryButton: .destructive(Text("删除")) {
                        Task { await model.taskAction("delete", task: task) }
                    },
                    secondaryButton: .cancel(Text("取消"))
                )
            case .clearAll:
                return Alert(
                    title: Text("清空全部下载任务？"),
                    message: Text("队列中所有任务及已下载数据都会被删除，此操作不可恢复。"),
                    primaryButton: .destructive(Text("清空")) {
                        Task { await model.clearAll() }
                    },
                    secondaryButton: .cancel(Text("取消"))
                )
            }
        }
    }

    private var summary: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("共 \(model.tasks.count) 个任务")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text("总进度 \(Fmt.percent(model.averageProgress)) · 总速度 \(Fmt.speed(model.totalSpeed)) · 源 \(model.totalSources)")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 4)
            Button {
                Task { await model.refreshDownloads() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 36, height: 36)
                    .background(Theme.card)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Theme.line, lineWidth: 1))
            }
        }
    }

    private var actionRow: some View {
        HStack(spacing: 8) {
            Button("清理已完成") {
                Task { await model.clearCompleted() }
            }
            .buttonStyle(OutlineButtonStyle(compact: true))

            Button("清空全部") {
                pendingAlert = .clearAll
            }
            .buttonStyle(OutlineButtonStyle(color: Theme.danger, compact: true))

            Spacer()
        }
    }

    private func taskCard(_ task: DownloadTask) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 8) {
                ClampedName(text: task.name)
                StatusBadge(status: task.status)
            }

            ProgressBar(value: task.percent / 100)

            HStack(spacing: 8) {
                Text("\(Fmt.percent(task.percent))（\(Fmt.bytes(task.transferred)) / \(Fmt.bytes(task.size))）")
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                Text(Fmt.speed(task.speed))
                    .foregroundStyle(Theme.accent)
            }
            .font(.system(size: 12))
            .foregroundStyle(Theme.muted)

            HStack(spacing: 8) {
                Text("源 \(task.srcOn)/\(task.srcTotal)")
                PriorityBadge(priority: task.priority)
                Spacer()
            }
            .font(.system(size: 12))
            .foregroundStyle(Theme.muted)

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 6),
                    GridItem(.flexible(), spacing: 6),
                    GridItem(.flexible(), spacing: 6)
                ],
                spacing: 6
            ) {
                if task.status == "paused" {
                    actionButton("恢复", color: Theme.muted) {
                        await model.taskAction("resume", task: task)
                    }
                } else {
                    actionButton("暂停", color: Theme.muted) {
                        await model.taskAction("pause", task: task)
                    }
                }

                actionButton("高优先", color: Theme.warn) {
                    await model.taskAction("high", task: task)
                }
                actionButton("普通", color: Theme.muted) {
                    await model.taskAction("normal", task: task)
                }
                actionButton("预览", color: Theme.play) {
                    await model.preview(task)
                }
                actionButton("删除", color: Theme.danger) {
                    pendingAlert = .delete(task)
                }
            }
        }
        .cardStyle()
    }

    private func actionButton(
        _ title: String,
        color: Color,
        action: @escaping () async -> Void
    ) -> some View {
        Button {
            Task { await action() }
        } label: {
            Text(title)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(FilledButtonStyle(color: color, compact: true))
    }

}
