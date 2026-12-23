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
    public Assistant Assistant { get; set; } = new();
    public bool CheckUpdates { get; set; }
    public string SkippedVersion { get; set; } = "";
    public string Theme { get; set; } = "Default";
    public string Language { get; set; } = "";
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

public sealed partial class Repository
{
    public async Task<string[]> WatchPaths(CancellationToken token)
    {
        var metadata = await Git(["rev-parse", "--path-format=absolute", "--git-dir", "--git-common-dir"], token);
        return new[] { Root }.Concat(metadata.Split(['\r', '\n'], StringSplitOptions.RemoveEmptyEntries)
            .Select(Path.GetFullPath).Where(p => !p.StartsWith(Root + Path.DirectorySeparatorChar,
                StringComparison.OrdinalIgnoreCase))).Distinct(StringComparer.OrdinalIgnoreCase).ToArray();
    }
}
