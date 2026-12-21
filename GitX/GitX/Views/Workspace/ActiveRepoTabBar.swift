import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum TabDragPayload {
    private static let prefix = "gitx-tab:"

    static func encode(sessionId: UUID, repoId: UUID) -> String {
        "\(prefix)\(sessionId.uuidString):\(repoId.uuidString)"
    }

    static func decode(_ raw: String) -> (sourceSessionId: UUID?, repoId: UUID)? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix(prefix) {
            let body = String(trimmed.dropFirst(prefix.count))
            let parts = body.split(separator: ":").map(String.init)
            if parts.count == 2, let sourceId = UUID(uuidString: parts[0]), let repoId = UUID(uuidString: parts[1]) {
                return (sourceId, repoId)
            }
            return nil
        }
        if let repoId = UUID(uuidString: trimmed) {
            return (nil, repoId)
        }
        return nil
    }
}

struct ActiveRepoTabBar: View {
    @Environment(AppStore.self) private var store
    @Environment(WindowSession.self) private var session
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openWindow) private var openWindow

    @State private var dropTargetTabId: UUID?
    @State private var isDropTargetedEnd = false

    private var openRepos: [SavedRepository] {
        session.openTabRepoIds.compactMap { id in
            store.repositories.first { $0.id == id }
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(openRepos) { repo in
                        ActiveRepoTabChip(
                            repo: repo,
                            summary: store.statusSummaries[repo.id],
                            isActive: session.selectedDestination == .repository(repo.id),
                            isPinned: session.pinnedTabRepoIds.contains(repo.id),
                            isDropBeforeTarget: dropTargetTabId == repo.id,
                            onDropTargetChange: { targeted in
                                withAnimation(.easeInOut(duration: 0.12)) {
                                    dropTargetTabId = targeted ? repo.id : (dropTargetTabId == repo.id ? nil : dropTargetTabId)
                                }
                            },
                            onDropTransfer: { sourceSessionId, repoId in
                                dropTargetTabId = nil
                                DispatchQueue.main.async {
                                    withAnimation(.spring(response: 0.26, dampingFraction: 0.85)) {
                                        store.transferTab(repoId, from: sourceSessionId, to: session.id, before: repo.id)
                                    }
                                }
                            },
                            onTearOff: { repoId, screenPoint in
                                if let newId = store.detachTabToNewWindow(repoId, from: session.id, screenPoint: screenPoint) {
                                    openWindow(id: "workspace-window", value: newId)
                                }
                            }
                        )
                    }

                    // Trailing drop zone to append transferred or sidebar-dragged repos
                    Color.clear
                        .frame(minWidth: 48, maxWidth: .infinity, minHeight: 28)
                        .overlay(alignment: .leading) {
                            if isDropTargetedEnd {
                                Capsule()
                                    .fill(Color(hex: 0x3B82F6))
                                    .frame(width: 2.5, height: 18)
                                    .padding(.leading, 2)
                            }
                        }
                        .contentShape(Rectangle())
                        .onDrop(
                            of: [.plainText],
                            delegate: TabBarDropDelegate(
                                onTargetChange: { targeted in
                                    withAnimation(.easeInOut(duration: 0.12)) {
                                        isDropTargetedEnd = targeted
                                    }
                                },
                                onPerformTransfer: { sourceSessionId, repoId in
                                    isDropTargetedEnd = false
                                    DispatchQueue.main.async {
                                        withAnimation(.spring(response: 0.26, dampingFraction: 0.85)) {
                                            store.transferTab(repoId, from: sourceSessionId, to: session.id, before: nil)
                                        }
                                    }
                                }
                            )
                        )
                }
                .padding(.vertical, 2)
            }

            if openRepos.count >= 2 {
                Button {
                    store.switchToPreviousRepository(in: session)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.left.arrow.right")
                            .font(.system(size: 10, weight: .semibold))
                        if let prevName = session.previousRepositoryName(in: store.repositories) {
                            Text(prevName)
                                .font(.system(size: 10.5, weight: .medium))
                                .lineLimit(1)
                                .frame(maxWidth: 90, alignment: .leading)
                        }
                        Text("⌃Tab")
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.tertiary)
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(GitXTheme.subtleFill(scheme: scheme), in: Capsule())
                }
                .buttonStyle(.plain)
                .help("在最近两个项目间快速切换 (⌃Tab)")
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.leading, session.isSidebarVisible ? 16 : 114)
        .padding(.trailing, 16)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .background {
            Rectangle()
                .fill(GitXTheme.cardSurface(scheme: scheme).opacity(scheme == .dark ? 0.55 : 0.6))
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(isDropTargetedEnd ? Color(hex: 0x3B82F6).opacity(0.6) : GitXTheme.cardBorder(scheme: scheme))
                        .frame(height: isDropTargetedEnd ? 2 : 1)
                }
        }
    }
}

