using System.Text;
using System.Text.RegularExpressions;

namespace GitX.Client;

public sealed partial class Project
{
    public const string Protected = "!";
    public List<string> Lists { get; init; } = [];
    public Dictionary<string, string> Assignments { get; init; } = [];
    public Dictionary<string, string> Drafts { get; init; } = [];
    public string GroupOf(Change c) => Assignments.GetValueOrDefault(c.Path)
        ?? (c.Original == null ? null : Assignments.GetValueOrDefault(c.Original)) ?? "";
    public bool IsProtected(Change c) => GroupOf(c) == Protected ||
        (c.Original != null && Assignments.GetValueOrDefault(c.Original) == Protected);

    public void Assign(Change c, string list)
    {
        if (list.Length > 0 && list != Protected && !Lists.Contains(list)) Lists.Add(list);
        if (list == "") Assignments.Remove(c.Path);
        else Assignments[c.Path] = list;
        if (c.Code == 'R' && c.Original != null) Assignments.Remove(c.Original);
    }
}

public sealed record Hunk(string Header, string Patch);

public sealed partial class Repository
{
    private static string[] Paths(IEnumerable<Change> changes) => changes
        .SelectMany(c => c is { Code: 'R', Original: not null } ? new[] { c.Original, c.Path } : [c.Path])
        .Distinct().ToArray();

    public async Task CommitList(Project project, string list, string message, Snapshot shown)
    {
        if (list == Project.Protected || string.IsNullOrWhiteSpace(message)) throw new ArgumentException(nameof(list));
        var current = await Status(default);
        Change[] Selected(Snapshot snapshot) => snapshot.Changes.Where(c => project.GroupOf(c) == list && !project.IsProtected(c)).ToArray();
        var changes = Selected(current);
        if (changes.Length == 0 || current.Head != shown.Head || current.Branch != shown.Branch ||
            current.Changes.Any(c => c.Conflict) || !changes.SequenceEqual(Selected(shown)))
            throw new InvalidOperationException("请重新检查分组。 / Review the changelist again.");
        var added = changes.Where(c => c.Code == '?').Select(c => c.Path).ToArray();
        if (added.Length > 0) await Git(["add", "--intent-to-add", "--", .. added], default);
        await Git(["commit", "--only", "-F", "-", "--", .. Paths(changes)], default, message);
    }

    public async Task<string> Patch(IEnumerable<Change> selection, bool staged = false, bool binary = true)
    {
        var files = selection.ToArray();
        var patch = new StringBuilder();
        var tracked = files.Where(c => c.Code != '?').ToArray();
        string[] options = [.. (binary ? new[] { "--binary" } : Array.Empty<string>()), "--no-color", "--no-ext-diff", "--no-textconv", "--src-prefix=a/", "--dst-prefix=b/"];
        if (tracked.Length > 0)
        {
            string[] basis = staged || (await Status(default)).Unborn ? ["--cached"] : ["HEAD"];
            patch.Append(await Git(["diff", .. options, .. basis, "--", .. Paths(tracked)], default));
        }
        if (!staged)
            foreach (var c in files.Where(c => c.Code == '?'))
                patch.Append(await Git(["diff", "--no-index", .. options, "--", "/dev/null", c.Path], default, allowDifference: true));
        if (patch.ToString().Contains('\uFFFD')) throw new InvalidDataException("仅支持 UTF-8 补丁。 / UTF-8 patches only.");
        return patch.ToString();
    }

    public async Task<Hunk[]> Hunks(Change change)
    {
        if (change.Code != 'M') return [];
        var args = new List<string> { "diff", "--no-ext-diff", "--no-textconv", "--no-color", "--src-prefix=a/", "--dst-prefix=b/" };
        if (change.Staged) args.Add("--cached");
        args.AddRange(["--", change.Path]);
        var text = await Git(args.ToArray(), default, limit: 2_000_000);
        if (text.Contains('\uFFFD') || text.Contains("\nold mode ")) return [];
        var matches = Regex.Matches(text, "^@@ [^\\n]*", RegexOptions.Multiline);
        if (matches.Count == 0) return [];
        string header = text[..matches[0].Index];
        return matches.Select((m, i) => new Hunk(m.Value, header +
            text[m.Index..(i + 1 < matches.Count ? matches[i + 1].Index : text.Length)])).ToArray();
    }

    public async Task ApplyHunk(Change change, Hunk hunk, bool discard)
    {
        if ((discard && change.Staged) || !(await Hunks(change)).Contains(hunk))
            throw new InvalidOperationException("差异已变化，请刷新。 / Refresh the diff.");
        List<string> args = ["apply", "--whitespace=nowarn"];
        if (!discard) args.Add("--cached");
        if (discard || change.Staged) args.Add("--reverse");
        args.Add("-");
        await Git(args.ToArray(), default, input: hunk.Patch);
    }

    public Task<string> Discard(Change change)
    {
        if (change.Staged || change.Conflict || change.Code == '?') throw new InvalidOperationException();
        return Git(["restore", "--worktree", "--", change.Path], default);
    }
}
