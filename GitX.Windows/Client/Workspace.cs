using System.Text.Json;
using System.Xml.Linq;

namespace GitX.Client;

public sealed partial class Project
{
    public required string Root { get; init; }
    public string Group { get; set; } = "";
    public string Alias { get; set; } = "";
    public bool Pinned { get; set; }
    public string Draft { get; set; } = "";
    public string Name => Alias.Length > 0 ? Alias : Path.GetFileName(Root);
}

public sealed class WorkspaceState
{
    public List<Project> Projects { get; init; } = [];
    public List<string> Groups { get; init; } = [];
    public HashSet<string> CollapsedGroups { get; init; } = [];
    public Assistant Assistant { get; set; } = new();
    public bool CheckUpdates { get; set; }
    public string SkippedVersion { get; set; } = "";
    public string Theme { get; set; } = "Default";
    public string Language { get; set; } = "";

    public void AddGroup(string name)
    {
        var trimmed = name.Trim();
        if (trimmed.Length == 0) return;
        if (!Groups.Contains(trimmed, StringComparer.OrdinalIgnoreCase))
            Groups.Add(trimmed);
    }

    public void RenameGroup(string oldName, string newName)
    {
        var from = oldName.Trim();
        var to = newName.Trim();
        if (from.Length == 0 || to.Length == 0 || string.Equals(from, to, StringComparison.Ordinal)) return;
        var idx = Groups.FindIndex(g => string.Equals(g, from, StringComparison.OrdinalIgnoreCase));
        if (idx >= 0) Groups[idx] = to;
        else if (!Groups.Contains(to, StringComparer.OrdinalIgnoreCase)) Groups.Add(to);
        for (int i = Groups.Count - 1; i >= 0; i--)
            if (i != idx && string.Equals(Groups[i], to, StringComparison.OrdinalIgnoreCase) && idx >= 0)
                Groups.RemoveAt(i);
        foreach (var p in Projects)
            if (string.Equals(p.Group, from, StringComparison.OrdinalIgnoreCase))
                p.Group = to;
        if (CollapsedGroups.Remove(from)) CollapsedGroups.Add(to);
    }

    public void DeleteGroup(string name)
    {
        var target = name.Trim();
        if (target.Length == 0) return;
        Groups.RemoveAll(g => string.Equals(g, target, StringComparison.OrdinalIgnoreCase));
        foreach (var p in Projects)
            if (string.Equals(p.Group, target, StringComparison.OrdinalIgnoreCase))
                p.Group = "";
        CollapsedGroups.Remove(target);
    }

    public Project Remember(string root)
    {
        root = Path.TrimEndingDirectorySeparator(Path.GetFullPath(root));
        var p = Projects.Find(x => string.Equals(x.Root, root, StringComparison.OrdinalIgnoreCase));
        if (p == null) { p = new Project { Root = root }; Projects.Add(p); }
        return p;
    }

    public static WorkspaceState Load(string file)
    {
        if (!File.Exists(file)) return new();
        return JsonSerializer.Deserialize<WorkspaceState>(File.ReadAllBytes(file)) ?? new();
    }

    public void Save(string file)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(file)!);
        var tmp = file + "." + Guid.NewGuid() + ".tmp";
        try
        {
            File.WriteAllBytes(tmp, JsonSerializer.SerializeToUtf8Bytes(this));
            File.Move(tmp, file, true);
        }
        finally { File.Delete(tmp); }
    }

    public static IEnumerable<string> Scan(string root, int depth = 3)
    {
        if (Directory.Exists(Path.Combine(root, ".git")) || File.Exists(Path.Combine(root, ".git")))
        {
            yield return root;
            yield break;
        }
        if (depth < 1) yield break;
        var options = new EnumerationOptions { IgnoreInaccessible = true, AttributesToSkip = FileAttributes.ReparsePoint };
        foreach (var path in Directory.EnumerateDirectories(root, "*", options))
            if (Path.GetFileName(path) is not (".git" or "node_modules" or ".vs"))
                foreach (var match in Scan(path, depth - 1)) yield return match;
    }

    public static IEnumerable<(string Path, string Group)> ImportBookmarks(string file)
    {
        var xml = XDocument.Load(file);
        foreach (var node in xml.Descendants().Where(n => n.Name.LocalName == "Path"))
        {
            if (!Path.IsPathFullyQualified(node.Value) || !Directory.Exists(node.Value)) continue;
            var groups = node.Ancestors().Where(a => a.Name.LocalName.Contains("Folder"))
                .Select(a => a.Elements().FirstOrDefault(e => e.Name.LocalName == "Name")?.Value)
                .Where(s => !string.IsNullOrEmpty(s)).Reverse();
            yield return (node.Value, string.Join(" / ", groups));
        }
    }
}

public sealed record RepoSummary(string Root, bool Available, string Branch, int DirtyCount,
    int ConflictCount, int Ahead, int Behind, string LastSubject, long LastTimestamp);

public sealed partial class Repository
{
    public static async Task<RepoSummary> QuickSummary(string root, CancellationToken token = default)
    {
        if (string.IsNullOrWhiteSpace(root) || !Directory.Exists(root))
            return new(root, false, "", 0, 0, 0, 0, "", 0);
        try
        {
            var repo = await Open(root, token).ConfigureAwait(false);
            var rawStatus = await repo.Git(["--no-optional-locks", "status", "--porcelain=v2", "--branch", "-z", "-uall"], token)
                .ConfigureAwait(false);
            var snap = Snapshot.Parse(rawStatus);
            int ahead = 0, behind = 0;
            foreach (var rec in rawStatus.Split('\0'))
            {
                if (!rec.StartsWith("# branch.ab ")) continue;
                foreach (var part in rec["# branch.ab ".Length..].Split(' ', StringSplitOptions.RemoveEmptyEntries))
                {
                    if (part.StartsWith('+')) int.TryParse(part[1..], out ahead);
                    else if (part.StartsWith('-')) int.TryParse(part[1..], out behind);
                }
            }
            int dirty = snap.Changes.Select(c => c.Path).Distinct(StringComparer.Ordinal).Count();
            int conflicts = snap.Changes.Count(c => c.Conflict);
            string subject = "";
            long ts = 0;
            try
            {
                var log = await repo.Git(["log", "-1", "--format=%at%x1f%s"], token).ConfigureAwait(false);
                var fields = log.Trim('\r', '\n').Split('\u001f', 2);
                if (fields.Length >= 2)
                {
                    long.TryParse(fields[0], out ts);
                    subject = fields[1];
                }
            }
            catch (IOException) { }
            return new(repo.Root, true, snap.Branch, dirty, conflicts, ahead, behind, subject, ts);
        }
        catch (Exception e) when (e is IOException or FileNotFoundException or System.ComponentModel.Win32Exception or UnauthorizedAccessException)
        {
            return new(root, false, "", 0, 0, 0, 0, "", 0);
        }
    }

    public async Task<string[]> WatchPaths(CancellationToken token)
    {
        var metadata = await Git(["rev-parse", "--path-format=absolute", "--git-dir", "--git-common-dir"], token);
        return new[] { Root }.Concat(metadata.Split(['\r', '\n'], StringSplitOptions.RemoveEmptyEntries)
            .Select(Path.GetFullPath).Where(p => !p.StartsWith(Root + Path.DirectorySeparatorChar,
                StringComparison.OrdinalIgnoreCase))).Distinct(StringComparer.OrdinalIgnoreCase).ToArray();
    }
}