private struct ActiveRepoTabChip: View {
    let repo: SavedRepository
    let summary: RepositoryStatusSummary?
    let isActive: Bool
    let isPinned: Bool
    let isDropBeforeTarget: Bool
    let onDropTargetChange: (Bool) -> Void
    let onDropTransfer: (UUID?, UUID) -> Void
    let onTearOff: (UUID, NSPoint) -> Void

    @Environment(AppStore.self) private var store
    @Environment(WindowSession.self) private var session
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openWindow) private var openWindow
    @State private var isHovered = false

    private var accent: Color {
        GitXTheme.accentColor(for: repo.accentIndex)
    }

    var body: some View {
        HStack(spacing: 4) {
            // Draggable & clickable label area (AppKit NSDraggingSource supports true tear-off & cross-window drop)
            HStack(spacing: 6) {
                if isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(accent)
                }

                RepoAvatarBadge(name: repo.name, accentIndex: repo.accentIndex, size: 16, cornerRadius: 4.5)

                Text(repo.name)
                    .font(.system(size: 11.5, weight: isActive ? .semibold : .medium))
                    .foregroundStyle(isActive ? .primary : .secondary)
                    .lineLimit(1)

                if let summary, !summary.isMissing {
                    if summary.aheadCount > 0 {
                        Text("↑\(summary.aheadCount)")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundStyle(Color(hex: 0x3B82F6))
                    }
                    if summary.totalDirtyCount > 0 {
                        Text("\(summary.totalDirtyCount)")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1)
                            .background(Color(hex: 0xF06A4E), in: Capsule())
                    }
                }
            }
            .contentShape(Rectangle())
            .overlay {
                TabDragSourceOverlay(
                    payload: TabDragPayload.encode(sessionId: session.id, repoId: repo.id),
                    previewTitle: repo.name,
                    accentColor: NSColor(accent),
                    onTap: {
                        store.openRepository(repo.id, in: session)
                    },
                    onDragEndedUnhandled: { screenPoint in
                        // 1. Check if dropped over another registered GitX window
                        if let targetWindowId = store.windowSessionId(atScreenPoint: screenPoint, excluding: session.id) {
                            withAnimation(.spring(response: 0.26, dampingFraction: 0.85)) {
                                store.transferTab(repo.id, from: session.id, to: targetWindowId, before: nil)
                            }
                            return
                        }
                        // 2. Otherwise tear off to a brand new window if pulled outside window or far below tab bar
                        if let sourceFrame = store.windowFrame(for: session.id) {
                            let pulledOutside = !sourceFrame.contains(screenPoint)
                            let pulledDownFar = screenPoint.y < (sourceFrame.maxY - 68)
                            if pulledOutside || pulledDownFar {
                                onTearOff(repo.id, screenPoint)
                            }
                        } else {
                            onTearOff(repo.id, screenPoint)
                        }
                    }
                )
            }

            if !isPinned && (isHovered || isActive) {
                Button {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                        store.closeTab(repo.id, in: session)
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 14, height: 14)
                        .background(GitXTheme.subtleFill(scheme: scheme), in: Circle())
                }
                .buttonStyle(.plain)
                .help("关闭标签 (⌘⇧W)")
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4.5)
        .background {
            Capsule(style: .continuous)
                .fill(
                    isActive
                        ? GitXTheme.cardSurface(scheme: scheme)
                        : (isHovered ? GitXTheme.subtleFill(scheme: scheme) : Color.clear)
                )
                .overlay {
                    if isActive {
                        Capsule(style: .continuous)
                            .strokeBorder(accent.opacity(scheme == .dark ? 0.5 : 0.35), lineWidth: 1)
                    } else if isHovered {
                        Capsule(style: .continuous)
                            .strokeBorder(GitXTheme.cardBorder(scheme: scheme), lineWidth: 1)
                    }
                }
                .shadow(
                    color: isActive ? Color.black.opacity(scheme == .dark ? 0.25 : 0.06) : .clear,
                    radius: 4,
                    x: 0,
                    y: 1
                )
        }
        .overlay(alignment: .leading) {
            if isDropBeforeTarget {
                Capsule()
                    .fill(Color(hex: 0x3B82F6))
                    .frame(width: 2.5, height: 18)
                    .offset(x: -3.5)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .onHover { isHovered = $0 }
        .onDrop(
            of: [.plainText],
            delegate: TabBarDropDelegate(
                onTargetChange: onDropTargetChange,
                onPerformTransfer: onDropTransfer
            )
        )
        .contextMenu {
            Button("在新窗口中打开") {
                if let newId = store.detachTabToNewWindow(repo.id, from: session.id) {
                    openWindow(id: "workspace-window", value: newId)
                } else {
                    let newId = store.openNewWindow(with: repo.id)
                    openWindow(id: "workspace-window", value: newId)
                }
            }

            let others = store.otherWindowSessions(excluding: session.id)
            if !others.isEmpty {
                Menu("移动到窗口") {
                    ForEach(others) { target in
                        Button(target.isPrimary ? "主窗口 (\(target.displayTitle(in: store.repositories)))" : "窗口：\(target.displayTitle(in: store.repositories))") {
                            store.transferTab(repo.id, from: session.id, to: target.id, before: nil)
                        }
                    }
                }
            }

            Divider()

            Button(isPinned ? "取消固定标签" : "固定标签") {
                store.togglePinTab(repo.id, in: session)
            }
            Divider()
            Button("关闭标签") {
                store.closeTab(repo.id, in: session)
            }
            Button("关闭其他标签") {
                store.closeOtherTabs(keeping: repo.id, in: session)
            }
            Button("关闭全部未固定标签") {
                store.closeAllUnpinnedTabs(in: session)
            }
        }
    }
}

