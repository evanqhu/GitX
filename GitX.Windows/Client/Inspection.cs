using System.Globalization;
using System.Text;

namespace GitX.Client;

public sealed record FileHistoryEntry(string Hash, string ShortHash, string Author, long Timestamp,
    string Subject, string Path, string? PreviousPath, string Status);

public sealed record BlameLine(string Hash, string ShortHash, bool Uncommitted, int OriginalLine, int FinalLine,
    string Author, long Timestamp, string Summary, string? PreviousHash, string? PreviousPath,
    string FilePath, string Content, bool BlockStart);

public sealed record TreeEntry(string Path, string Mode, string ObjectType, string ObjectHash, long? Size);

public sealed record HistoricalFile(string Revision, string Path, bool IsBinary, bool IsTruncated,
    long ByteSize, string Text);

public sealed partial class Repository
{
    private static void ValidateRevision(string revision)
    {
        if (string.IsNullOrWhiteSpace(revision) || revision.StartsWith('-'))
            throw new ArgumentException("无效的版本引用。 / Invalid revision.");
    }

    public static FileHistoryEntry[] ParseFileHistory(string raw, string fallbackPath)
    {
        var entries = new List<FileHistoryEntry>();
        foreach (var record in raw.Split('\u001e', StringSplitOptions.RemoveEmptyEntries))
        {
            var fields = record.Split('\u001f', 6);
            if (fields.Length < 5) continue;
            var hash = fields[0].Trim('\r', '\n');
            if (hash.Length == 0) continue;
            long.TryParse(fields[3], NumberStyles.Integer, CultureInfo.InvariantCulture, out var timestamp);
            string status = "M";
            string? previousPath = null;
            string entryPath = fallbackPath;
            if (fields.Length > 5)
            {
                var tokens = fields[5].Split('\0')
                    .Select(t => t.Trim('\r', '\n'))
                    .Where(t => t.Length > 0)
                    .ToArray();
                if (tokens.Length > 0)
                {
                    var code = tokens[0];
                    if ((code.StartsWith('R') || code.StartsWith('C')) && tokens.Length >= 3)
                    {
                        status = code[..1];
                        previousPath = tokens[1];
                        entryPath = tokens[2];
                    }
                    else if (tokens.Length >= 2)
                    {
                        status = code[..1];
                        entryPath = tokens[1];
                    }
                }
            }
            entries.Add(new(hash, fields[1], fields[2], timestamp, fields[4], entryPath, previousPath, status));
        }
        return entries.ToArray();
    }

    public async Task<FileHistoryEntry[]> FileHistory(string filePath, string? revision = null,
        string? search = null, bool follow = true, int limit = 200, CancellationToken token = default)
    {
        if (string.IsNullOrWhiteSpace(filePath)) throw new ArgumentException(nameof(filePath));
        if (revision != null) ValidateRevision(revision);
        var args = new List<string>
        {
            "log", "--format=%x1e%H%x1f%h%x1f%an%x1f%at%x1f%s%x1f",
            "--name-status", "-M", "-z", "-n", Math.Max(1, limit).ToString(CultureInfo.InvariantCulture)
        };
        if (follow) args.Add("--follow");
        var trimmed = search?.Trim();
        if (!string.IsNullOrEmpty(trimmed))
        {
            args.Add("-i");
            args.Add("--grep=" + trimmed);
        }
        if (!string.IsNullOrEmpty(revision)) args.Add(revision);
        args.Add("--");
        args.Add(filePath);
        var raw = await Git(args.ToArray(), token).ConfigureAwait(false);
        return ParseFileHistory(raw, filePath);
    }

