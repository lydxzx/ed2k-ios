import SwiftUI

@MainActor
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var model = model

        VStack(spacing: 0) {
            StatusHeader()
            TabHeader()

            Group {
                switch model.selectedTab {
                case .search:
                    SearchScreen()
                case .downloads:
                    DownloadsScreen()
                case .library:
                    LibraryScreen()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.background.ignoresSafeArea())
        .overlay(alignment: .bottom) {
            if let toast = model.toast {
                ToastView(text: toast)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(.easeInOut(duration: 0.18), value: model.toast)
        .fullScreenCover(item: $model.playerItem) { item in
            PlayerScreen(item: item)
        }
        .sheet(item: $model.shareItem) { item in
            ShareSheet(items: [item.url])
        }
        .sheet(item: $model.quickLookItem) { item in
            QuickLookScreen(item: item)
        }
        .task {
            await model.bootstrap()
        }
        .task {
            await model.pollDownloads()
        }
        .task {
            await model.pollStatus()
        }
        .task {
            await model.pollLibrary()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await model.refreshAll() }
            }
        }
    }
}

@MainActor
struct StatusHeader: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(dotColor)
                .frame(width: 8, height: 8)

            Text(model.statusTitle)
                .font(.system(size: 12))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Spacer(minLength: 4)

            Text("↓ \(Fmt.speed(model.totalSpeed))")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .fixedSize()

            Text("源 \(model.totalSources)")
                .font(.system(size: 12))
                .foregroundStyle(Theme.muted)
                .fixedSize()

            if model.statusError != nil {
                Button {
                    Task { await model.refreshStatus() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.warn)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("重试连接")
            }

            Button {
                model.autoRefresh.toggle()
            } label: {
                Image(systemName: model.autoRefresh ? "arrow.triangle.2.circlepath" : "pause.circle")
                    .font(.system(size: 15))
                    .foregroundStyle(model.autoRefresh ? Theme.accent : Theme.muted)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(model.autoRefresh ? "暂停实时刷新" : "开启实时刷新")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Theme.card)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.line).frame(height: 1)
        }
    }

    private var dotColor: Color {
        if model.status?.ready == true {
            return Theme.ok
        }
        if model.statusError != nil {
            return Theme.danger
        }
        return Theme.muted
    }
}

@MainActor
struct TabHeader: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                Button {
                    model.selectedTab = tab
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 13))
                        Text(tab.title)
                            .font(.system(size: 14, weight: model.selectedTab == tab ? .semibold : .regular))

                        if let count = badgeCount(for: tab), count > 0 {
                            Text("\(count)")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 5)
                                .frame(minWidth: 16, minHeight: 16)
                                .background(Theme.danger)
                                .clipShape(Capsule())
                        }
                    }
                    .foregroundStyle(model.selectedTab == tab ? Theme.accent : Theme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .overlay(alignment: .bottom) {
                        Rectangle()
                            .fill(model.selectedTab == tab ? Theme.accent : Color.clear)
                            .frame(height: 2)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .background(Theme.background)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.line).frame(height: 1)
        }
    }

    private func badgeCount(for tab: AppTab) -> Int? {
        switch tab {
        case .search:
            return nil
        case .downloads:
            return model.tasks.count
        case .library:
            return model.libraryFiles.count
        }
    }
}