// MARK: - AppKit Drag Source (Handles Click, Reorder, Cross-Window Transfer & Tear-Off)

private struct TabDragSourceOverlay: NSViewRepresentable {
    let payload: String
    let previewTitle: String
    let accentColor: NSColor
    let onTap: () -> Void
    let onDragEndedUnhandled: (NSPoint) -> Void

    func makeNSView(context: Context) -> TabDragSourceNSView {
        let view = TabDragSourceNSView()
        view.payload = payload
        view.previewTitle = previewTitle
        view.accentColor = accentColor
        view.onTap = onTap
        view.onDragEndedUnhandled = onDragEndedUnhandled
        return view
    }

    func updateNSView(_ nsView: TabDragSourceNSView, context: Context) {
        nsView.payload = payload
        nsView.previewTitle = previewTitle
        nsView.accentColor = accentColor
        nsView.onTap = onTap
        nsView.onDragEndedUnhandled = onDragEndedUnhandled
    }
}

private final class TabDragSourceNSView: NSView, NSDraggingSource {
    var payload: String = ""
    var previewTitle: String = ""
    var accentColor: NSColor = .systemBlue
    var onTap: (() -> Void)?
    var onDragEndedUnhandled: ((NSPoint) -> Void)?

    private var mouseDownEvent: NSEvent?

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .move
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownEvent = event
    }

    override func mouseUp(with event: NSEvent) {
        mouseDownEvent = nil
        onTap?()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let downEvent = mouseDownEvent else { return }
        let start = convert(downEvent.locationInWindow, from: nil)
        let current = convert(event.locationInWindow, from: nil)
        guard hypot(current.x - start.x, current.y - start.y) > 4 else { return }
        mouseDownEvent = nil

        let pasteboardItem = NSPasteboardItem()
        pasteboardItem.setString(payload, forType: .string)

        let draggingItem = NSDraggingItem(pasteboardWriter: pasteboardItem)
        let previewImage = makePreviewImage()
        let origin = NSPoint(x: current.x - previewImage.size.width / 2, y: current.y - previewImage.size.height / 2)
        draggingItem.setDraggingFrame(NSRect(origin: origin, size: previewImage.size), contents: previewImage)

        beginDraggingSession(with: [draggingItem], event: downEvent, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        if operation == [] {
            DispatchQueue.main.async { [weak self] in
                self?.onDragEndedUnhandled?(screenPoint)
            }
        }
    }

    private func makePreviewImage() -> NSImage {
        let font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        let textAttrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.labelColor
        ]
        let textSize = (previewTitle as NSString).size(withAttributes: textAttrs)
        let size = NSSize(width: max(84, textSize.width + 40), height: 28)

        let image = NSImage(size: size)
        image.lockFocus()
        let rect = NSRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5)
        let path = NSBezierPath(roundedRect: rect, xRadius: 14, yRadius: 14)
        NSColor.windowBackgroundColor.withAlphaComponent(0.95).setFill()
        path.fill()
        accentColor.withAlphaComponent(0.6).setStroke()
        path.lineWidth = 1.2
        path.stroke()

        let dotRect = NSRect(x: 11, y: (size.height - 10) / 2, width: 10, height: 10)
        accentColor.setFill()
        NSBezierPath(roundedRect: dotRect, xRadius: 3, yRadius: 3).fill()

        (previewTitle as NSString).draw(
            at: NSPoint(x: 27, y: (size.height - textSize.height) / 2),
            withAttributes: textAttrs
        )
        image.unlockFocus()
        return image
    }
}

// MARK: - SwiftUI Drop Delegate

private struct TabBarDropDelegate: DropDelegate {
    let onTargetChange: (Bool) -> Void
    let onPerformTransfer: (UUID?, UUID) -> Void

    func validateDrop(info: DropInfo) -> Bool {
        info.hasItemsConforming(to: [.plainText])
    }

    func dropEntered(info: DropInfo) {
        onTargetChange(true)
    }

    func dropExited(info: DropInfo) {
        onTargetChange(false)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        onTargetChange(false)
        guard let provider = info.itemProviders(for: [.plainText]).first else {
            return false
        }
        provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let string = object as? String,
                  let decoded = TabDragPayload.decode(string) else {
                return
            }
            DispatchQueue.main.async {
                onPerformTransfer(decoded.sourceSessionId, decoded.repoId)
            }
        }
        return true
    }
}