    public static BlameLine[] ParseBlame(string raw, string fallbackPath)
    {
        const string uncommittedHash = "0000000000000000000000000000000000000000";
        static bool IsFortyHex(string s) => s.Length == 40 && s.All(Uri.IsHexDigit);

        var lines = new List<BlameLine>();
        string? currentHash = null;
        string? prevLineHash = null;
        int origLine = 0, finalLine = 0;
        string author = "", summary = "", filePath = fallbackPath;
        long authorTime = 0;
        string? previousHash = null, previousPath = null;

        foreach (var rawLine in raw.Split('\n'))
        {
            if (rawLine.StartsWith('\t'))
            {
                if (currentHash != null)
                {
                    var content = rawLine[1..];
                    if (content.EndsWith('\r')) content = content[..^1];
                    bool uncommitted = currentHash == uncommittedHash;
                    bool blockStart = prevLineHash != currentHash;
                    prevLineHash = currentHash;
                    lines.Add(new(currentHash, uncommitted ? "WIP" : currentHash[..7], uncommitted,
                        origLine, finalLine, uncommitted ? "Uncommitted" : author, authorTime,
                        uncommitted ? "Not committed yet" : summary, previousHash, previousPath,
                        filePath, content, blockStart));
                }
                currentHash = null;
                origLine = finalLine = 0;
                author = summary = "";
                authorTime = 0;
                previousHash = previousPath = null;
                filePath = fallbackPath;
                continue;
            }
            if (rawLine.Length == 0) continue;
            var line = rawLine.EndsWith('\r') ? rawLine[..^1] : rawLine;
            if (currentHash == null)
            {
                var parts = line.Split(' ');
                if (parts.Length >= 3 && IsFortyHex(parts[0]))
                {
                    currentHash = parts[0];
                    int.TryParse(parts[1], NumberStyles.Integer, CultureInfo.InvariantCulture, out origLine);
                    int.TryParse(parts[2], NumberStyles.Integer, CultureInfo.InvariantCulture, out finalLine);
                }
                continue;
            }
            if (line.StartsWith("author ")) author = line[7..];
            else if (line.StartsWith("author-time "))
                long.TryParse(line[12..], NumberStyles.Integer, CultureInfo.InvariantCulture, out authorTime);
            else if (line.StartsWith("summary ")) summary = line[8..];
            else if (line.StartsWith("previous "))
            {
                var parts = line[9..].Split(' ', 2);
                previousHash = parts[0];
                previousPath = parts.Length > 1 ? parts[1] : null;
            }
            else if (line.StartsWith("filename ")) filePath = line[9..];
        }
        return lines.ToArray();
    }

    public async Task<BlameLine[]> Blame(string filePath, string? revision = null, CancellationToken token = default)
    {
        if (string.IsNullOrWhiteSpace(filePath)) throw new ArgumentException(nameof(filePath));
        if (revision != null) ValidateRevision(revision);
        var args = new List<string> { "blame", "--line-porcelain" };
        if (!string.IsNullOrEmpty(revision)) args.Add(revision);
        args.Add("--");
        args.Add(filePath);
        var raw = await Git(args.ToArray(), token).ConfigureAwait(false);
        return ParseBlame(raw, filePath);
    }

    public static TreeEntry[] ParseTree(string raw)
    {
        var entries = new List<TreeEntry>();
        foreach (var record in raw.Split('\0', StringSplitOptions.RemoveEmptyEntries))
        {
            int tab = record.IndexOf('\t');
            if (tab <= 0) continue;
            var path = record[(tab + 1)..];
            if (path.Length == 0) continue;
            var parts = record[..tab].Split(' ', StringSplitOptions.RemoveEmptyEntries);
            if (parts.Length < 4 || parts[1] != "blob") continue;
            long? size = parts[3] == "-" ? null
                : long.TryParse(parts[3], NumberStyles.Integer, CultureInfo.InvariantCulture, out var s) ? s : null;
            entries.Add(new(path, parts[0], parts[1], parts[2], size));
        }
        return entries.ToArray();
    }

    public async Task<TreeEntry[]> Tree(string revision, CancellationToken token = default)
    {
        ValidateRevision(revision);
        var raw = await Git(["ls-tree", "-r", "-l", "-z", revision], token).ConfigureAwait(false);
        return ParseTree(raw);
    }

