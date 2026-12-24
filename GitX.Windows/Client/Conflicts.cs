using System.Text;
using System.Text.RegularExpressions;

namespace GitX.Client;

public record ConflictBlock(string Ours, string Theirs, string? Base, int Start, int Length);

public sealed record ConflictText(string Source, List<ConflictBlock> Blocks)
{
    public static ConflictText Parse(string text)
    {
        var blocks = new List<ConflictBlock>();
        int start = -1, ours = -1, ancestor = -1, oursEnd = -1, theirs = -1;
        int width = 0;
        string? common = null;
        foreach (Match line in Regex.Matches(text, @"(?m)^(<{7,}|\|{7,}|={7,}|>{7,})(?: [^\r\n]*)?\r?(?:\n|$)"))
        {
            var marker = line.Groups[1].Value;
            int after = line.Index + line.Length;
            if (start >= 0 && marker.Length != width) continue;
            switch (marker[0])
            {
                case '<' when start < 0:
                    start = line.Index;
                    width = marker.Length;
                    ours = after;
                    ancestor = oursEnd = theirs = -1;
                    common = null;
                    break;
                case '|' when start >= 0 && theirs < 0:
                    oursEnd = line.Index;
                    ancestor = after;
                    break;
                case '=' when start >= 0 && theirs < 0:
                    if (ancestor >= 0) common = text[ancestor..line.Index];
                    else oursEnd = line.Index;
                    theirs = after;
                    break;
                case '>' when start >= 0 && theirs >= 0:
                    blocks.Add(new(text[ours..oursEnd], text[theirs..line.Index], common, start, after - start));
                    start = -1;
                    break;
            }
        }
        if (start >= 0) throw new InvalidDataException("标记不完整。 / Incomplete conflict markers.");
        return new(text, blocks);
    }

    public string Resolve(IReadOnlyList<string> choices)
    {
        if (choices.Count != Blocks.Count || Blocks.Count == 0) throw new InvalidOperationException();
        var result = new StringBuilder();
        int from = 0;
        for (int i = 0; i < choices.Count; ++i)
        {
            var b = Blocks[i];
            result.Append(Source, from, b.Start - from).Append(choices[i]);
            from = b.Start + b.Length;
        }
        return result.Append(Source, from, Source.Length - from).ToString();
    }
}

public sealed partial class Repository
{
    public async Task<string?> Operation(CancellationToken token)
    {
        var dir = (await Git(["rev-parse", "--absolute-git-dir"], token)).TrimEnd('\r', '\n');
        bool Exists(string name) => Path.Exists(Path.Combine(dir, name));
        if (Exists("rebase-merge") || Exists("rebase-apply")) return "rebase";
        if (Exists("MERGE_HEAD")) return "merge";
        if (Exists("CHERRY_PICK_HEAD")) return "cherry-pick";
        if (Exists("REVERT_HEAD")) return "revert";
        return null;
    }

    public async Task Finish(string operation, bool abort)
    {
        if (await Operation(default) != operation) throw new InvalidOperationException("操作已变化。 / Operation changed.");
        await Git(["-c", "core.editor=true", operation, abort ? "--abort" : "--continue"], default);
    }

    public async Task<ConflictText?> ReadConflict(Change change)
    {
        var path = Path.Combine(Root, change.Path);
        var file = new FileInfo(path);
        if (!change.Conflict || !file.Exists || file.LinkTarget != null || file.Length > 2_000_000) return null;
        try
        {
            var raw = new UTF8Encoding(false, true).GetString(await File.ReadAllBytesAsync(path));
            if (raw.Contains('\0')) return null;
            return ConflictText.Parse(raw);
        }
        catch (DecoderFallbackException) { return null; }
    }

    public async Task Resolve(Change change, string mode, ConflictText? shown = null, string? text = null)
    {
        if (!change.Conflict || !(await Status(default)).Changes.Contains(change))
            throw new InvalidOperationException("请刷新冲突。 / Refresh conflicts.");
        switch (mode)
        {
            case "ours": case "theirs":
                await Git(["checkout", "--" + mode, "--", change.Path], default);
                break;
            case "delete":
                await Git(["rm", "--", change.Path], default);
                return;
            case "edit":
                if (shown == null || text == null || (await ReadConflict(change))?.Source != shown.Source)
                    throw new InvalidOperationException("文件已变化，请重新检查。 / File changed; review it again.");
                await File.WriteAllTextAsync(Path.Combine(Root, change.Path), text, new UTF8Encoding(false));
                break;
            case "stage": break;
            default: throw new ArgumentException(nameof(mode));
        }
        await Git(["add", "--", change.Path], default);
    }
}
