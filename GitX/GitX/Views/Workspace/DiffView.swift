import SwiftUI

enum DiffActionMode {
    case readOnly
    case unstaged
    case staged
}

struct DiffView: View {
    let files: [DiffFile]
    var isLoading: Bool = false
    var headerTitle: String? = nil
    var mode: DiffActionMode = .readOnly
    var onStageHunk: ((DiffFile, DiffHunk) -> Void)? = nil
    var onUnstageHunk: ((DiffFile, DiffHunk) -> Void)? = nil
    var onDiscardHunk: ((DiffFile, DiffHunk) -> Void)? = nil

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            if let title = headerTitle ?? files.first?.newPath {
                HStack(spacing: 10) {
                    Image(systemName: "doc.text")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(title)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    let totalAdd = files.reduce(0) { $0 + $1.additionsCount }
                    let totalDel = files.reduce(0) { $0 + $1.deletionsCount }
                    if totalAdd > 0 {
                        Text("+\(totalAdd)")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color(hex: 0x10B981))
                    }
                    if totalDel > 0 {
                        Text("-\(totalDel)")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color(hex: 0xEF4444))
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                Divider()
            }

            if isLoading {
                ProgressView("加载 Diff...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if files.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "doc.plaintext")
                        .font(.system(size: 26))
                        .foregroundStyle(.tertiary)
                    Text("没有可显示的文本差异")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView([.vertical, .horizontal]) {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(files) { file in
                            if file.isBinary {
                                HStack(spacing: 8) {
                                    Image(systemName: "doc.zipper")
                                        .foregroundStyle(.secondary)
                                    Text("二进制文件，暂不预览文本 Diff")
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(.secondary)
                                }
                                .padding(16)
                            } else {
                                if file.isTruncated {
                                    Text("文件差异过大，已自动截断以保证流畅度")
                                        .font(.system(size: 11))
                                        .foregroundStyle(Color(hex: 0xD97706))
                                        .padding(.horizontal, 12)
                                        .padding(.top, 8)
                                }
                                ForEach(file.hunks) { hunk in
                                    hunkView(file: file, hunk: hunk)
                                }
                            }
                        }
                    }
                    .padding(12)
                    .frame(minWidth: 520, alignment: .leading)
                }
            }
        }
        .glassCard(cornerRadius: 16, padding: 0)
    }

    private func hunkView(file: DiffFile, hunk: DiffHunk) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Hunk Header
            HStack(spacing: 8) {
                Text(hunk.header)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                if mode == .unstaged {
                    if let onDiscardHunk {
                        Button("回滚区块") { onDiscardHunk(file, hunk) }
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color(hex: 0xEF4444))
                            .buttonStyle(.plain)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color(hex: 0xEF4444).opacity(0.11), in: Capsule())
                    }
                    if let onStageHunk {
                        Button("暂存区块") { onStageHunk(file, hunk) }
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color(hex: 0x059669))
                            .buttonStyle(.plain)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color(hex: 0x10B981).opacity(0.13), in: Capsule())
                    }
                } else if mode == .staged, let onUnstageHunk {
                    Button("取消暂存区块") { onUnstageHunk(file, hunk) }
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xD97706))
                        .buttonStyle(.plain)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color(hex: 0xF59E0B).opacity(0.13), in: Capsule())
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(GitXTheme.subtleFill(scheme: scheme))

            Divider()

            // Lines
            VStack(alignment: .leading, spacing: 0) {
                ForEach(hunk.lines) { line in
                    diffLineRow(line)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(GitXTheme.cardBorder(scheme: scheme), lineWidth: 1)
        }
    }

    private func diffLineRow(_ line: DiffLine) -> some View {
        let bg = lineBackground(line.kind)
        let prefix: String
        switch line.kind {
        case .addition: prefix = "+"
        case .deletion: prefix = "-"
        case .context: prefix = " "
        case .meta: prefix = ""
        }

        return HStack(alignment: .top, spacing: 0) {
            Text(line.oldLineNumber.map(String.init) ?? "")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.tertiary)
                .frame(width: 40, alignment: .trailing)
                .padding(.trailing, 6)

            Text(line.newLineNumber.map(String.init) ?? "")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.tertiary)
                .frame(width: 40, alignment: .trailing)
                .padding(.trailing, 8)

            Text(prefix)
                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                .foregroundStyle(prefixColor(line.kind))
                .frame(width: 14, alignment: .leading)

            Text(highlightedAttributedString(for: line))
                .font(.system(size: 11.5, design: .monospaced))
                .textSelection(.enabled)
                .fixedSize(horizontal: true, vertical: false)

            Spacer(minLength: 16)
        }
        .padding(.vertical, 1.5)
        .padding(.trailing, 8)
        .background(bg)
    }

    private func lineBackground(_ kind: DiffLineKind) -> Color {
        switch kind {
        case .addition:
            return scheme == .dark ? Color(hex: 0x10B981).opacity(0.16) : Color(hex: 0xDCFCE7)
        case .deletion:
            return scheme == .dark ? Color(hex: 0xEF4444).opacity(0.16) : Color(hex: 0xFEE2E2)
        case .context, .meta:
            return .clear
        }
    }

    private func prefixColor(_ kind: DiffLineKind) -> Color {
        switch kind {
        case .addition: return Color(hex: 0x10B981)
        case .deletion: return Color(hex: 0xEF4444)
        case .context, .meta: return .secondary
        }
    }

    private func highlightedAttributedString(for line: DiffLine) -> AttributedString {
        var attributed = AttributedString(line.content)
        guard !line.highlightRanges.isEmpty else { return attributed }

        let highlightColor: Color = line.kind == .addition
            ? (scheme == .dark ? Color(hex: 0x10B981).opacity(0.38) : Color(hex: 0x86EFAC))
            : (scheme == .dark ? Color(hex: 0xEF4444).opacity(0.38) : Color(hex: 0xFCA5A5))

        let chars = Array(line.content)
        for range in line.highlightRanges {
            let safeLower = max(0, min(range.lowerBound, chars.count))
            let safeUpper = max(safeLower, min(range.upperBound, chars.count))
            guard safeLower < safeUpper else { continue }
            let startIdx = line.content.index(line.content.startIndex, offsetBy: safeLower)
            let endIdx = line.content.index(line.content.startIndex, offsetBy: safeUpper)
            if let attrStart = AttributedString.Index(startIdx, within: attributed),
               let attrEnd = AttributedString.Index(endIdx, within: attributed) {
                attributed[attrStart..<attrEnd].backgroundColor = highlightColor
            }
        }
        return attributed
    }
}