    public async Task<HistoricalFile> ReadFileAt(string revision, string filePath, int maxBytes = 1_500_000,
        CancellationToken token = default)
    {
        ValidateRevision(revision);
        if (string.IsNullOrWhiteSpace(filePath)) throw new ArgumentException(nameof(filePath));
        string spec = $"{revision}:{filePath}";
        long fullSize = -1;
        try
        {
            var sizeText = (await Git(["cat-file", "-s", spec], token).ConfigureAwait(false)).Trim();
            if (long.TryParse(sizeText, NumberStyles.Integer, CultureInfo.InvariantCulture, out var parsed))
                fullSize = parsed;
        }
        catch (IOException) { }
        var (data, truncated) = await Commands.RunBytes(git, Root,
            ["--no-pager", "-c", "core.quotePath=false", "show", spec], token, maxBytes).ConfigureAwait(false);
        long byteSize = fullSize >= 0 ? fullSize : data.Length;
        bool isTruncated = truncated || (fullSize >= 0 && fullSize > data.Length);
        int probe = Math.Min(8192, data.Length);
        bool isBinary = data.AsSpan(0, probe).IndexOf((byte)0) >= 0;
        var text = isBinary ? "" : new UTF8Encoding(false, false).GetString(data);
        return new(revision, filePath, isBinary, isTruncated, byteSize, text);
    }

    public async Task<DiffLine[]> FileDiff(string filePath, string oldRevision, string? oldFilePath = null,
        string? newRevision = null, CancellationToken token = default)
    {
        ValidateRevision(oldRevision);
        if (newRevision != null) ValidateRevision(newRevision);
        if (string.IsNullOrWhiteSpace(filePath)) throw new ArgumentException(nameof(filePath));
        var sourcePath = string.IsNullOrEmpty(oldFilePath) ? filePath : oldFilePath;
        string raw;
        string[] common = ["diff", "--no-color", "--no-ext-diff", "--no-textconv", "--unified=3"];
        if (!string.IsNullOrEmpty(newRevision))
        {
            raw = await Git([.. common, $"{oldRevision}:{sourcePath}", $"{newRevision}:{filePath}"],
                token, allowDifference: true, limit: 2_000_000).ConfigureAwait(false);
        }
        else if (sourcePath == filePath)
        {
            raw = await Git([.. common, oldRevision, "--", filePath],
                token, allowDifference: true, limit: 2_000_000).ConfigureAwait(false);
        }
        else
        {
            try
            {
                raw = await Git([.. common, $"{oldRevision}:{sourcePath}", "--", filePath],
                    token, allowDifference: true, limit: 2_000_000).ConfigureAwait(false);
            }
            catch (IOException)
            {
                raw = await Git([.. common, "-M", oldRevision, "--", filePath, sourcePath],
                    token, allowDifference: true, limit: 2_000_000).ConfigureAwait(false);
            }
        }
        return await Parse<DiffLine>("diff", raw, token).ConfigureAwait(false);
    }

    public async Task RestoreFile(string filePath, string revision, string? targetPath = null,
        CancellationToken token = default)
    {
        ValidateRevision(revision);
        if (string.IsNullOrWhiteSpace(filePath)) throw new ArgumentException(nameof(filePath));
        var resolvedRelative = string.IsNullOrWhiteSpace(targetPath) ? filePath : targetPath;
        var rootFull = Path.TrimEndingDirectorySeparator(Path.GetFullPath(Root));
        var destFull = Path.GetFullPath(Path.Combine(rootFull, resolvedRelative));
        var comparison = OperatingSystem.IsWindows() ? StringComparison.OrdinalIgnoreCase : StringComparison.Ordinal;
        if (!destFull.StartsWith(rootFull + Path.DirectorySeparatorChar, comparison))
            throw new InvalidOperationException("目标路径超出仓库范围。 / Target path is outside the repository.");
        if (resolvedRelative == filePath)
        {
            await Git(["restore", $"--source={revision}", "--worktree", "--", filePath], token).ConfigureAwait(false);
            return;
        }
        var (data, _) = await Commands.RunBytes(git, Root,
            ["--no-pager", "-c", "core.quotePath=false", "show", $"{revision}:{filePath}"], token).ConfigureAwait(false);
        Directory.CreateDirectory(Path.GetDirectoryName(destFull)!);
        var tmp = destFull + "." + Guid.NewGuid().ToString("N") + ".tmp";
        try
        {
            await File.WriteAllBytesAsync(tmp, data, token).ConfigureAwait(false);
            File.Move(tmp, destFull, overwrite: true);
        }
        finally { if (File.Exists(tmp)) File.Delete(tmp); }
    }
}
