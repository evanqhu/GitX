import SwiftUI

private let aiAccent = GitXTheme.accentColor(for: 5)

struct AIModelRow: View {
    @Environment(\.appLanguage) private var lang
    @Environment(\.colorScheme) private var scheme
    @Binding var selection: String
    let list: AIModelList
    let refresh: () -> Void
    @State private var choosing = false
    @State private var search = ""
    @FocusState private var searching: Bool

    private var query: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        HStack(spacing: 8) {
            AIFieldLabel(title: lang.t("模型", "Model"))
            AIChoiceButton(icon: "cpu", value: selection.isEmpty ? nil : selection,
                           placeholder: list.loading ? lang.t("正在加载模型…", "Loading models…")
                              : lang.t("选择或输入模型 ID", "Select or enter a model ID"),
                           presented: $choosing)
                .popover(isPresented: $choosing, arrowEdge: .bottom) { modelList }
                .onChange(of: choosing) { _, open in if !open { search = "" } }
            if list.loading {
                ProgressView().controlSize(.small).frame(width: 28, height: 28)
            } else {
                GlassCircleIconButton(symbol: "arrow.clockwise", tint: aiAccent, useCardSurface: true,
                                      help: lang.t("刷新模型", "Refresh models"), action: refresh)
                    .accessibilityLabel(lang.t("刷新模型", "Refresh models"))
            }
        }
    }

    private var modelList: some View {
        let matches = list.models.filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) }
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(lang.t("搜索或输入模型 ID", "Search or enter a model ID"), text: $search)
                    .textFieldStyle(.plain)
                    .focused($searching)
                    .onAppear { searching = true }
                    .onSubmit {
                        if let exact = matches.first(where: { $0 == query }) { select(exact) }
                        else if let match = matches.first { select(match) }
                        else if !query.isEmpty { select(query) }
                    }
            }
            .font(.system(size: 12))
            .padding(.horizontal, 10)
            .frame(height: 31)
            .background(GitXTheme.subtleFill(scheme: scheme), in: RoundedRectangle(cornerRadius: 9))

            if !matches.isEmpty {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(matches, id: \.self) { model in
                                AIChoiceRow(title: model, selected: model == selection) { select(model) }
                            }
                        }
                    }
                    .frame(height: min(224, CGFloat(matches.count) * 32))
                    .onAppear { proxy.scrollTo(selection, anchor: .center) }
                    .onChange(of: search) { _, _ in
                        if let first = matches.first { proxy.scrollTo(first, anchor: .top) }
                    }
                }
            } else if query.isEmpty {
                Text(list.loading ? lang.t("正在加载模型…", "Loading models…")
                     : lang.t("暂无可选模型，可在上方输入模型 ID。", "No models available. Enter a model ID above."))
                    .font(.system(size: 11.5)).foregroundStyle(.secondary).padding(7)
            }
            if !query.isEmpty && !list.models.contains(query) {
                AIChoiceRow(title: lang.t("使用「\(query)」", "Use “\(query)”"), selected: false) { select(query) }
            }
        }
        .frame(width: 360)
        .padding(10)
    }

    private func select(_ model: String) {
        selection = model
        choosing = false
    }
}

private struct AIFieldLabel: View {
    let title: String
    var body: some View {
        Text(title)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(width: 86, alignment: .leading)
    }
}

private struct AIChoiceButton: View {
    let icon: String
    let value: String?
    let placeholder: String
    @Binding var presented: Bool
    @Environment(\.colorScheme) private var scheme
    @State private var hovered = false

    var body: some View {
        Button { presented.toggle() } label: {
            HStack(spacing: 8) {
                Image(systemName: icon).foregroundStyle(aiAccent)
                Text(verbatim: value ?? placeholder)
                    .foregroundStyle(value == nil ? Color.secondary : Color.primary)
                    .lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 3)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .rotationEffect(.degrees(presented ? 180 : 0))
                    .foregroundStyle(presented || hovered ? aiAccent : Color.secondary)
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 31)
            .background(GitXTheme.subtleFill(scheme: scheme), in: RoundedRectangle(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(presented || hovered ? aiAccent.opacity(0.55) : GitXTheme.cardBorder(scheme: scheme))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(value ?? placeholder)
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: 0.14), value: presented)
    }
}

private struct AIChoiceRow: View {
    let title: String
    var detail: String? = nil
    let selected: Bool
    let action: () -> Void
    @State private var hovered = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title).font(.system(size: 12, weight: selected ? .semibold : .medium))
                    if let detail {
                        Text(verbatim: detail).font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 4)
                if selected {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(aiAccent)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: detail == nil ? 30 : 46)
            .background(selected ? aiAccent.opacity(scheme == .dark ? 0.24 : 0.12)
                        : hovered ? GitXTheme.subtleFill(scheme: scheme) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .onHover { hovered = $0 }
    }
}
