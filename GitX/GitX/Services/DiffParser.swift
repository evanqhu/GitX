import Foundation

enum DiffParser {
    static func parse(diffText: String, maxLines: Int = 6000) -> [DiffFile] {
        guard !diffText.isEmpty else { return [] }

        let rawLines = diffText.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var files: [DiffFile] = []

        var currentOldPath: String?
        var currentNewPath: String?
        var currentIsBinary = false
        var currentIsTruncated = false
        var currentHunks: [DiffHunk] = []
        var currentRawLines: [String] = []

        var hunkHeader: String?
        var hunkOldStart = 0
        var hunkOldCount = 0
        var hunkNewStart = 0
        var hunkNewCount = 0
        var oldCursor = 0
        var newCursor = 0
        var hunkLines: [DiffLine] = []

        var nextLineID = 1
        var nextHunkID = 1
        var totalParsedLines = 0

        func flushHunk() {
            guard let header = hunkHeader else { return }
            let highlighted = applyInlineHighlights(to: hunkLines)
            currentHunks.append(DiffHunk(
                id: nextHunkID,
                header: header,
                oldStart: hunkOldStart,
                oldCount: hunkOldCount,
                newStart: hunkNewStart,
                newCount: hunkNewCount,
                lines: highlighted
            ))
            nextHunkID += 1
            hunkHeader = nil
            hunkLines.removeAll(keepingCapacity: true)
        }

        func flushFile() {
            flushHunk()
            if let newPath = currentNewPath ?? currentOldPath {
                files.append(DiffFile(
                    oldPath: currentOldPath,
                    newPath: newPath,
                    isBinary: currentIsBinary,
                    isTruncated: currentIsTruncated,
                    hunks: currentHunks,
                    rawText: currentRawLines.joined(separator: "\n")
                ))
            }
            currentOldPath = nil
            currentNewPath = nil
            currentIsBinary = false
            currentIsTruncated = false
            currentHunks.removeAll(keepingCapacity: true)
            currentRawLines.removeAll(keepingCapacity: true)
        }

        for (idx, line) in rawLines.enumerated() {
            if idx == rawLines.count - 1 && line.isEmpty {
                continue
            }

            if line.hasPrefix("diff --git ") {
                flushFile()
                currentRawLines.append(line)
                let pair = parseGitHeaderPaths(line)
                currentOldPath = pair.old
                currentNewPath = pair.new
                continue
            }

            if totalParsedLines >= maxLines {
                currentIsTruncated = true
                continue
            }

            currentRawLines.append(line)

            if line.hasPrefix("Binary files ") || line.hasPrefix("GIT binary patch") {
                currentIsBinary = true
                continue
            }

            if line.hasPrefix("--- ") && hunkHeader == nil {
                let path = stripDiffPrefix(String(line.dropFirst(4)), prefix: "a/")
                if path != "/dev/null" {
                    currentOldPath = path
                }
                continue
            }

            if line.hasPrefix("+++ ") && hunkHeader == nil {
                let path = stripDiffPrefix(String(line.dropFirst(4)), prefix: "b/")
                if path != "/dev/null" {
                    currentNewPath = path
                }
                continue
            }

            if line.hasPrefix("@@ ") {
                flushHunk()
                hunkHeader = line
                if let range = parseHunkHeader(line) {
                    hunkOldStart = range.oldStart
                    hunkOldCount = range.oldCount
                    hunkNewStart = range.newStart
                    hunkNewCount = range.newCount
                    oldCursor = range.oldStart
                    newCursor = range.newStart
                }
                continue
            }

            guard hunkHeader != nil else { continue }

            totalParsedLines += 1
            if line.hasPrefix("+") {
                hunkLines.append(DiffLine(
                    id: nextLineID,
                    kind: .addition,
                    oldLineNumber: nil,
                    newLineNumber: newCursor,
                    content: String(line.dropFirst())
                ))
                newCursor += 1
            } else if line.hasPrefix("-") {
                hunkLines.append(DiffLine(
                    id: nextLineID,
                    kind: .deletion,
                    oldLineNumber: oldCursor,
                    newLineNumber: nil,
                    content: String(line.dropFirst())
                ))
                oldCursor += 1
            } else if line.hasPrefix(" ") {
                hunkLines.append(DiffLine(
                    id: nextLineID,
                    kind: .context,
                    oldLineNumber: oldCursor,
                    newLineNumber: newCursor,
                    content: String(line.dropFirst())
                ))
                oldCursor += 1
                newCursor += 1
            } else if line.hasPrefix("\\") {
                hunkLines.append(DiffLine(
                    id: nextLineID,
                    kind: .meta,
                    oldLineNumber: nil,
                    newLineNumber: nil,
                    content: line
                ))
            } else {
                hunkLines.append(DiffLine(
                    id: nextLineID,
                    kind: .context,
                    oldLineNumber: oldCursor,
                    newLineNumber: newCursor,
                    content: line
                ))
                oldCursor += 1
                newCursor += 1
            }
            nextLineID += 1
        }

        flushFile()
        return files
    }

