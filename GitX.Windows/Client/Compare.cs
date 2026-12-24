using System.Globalization;

namespace GitX.Client;

public sealed record CompareEndpoint(string Kind, string Ref, string Label)
{
    public bool IsWorkingTree => Kind == "working";
    public static CompareEndpoint WorkingTree(string label) => new("working", "", label);
}

public sealed record CompareFile(string Path, string? OldPath, string Status, int Additions, int Deletions, bool IsBinary);

public sealed record CompareCommit(string Hash, string ShortHash, string Author, long Timestamp, string Subject);

public sealed record CompareSummary(CompareFile[] Files, CompareCommit[] Ahead, int BehindCount)
{
    public int TotalAdditions => Files.Sum(f => f.Additions);
    public int TotalDeletions => Files.Sum(f => f.Deletions);
}

public sealed partial class Repository
{
    public static string[] CompareSpecArgs(CompareEndpoint baseEnd, CompareEndpoint targetEnd, bool threeDot)
    {
        if (!baseEnd.IsWorkingTree) ValidateRevision(baseEnd.Ref);
        if (!targetEnd.IsWorkingTree) ValidateRevision(targetEnd.Ref);
        if (baseEnd.IsWorkingTree && targetEnd.IsWorkingTree) return [];
        if (targetEnd.IsWorkingTree) return [baseEnd.Ref];
        if (baseEnd.IsWorkingTree) return ["-R", targetEnd.Ref];
        return threeDot ? [$"{baseEnd.Ref}...{targetEnd.Ref}"] : [baseEnd.Ref, targetEnd.Ref];
    }

    public static CompareFile[] ParseCompareFiles(string numstatRaw, string nameStatusRaw)
    {
        var ordered = new List<(string Status, string? OldPath, string Path)>();
        var statusTokens = nameStatusRaw.Split('\0');
        for (int i = 0; i < statusTokens.Length; )
        {
            var code = statusTokens[i];
            if (code.Length == 0) { i++; continue; }
            var letter = code[..1];
            if ((letter is "R" or "C") && i + 2 < statusTokens.Length)
            {
                ordered.Add((letter, statusTokens[i + 1], statusTokens[i + 2]));
                i += 3;
            }
            else if (i + 1 < statusTokens.Length)
            {
                ordered.Add((letter, null, statusTokens[i + 1]));
                i += 2;
            }
            else break;
        }

        var numMap = new Dictionary<string, (int Add, int Del, bool Binary, string? OldPath)>(StringComparer.Ordinal);
        var numOrder = new List<string>();
        var numTokens = numstatRaw.Split('\0');
        for (int i = 0; i < numTokens.Length; )
        {
            var entry = numTokens[i];
            if (entry.Length == 0) { i++; continue; }
            var parts = entry.Split('\t', 3);
            if (parts.Length < 3) { i++; continue; }
            bool binary = parts[0] == "-" || parts[1] == "-";
            int.TryParse(parts[0], NumberStyles.Integer, CultureInfo.InvariantCulture, out var additions);
            int.TryParse(parts[1], NumberStyles.Integer, CultureInfo.InvariantCulture, out var deletions);
            if (parts[2].Length == 0 && i + 2 < numTokens.Length)
            {
                var oldPath = numTokens[i + 1];
                var newPath = numTokens[i + 2];
                numMap[newPath] = (additions, deletions, binary, oldPath);
                numOrder.Add(newPath);
                i += 3;
            }
            else
            {
                numMap[parts[2]] = (additions, deletions, binary, null);
                numOrder.Add(parts[2]);
                i += 1;
            }
        }

        if (ordered.Count > 0)
        {
            return ordered.Select(item =>
            {
                numMap.TryGetValue(item.Path, out var stat);
                return new CompareFile(item.Path, item.OldPath ?? stat.OldPath, item.Status,
                    stat.Add, stat.Del, stat.Binary);
            }).ToArray();
        }

        return numOrder.Select(path =>
        {
            var stat = numMap[path];
            return new CompareFile(path, stat.OldPath, stat.OldPath != null ? "R" : "M",
                stat.Add, stat.Del, stat.Binary);
        }).ToArray();
    }

    public async Task<CompareSummary> Compare(CompareEndpoint baseEnd, CompareEndpoint targetEnd,
        bool threeDot, CancellationToken token = default)
    {
        var spec = CompareSpecArgs(baseEnd, targetEnd, threeDot);
        if (spec.Length == 0) return new([], [], 0);
        var numstatTask = Git(["diff", "--numstat", "-M", "-z", .. spec], token, allowDifference: true);
        var nameStatusTask = Git(["diff", "--name-status", "-M", "-z", .. spec], token, allowDifference: true);
        await Task.WhenAll(numstatTask, nameStatusTask).ConfigureAwait(false);
        var files = ParseCompareFiles(numstatTask.Result, nameStatusTask.Result);
        if (baseEnd.IsWorkingTree || targetEnd.IsWorkingTree) return new(files, [], 0);

        var aheadTask = Git(["log", "--format=%H%x1f%h%x1f%an%x1f%at%x1f%s%x1e", "-n", "200",
            $"{baseEnd.Ref}..{targetEnd.Ref}"], token);
        var behindTask = Git(["rev-list", "--count", $"{targetEnd.Ref}..{baseEnd.Ref}"], token);
        await Task.WhenAll(aheadTask, behindTask).ConfigureAwait(false);

        var ahead = new List<CompareCommit>();
        foreach (var record in aheadTask.Result.Split('\u001e', StringSplitOptions.RemoveEmptyEntries))
        {
            var fields = record.Trim('\r', '\n').Split('\u001f', 5);
            if (fields.Length < 5 || fields[0].Length == 0) continue;
            long.TryParse(fields[3], NumberStyles.Integer, CultureInfo.InvariantCulture, out var ts);
            ahead.Add(new(fields[0], fields[1], fields[2], ts, fields[4]));
        }
        int.TryParse(behindTask.Result.Trim(), NumberStyles.Integer, CultureInfo.InvariantCulture, out var behind);
        return new(files, ahead.ToArray(), behind);
    }

    public async Task<DiffLine[]> CompareFileDiff(CompareEndpoint baseEnd, CompareEndpoint targetEnd,
        bool threeDot, string filePath, string? oldPath = null, CancellationToken token = default)
    {
        if (string.IsNullOrWhiteSpace(filePath)) throw new ArgumentException(nameof(filePath));
        var spec = CompareSpecArgs(baseEnd, targetEnd, threeDot);
        if (spec.Length == 0) return [];
        var args = new List<string> { "diff", "--no-color", "--no-ext-diff", "--no-textconv", "--unified=3", "-M" };
        args.AddRange(spec);
        args.Add("--");
        args.Add(filePath);
        if (!string.IsNullOrEmpty(oldPath) && oldPath != filePath) args.Add(oldPath);
        var raw = await Git(args.ToArray(), token, allowDifference: true, limit: 2_000_000).ConfigureAwait(false);
        return await Parse<DiffLine>("diff", raw, token).ConfigureAwait(false);
    }
}
