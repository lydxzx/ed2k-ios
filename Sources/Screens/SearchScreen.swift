import SwiftUI

enum SearchScope: String, CaseIterable, Identifiable {
    case global
    case kad

    var id: String { rawValue }

    var title: String {
        switch self {
        case .global: return "服务器全局"
        case .kad: return "Kad 网络"
        }
    }
}

enum SearchSort: String, CaseIterable, Identifiable {
    case sources
    case sizeDescending
    case sizeAscending
    case name

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sources: return "来源数最多"
        case .sizeDescending: return "文件从大到小"
        case .sizeAscending: return "文件从小到大"
        case .name: return "按名称排序"
        }
    }
}

@MainActor
struct SearchScreen: View {
    @Environment(AppModel.self) private var model

    @State private var query = ""
    @State private var scope: SearchScope = .global
    @State private var results: [SearchResult] = []
    @State private var keyword = ""
    @State private var isSearching = false
    @State private var errorMessage: String?
    @State private var filter = ""
    @State private var sort: SearchSort = .sources
    @State private var page = 1
    @FocusState private var searchFocused: Bool

    private let pageSize = 30

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                searchBar
                scopeRow
                toolsRow
                statusLine
                resultsSection
                pager
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .background(Theme.background)
        .scrollDismissesKeyboard(.immediately)
        .onChange(of: filter) { _, _ in page = 1 }
        .onChange(of: sort) { _, _ in page = 1 }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.muted)
                TextField("输入关键词，如电影名、歌手…", text: $query)
                    .font(.system(size: 15))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .focused($searchFocused)
                    .onSubmit(runSearch)
            }
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Theme.line, lineWidth: 1)
            )

            Button(action: runSearch) {
                if isSearching {
                    ProgressView()
                        .tint(.white)
                } else {
                    Text("搜索")
                }
            }
            .buttonStyle(FilledButtonStyle(color: Theme.accent))
            .disabled(isSearching || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private var scopeRow: some View {
        HStack(spacing: 8) {
            Text("范围")
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
            ForEach(SearchScope.allCases) { option in
                Button {
                    scope = option
                } label: {
                    Text(option.title)
                        .font(.system(size: 13, weight: scope == option ? .semibold : .regular))
                        .foregroundStyle(scope == option ? Theme.accent : Theme.muted)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(scope == option ? Theme.accent.opacity(0.12) : Theme.card)
                        .clipShape(Capsule())
                        .overlay(
                            Capsule().stroke(
                                scope == option ? Theme.accent.opacity(0.45) : Theme.line,
                                lineWidth: 1
                            )
                        )
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
    }

    private var toolsRow: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "line.3.horizontal.decrease.circle")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
                TextField("筛选当前结果", text: $filter)
                    .font(.system(size: 13))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            .padding(.horizontal, 10)
            .frame(height: 38)
            .background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(Theme.line, lineWidth: 1)
            )

            Menu {
                ForEach(SearchSort.allCases) { option in
                    Button {
                        sort = option
                    } label: {
                        if sort == option {
                            Label(option.title, systemImage: "checkmark")
                        } else {
                            Text(option.title)
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 12))
                    Text(sort.title)
                        .font(.system(size: 13))
                        .lineLimit(1)
                }
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 10)
                .frame(height: 38)
                .background(Theme.card)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(Theme.line, lineWidth: 1)
                )
            }
        }
    }

    @ViewBuilder
    private var statusLine: some View {
        if isSearching {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("正在搜索「\(query.trimmingCharacters(in: .whitespacesAndNewlines))」…约 10–20 秒")
            }
            .font(.system(size: 13))
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if !keyword.isEmpty {
            Text("「\(keyword)」· \(results.count) 条结果")
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text("搜索电驴网络（服务器全局或 Kad）")
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var resultsSection: some View {
        if isSearching {
            EmptyStateView(
                icon: "magnifyingglass",
                title: "正在搜索",
                subtitle: "服务器需要 10–20 秒从 eD2k 网络收集结果"
            )
        } else if let errorMessage {
            EmptyStateView(
                icon: "exclamationmark.triangle",
                title: "搜索失败",
                subtitle: errorMessage
            )
        } else if results.isEmpty {
            EmptyStateView(
                icon: "magnifyingglass",
                title: keyword.isEmpty ? "输入关键词开始搜索" : "没有搜索结果",
                subtitle: keyword.isEmpty
                    ? "支持中文、英文关键词；冷门老资源可能已经无源"
                    : "换个关键词，或切换到 Kad 网络再试"
            )
        } else if filteredResults.isEmpty {
            EmptyStateView(
                icon: "line.3.horizontal.decrease.circle",
                title: "没有匹配项",
                subtitle: "清除筛选条件试试"
            )
        } else {
            ForEach(pagedResults) { result in
                resultCard(result)
            }
        }
    }

    @ViewBuilder
    private var pager: some View {
        if !isSearching, errorMessage == nil, filteredResults.count > pageSize {
            HStack(spacing: 14) {
                Button("上一页") {
                    page = max(1, currentPage - 1)
                }
                .buttonStyle(OutlineButtonStyle(compact: true))
                .disabled(currentPage <= 1)

                Text("\(currentPage) / \(pageCount) 页")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)

                Button("下一页") {
                    page = min(pageCount, currentPage + 1)
                }
                .buttonStyle(OutlineButtonStyle(compact: true))
                .disabled(currentPage >= pageCount)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
        }
    }

    private func resultCard(_ result: SearchResult) -> some View {
        let visual = FileVisual.of(result.name)
        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 8) {
                TypeBadge(text: visual.label, color: visual.color)
                ClampedName(text: result.name)
            }
            HStack(spacing: 8) {
                Text(Fmt.bytes(result.size))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.play)
                SourceBadge(count: result.sources)
                Spacer(minLength: 4)
                Button("下载") {
                    Task { await model.addDownload(result) }
                }
                .buttonStyle(FilledButtonStyle(color: Theme.danger, compact: true))

                if MediaType.isVideo(result.name) {
                    Button("预览") {
                        Task { await model.preview(result) }
                    }
                    .buttonStyle(FilledButtonStyle(color: Theme.play, compact: true))
                }
            }
        }
        .cardStyle()
    }

    private var filteredResults: [SearchResult] {
        let needle = filter.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = needle.isEmpty
            ? results
            : results.filter { $0.name.localizedCaseInsensitiveContains(needle) }

        switch sort {
        case .sources:
            return base.sorted { lhs, rhs in
                if lhs.sources == rhs.sources {
                    return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
                }
                return lhs.sources > rhs.sources
            }
        case .sizeDescending:
            return base.sorted { $0.size > $1.size }
        case .sizeAscending:
            return base.sorted { $0.size < $1.size }
        case .name:
            return base.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
    }

    private var pageCount: Int {
        max(1, (filteredResults.count + pageSize - 1) / pageSize)
    }

    private var currentPage: Int {
        min(max(page, 1), pageCount)
    }

    private var pagedResults: ArraySlice<SearchResult> {
        let start = (currentPage - 1) * pageSize
        guard start < filteredResults.count else {
            return filteredResults[0..<0]
        }
        let end = min(start + pageSize, filteredResults.count)
        return filteredResults[start..<end]
    }

    private func runSearch() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isSearching else { return }

        searchFocused = false
        isSearching = true
        errorMessage = nil
        results = []
        keyword = ""
        page = 1

        Task { @MainActor in
            do {
                let response = try await model.api.search(query: trimmed, type: scope.rawValue)
                results = response.results
                keyword = response.keyword
            } catch {
                errorMessage = error.localizedDescription
            }
            isSearching = false
        }
    }
}
