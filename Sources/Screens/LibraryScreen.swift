import SwiftUI

@MainActor
struct LibraryScreen: View {
    @Environment(AppModel.self) private var model

    @State private var pendingDelete: LibraryFile?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                header

                if let dir = model.extractedDir {
                    extractBanner(dir)
                }

                if let warning = model.libraryWarning, !warning.isEmpty {
                    ErrorBanner(text: warning)
                }

                if let error = model.libraryError {
                    ErrorBanner(text: error) {
                        Task { await model.refreshLibrary() }
                    }
                }

                if model.libraryFiles.isEmpty && model.libraryError == nil {
                    EmptyStateView(
                        icon: "folder",
                        title: "文件库为空",
                        subtitle: "下载完成的文件会自动出现在这里"
                    )
                } else {
                    ForEach(model.libraryFiles) { file in
                        fileCard(file)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .background(Theme.background)
        .refreshable {
            await model.refreshLibrary()
        }
        .alert(
            "删除文件？",
            isPresented: isDeleteAlertPresented,
            presenting: pendingDelete
        ) { file in
            Button("删除", role: .destructive) {
                Task { await model.deleteLibrary(file) }
                pendingDelete = nil
            }
            Button("取消", role: .cancel) {
                pendingDelete = nil
            }
        } message: { file in
            Text("「\(file.name)」\n此操作不可恢复。")
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("已完成 \(model.libraryFiles.count) 个文件")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text(model.libraryDirs.isEmpty ? "文件目录未就绪" : model.libraryDirs.joined(separator: "、"))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
            }
            Spacer(minLength: 4)
            Button {
                Task { await model.refreshLibrary() }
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

    private func extractBanner(_ dir: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "archivebox")
                .font(.system(size: 16))
                .foregroundStyle(Theme.play)
            VStack(alignment: .leading, spacing: 3) {
                Text("电脑已开始解压")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text(dir)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
            }
            Spacer(minLength: 4)
            Button("打开目录") {
                Task { await model.openOnComputer(dir: dir) }
            }
            .buttonStyle(OutlineButtonStyle(compact: true))

            Button {
                model.extractedDir = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
        }
        .cardStyle()
    }

    private func fileCard(_ file: LibraryFile) -> some View {
        let visual = FileVisual.of(file.name)
        let ext = MediaType.ext(file.name)
        let isArchive = MediaType.archiveExtensions.contains(ext)
        let isImage = MediaType.imageExtensions.contains(ext)
        let isDoc = ["pdf", "epub", "txt", "doc", "docx"].contains(ext)
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: visual.symbol)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(visual.color)
                .frame(width: 38, height: 38)
                .background(visual.color.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                ClampedName(text: file.name)

                HStack(spacing: 10) {
                    Text(Fmt.bytes(file.size))
                    Text(Fmt.date(file.mtime))
                    Text(extLabel(file.ext))
                }
                .font(.system(size: 11))
                .foregroundStyle(Theme.muted)

                HStack(spacing: 8) {
                    if file.video {
                        Button("播放") {
                            model.playLibrary(file)
                        }
                        .buttonStyle(FilledButtonStyle(color: Theme.play, compact: true))
                    } else if isArchive {
                        Button("电脑解压") {
                            Task { await model.extract(file) }
                        }
                        .buttonStyle(FilledButtonStyle(color: Theme.play, compact: true))
                    } else if isImage || isDoc {
                        Button(isImage ? "查看" : "预览") {
                            Task { await model.previewOnPhone(file) }
                        }
                        .buttonStyle(FilledButtonStyle(color: Theme.accent, compact: true))
                    } else {
                        Button("打开") {
                            Task { await model.openOnPhone(file) }
                        }
                        .buttonStyle(FilledButtonStyle(color: Theme.accent, compact: true))
                    }

                    Menu {
                        if isImage || isDoc {
                            Button("下载后分享") {
                                Task { await model.openOnPhone(file) }
                            }
                        } else {
                            Button("下载到手机") {
                                Task { await model.openOnPhone(file) }
                            }
                        }
                        Button("在电脑打开") {
                            Task { await model.openOnComputer(file) }
                        }
                        if file.video {
                            Button("在电脑播放") {
                                Task { await model.playOnComputer(file) }
                            }
                        }
                        if isArchive {
                            Button("在电脑解压") {
                                Task { await model.extract(file) }
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(Theme.muted)
                            .frame(width: 36, height: 36)
                            .background(Theme.soft)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)

                    Spacer(minLength: 4)

                    Button("删除") {
                        pendingDelete = file
                    }
                    .buttonStyle(FilledButtonStyle(color: Theme.danger, compact: true))
                }
            }
        }
        .cardStyle()
    }

    private func extLabel(_ ext: String) -> String {
        let value = ext.hasPrefix(".") ? String(ext.dropFirst()) : ext
        return value.uppercased()
    }

    private var isDeleteAlertPresented: Binding<Bool> {
        Binding(
            get: { pendingDelete != nil },
            set: { newValue in
                if !newValue {
                    pendingDelete = nil
                }
            }
        )
    }
}