    /// Generates a valid unified diff patch for a single hunk suitable for `git apply`.
    static func buildHunkPatch(filePath: String, oldPath: String? = nil, hunk: DiffHunk) -> String {
        let aPath = oldPath ?? filePath
        var lines: [String] = []
        lines.append("diff --git a/\(aPath) b/\(filePath)")
        lines.append("--- a/\(aPath)")
        lines.append("+++ b/\(filePath)")
        lines.append(hunk.header)

        for line in hunk.lines {
            switch line.kind {
            case .context:
                lines.append(" " + line.content)
            case .addition:
                lines.append("+" + line.content)
            case .deletion:
                lines.append("-" + line.content)
            case .meta:
                lines.append(line.content)
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Computes paired deletion/addition inline character highlight ranges using common prefix/suffix.
    private static func applyInlineHighlights(to lines: [DiffLine]) -> [DiffLine] {
        var result = lines
        var i = 0
        while i < result.count {
            if result[i].kind == .deletion {
                let delStart = i
                while i < result.count && result[i].kind == .deletion { i += 1 }
                let delEnd = i
                let addStart = i
                while i < result.count && result[i].kind == .addition { i += 1 }
                let addEnd = i

                let pairCount = min(delEnd - delStart, addEnd - addStart)
                for p in 0..<pairCount {
                    let dIdx = delStart + p
                    let aIdx = addStart + p
                    let (dRanges, aRanges) = diffCharacterRanges(
                        old: result[dIdx].content,
                        new: result[aIdx].content
                    )
                    result[dIdx].highlightRanges = dRanges
                    result[aIdx].highlightRanges = aRanges
                }
            } else {
                i += 1
            }
        }
        return result
    }

    private static func diffCharacterRanges(old: String, new: String) -> ([Range<Int>], [Range<Int>]) {
        let oldChars = Array(old)
        let newChars = Array(new)
        let oldLen = oldChars.count
        let newLen = newChars.count

        if oldLen == 0 || newLen == 0 || oldLen > 500 || newLen > 500 {
            return ([], [])
        }

        var prefix = 0
        let minLen = min(oldLen, newLen)
        while prefix < minLen && oldChars[prefix] == newChars[prefix] {
            prefix += 1
        }

        var suffix = 0
        while suffix < (minLen - prefix) && oldChars[oldLen - 1 - suffix] == newChars[newLen - 1 - suffix] {
            suffix += 1
        }

        let oldChangedEnd = oldLen - suffix
        let newChangedEnd = newLen - suffix

        // Only highlight when the lines share meaningful similarity
        let shared = prefix + suffix
        let maxLen = max(oldLen, newLen)
        guard shared > 0 && Double(shared) / Double(maxLen) >= 0.2 else {
            return ([], [])
        }

        let oldRange = prefix < oldChangedEnd ? [prefix..<oldChangedEnd] : []
        let newRange = prefix < newChangedEnd ? [prefix..<newChangedEnd] : []
        return (oldRange, newRange)
    }

    private static func parseGitHeaderPaths(_ line: String) -> (old: String?, new: String?) {
        let rest = String(line.dropFirst("diff --git ".count))
        let parts = rest.split(separator: " ", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return (nil, rest) }
        return (
            stripDiffPrefix(parts[0], prefix: "a/"),
            stripDiffPrefix(parts[1], prefix: "b/")
        )
    }

    private static func stripDiffPrefix(_ path: String, prefix: String) -> String {
        var cleaned = path.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        if cleaned.hasPrefix(prefix) {
            cleaned = String(cleaned.dropFirst(prefix.count))
        }
        return cleaned
    }

    private static func parseHunkHeader(_ header: String) -> (oldStart: Int, oldCount: Int, newStart: Int, newCount: Int)? {
        // @@ -oldStart,oldCount +newStart,newCount @@
        let scanner = header.split(separator: " ")
        guard scanner.count >= 3 else { return nil }
        let oldPart = scanner[1].dropFirst() // drop '-'
        let newPart = scanner[2].dropFirst() // drop '+'

        let oldNums = oldPart.split(separator: ",").compactMap { Int($0) }
        let newNums = newPart.split(separator: ",").compactMap { Int($0) }
        guard let oldStart = oldNums.first, let newStart = newNums.first else { return nil }
        let oldCount = oldNums.count > 1 ? oldNums[1] : 1
        let newCount = newNums.count > 1 ? newNums[1] : 1
        return (oldStart, oldCount, newStart, newCount)
    }
}
