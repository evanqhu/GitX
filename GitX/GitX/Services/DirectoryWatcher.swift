import CoreServices
import Foundation

final class DirectoryWatcher {
    private var stream: FSEventStreamRef?
    private var debounceWorkItem: DispatchWorkItem?
    private let callback: @Sendable () -> Void
    private let queue = DispatchQueue(label: "com.gitx.fsevents", qos: .utility)

    init(path: String, onChange: @escaping @Sendable () -> Void) {
        self.callback = onChange
        startWatching(path: path)
    }

    deinit {
        stop()
    }

    private func startWatching(path: String) {
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )

        let pathsToWatch = [path] as CFArray
        let flags = UInt32(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagNoDefer)

        let eventCallback: FSEventStreamCallback = { _, clientCallBackInfo, numEvents, eventPaths, _, _ in
            guard let clientCallBackInfo else { return }
            let watcher = Unmanaged<DirectoryWatcher>.fromOpaque(clientCallBackInfo).takeUnretainedValue()
            let paths = Unmanaged<CFArray>.fromOpaque(eventPaths).takeUnretainedValue() as? [String] ?? []

            // Filter transient lock and OS metadata files
            let meaningful = paths.prefix(numEvents).contains { path in
                if path.hasSuffix(".DS_Store") { return false }
                if path.hasSuffix(".git/index.lock") { return false }
                if path.hasSuffix(".git/HEAD.lock") { return false }
                if path.contains("/.git/objects/") { return false }
                return true
            }
            guard meaningful else { return }
            watcher.scheduleDebounce()
        }

        if let created = FSEventStreamCreate(
            kCFAllocatorDefault,
            eventCallback,
            &context,
            pathsToWatch,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            0.35,
            flags
        ) {
            self.stream = created
            FSEventStreamSetDispatchQueue(created, queue)
            FSEventStreamStart(created)
        }
    }

    private func scheduleDebounce() {
        debounceWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.callback()
        }
        debounceWorkItem = work
        queue.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func stop() {
        debounceWorkItem?.cancel()
        debounceWorkItem = nil
        if let stream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            self.stream = nil
        }
    }
}
