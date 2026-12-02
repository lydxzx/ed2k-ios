import SwiftUI

@MainActor
struct SearchScreen: View {
    @Environment(AppModel.self) private var model

    @FocusState private var searchFocused: Bool

    private let pageSize = 30

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                searchBar
                networkRow
                if model.searchNetwork == .ed2k {
                    scopeRow
                    toolsRow
                }
                statusLine
                resultsSection
                if model.searchNetwork == .ed2k { pager }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .background(Theme.background)
        .scrollDismissesKeyboard(.immediately)
        .onChange(of: model.searchFilter) { _, _ in model.searchPage = 1 }
        .onChange(of: model.searchSort) { _, _ in model.searchPage = 1 }
    }

    private var queryBinding: Binding<String> {
        Binding(get: { model.searchQuery }, set: { model.searchQuery = $0 })
    }

    private var filterBinding: Binding<String> {
        Binding(get: { model.searchFilter }, set: { model.searchFilter = $0 })
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.muted)
                TextField("输入关键词，如电影名、歌手…", text: queryBinding)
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
                if model.isSearching {
                    ProgressView()
                        .tint(.white)
                } else {
                    Text("搜索")
                }
            }
            .buttonStyle(FilledButtonStyle(color: Theme.accent))
            .disabled(model.isSearching || model.isBTSearching || model.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private var networkRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                ForEach(SearchNetwork.allCases) { option in
                    Button {
                        model.searchNetwork = option
                        model.searchError = nil
                        model.btSearchError = nil
                    } label: {
                        VStack(spacing: 2) {
                            Text(option.title)
                                .font(.system(size: 13, weight: model.searchNetwork == option ? .semibold : .regular))
                            Text(option.subtitle)
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.muted)
                        }
                        .foregroundStyle(model.searchNetwork == option ? Theme.accent : Theme.muted)
                        .padding(.horizontal, 10)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(model.searchNetwork == option ? Theme.accent.opacity(0.12) : Theme.card)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(model.searchNetwork == option ? Theme.accent.opacity(0.45) : Theme.line, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            if model.searchNetwork == .bt {
                Text("手机直连公开站点，电脑关机也能搜。结果可复制磁力或分享给 BT 下载工具。")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    private var scopeRow: some View {
        HStack(spacing: 8) {
            Text("范围")
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
            ForEach(SearchScope.allCases) { option in
                Button {
                    model.searchScope = option
                } label: {
                    Text(option.title)
                        .font(.system(size: 13, weight: model.searchScope == option ? .semibold : .regular))
                        .foregroundStyle(model.searchScope == option ? Theme.accent : Theme.muted)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(model.searchScope == option ? Theme.accent.opacity(0.12) : Theme.card)
                        .clipShape(Capsule())
                        .overlay(
                            Capsule().stroke(
                                model.searchScope == option ? Theme.accent.opacity(0.45) : Theme.line,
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
                TextField("筛选当前结果", text: filterBinding)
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
                        model.searchSort = option
                    } label: {
                        if model.searchSort == option {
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
                    Text(model.searchSort.title)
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
        if model.searchNetwork == .bt {
            if model.isBTSearching {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("正在从公开站点搜索…")
                }
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else if !model.btKeyword.isEmpty {
                Text("「\(model.btKeyword)」· \(model.btResults.count) 条结果")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text("搜索公开 BT/磁力索引")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else if model.isSearching {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("正在搜索「\(model.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines))」…约 10–20 秒")
            }
            .font(.system(size: 13))
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if !model.searchKeyword.isEmpty {
            Text("「\(model.searchKeyword)」· \(model.searchResults.count) 条结果")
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
        if model.searchNetwork == .bt {
            btResultsSection
        } else if model.isSearching {
            EmptyStateView(
                icon: "magnifyingglass",
                title: "正在搜索",
                subtitle: "服务器需要 10–20 秒从 eD2k 网络收集结果"
            )
        } else if let errorMessage = model.searchError {
            EmptyStateView(
                icon: "exclamationmark.triangle",
                title: "搜索失败",
                subtitle: errorMessage
            )
        } else if model.searchResults.isEmpty {
            EmptyStateView(
                icon: "magnifyingglass",
                title: model.searchKeyword.isEmpty ? "输入关键词开始搜索" : "没有搜索结果",
                subtitle: model.searchKeyword.isEmpty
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
    private var btResultsSection: some View {
        if model.isBTSearching {
            EmptyStateView(
                icon: "magnifyingglass",
                title: "正在搜索公开站点",
                subtitle: "直连 TPB / YTS，手机网络即可，不需要家里电脑"
            )
        } else if let error = model.btSearchError {
            EmptyStateView(icon: "exclamationmark.triangle", title: "搜索失败", subtitle: error)
        } else if model.btResults.isEmpty {
            EmptyStateView(
                icon: "magnifyingglass",
                title: model.btKeyword.isEmpty ? "输入关键词开始搜索" : "没有搜索结果",
                subtitle: model.btKeyword.isEmpty
                    ? "支持中文关键词（自动转成英文），如「乌班图」「黑客帝国」"
                    : "换个关键词试试，或切到 eD2k 搜电驴资源"
            )
        } else {
            ForEach(model.btResults) { item in
                btResultCard(item)
            }
        }
    }

    private func btResultCard(_ item: BTSearchResult) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 8) {
                TypeBadge(text: item.source, color: Theme.play)
                ClampedName(text: item.name)
            }
            HStack(spacing: 8) {
                Text(Fmt.bytes(item.size))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.play)
                Text("种子 \(item.seeders)")
                    .font(.system(size: 12))
                    .foregroundStyle(item.seeders > 0 ? Theme.ok : Theme.danger)
                Spacer(minLength: 4)
                Button("复制磁力") { model.copyMagnet(item) }
                    .buttonStyle(FilledButtonStyle(color: Theme.accent, compact: true))
                Button {
                    model.shareMagnet(item)
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 14))
                }
                .buttonStyle(OutlineButtonStyle(compact: true))
                .accessibilityLabel("分享磁力链接")
            }
        }
        .cardStyle()
    }

    @ViewBuilder
    private var pager: some View {
        if !model.isSearching, model.searchError == nil, filteredResults.count > pageSize {
            HStack(spacing: 14) {
                Button("上一页") {
                    model.searchPage = max(1, currentPage - 1)
                }
                .buttonStyle(OutlineButtonStyle(compact: true))
                .disabled(currentPage <= 1)

                Text("\(currentPage) / \(pageCount) 页")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)

                Button("下一页") {
                    model.searchPage = min(pageCount, currentPage + 1)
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
        let needle = model.searchFilter.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = needle.isEmpty
            ? model.searchResults
            : model.searchResults.filter { $0.name.localizedCaseInsensitiveContains(needle) }

        switch model.searchSort {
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
        min(max(model.searchPage, 1), pageCount)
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
        searchFocused = false
        model.startSearch()
    }
}
