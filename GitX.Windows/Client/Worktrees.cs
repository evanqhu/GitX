namespace GitX.Client;

public record Worktree(string Path, string Branch, bool Main, bool Locked, bool Stale);

public sealed partial class Repository
{
    public async Task<Worktree[]> Worktrees(CancellationToken token)
    {
        var raw = await Git(["worktree", "list", "--porcelain", "-z"], token);
        return raw.Split("\0\0", StringSplitOptions.RemoveEmptyEntries).Select((record, index) =>
        {
            var lines = record.Split('\0');
            string Value(string key) => lines.FirstOrDefault(s => s.StartsWith(key + " "))?[(key.Length + 1)..] ?? "";
            bool Has(string key) => lines.Any(s => s == key || s.StartsWith(key + " "));
            string branch = Value("branch");
            return new Worktree(Path.GetFullPath(Value("worktree")),
                branch.StartsWith("refs/heads/") ? branch[11..] : Value("HEAD")[..Math.Min(10, Value("HEAD").Length)],
                index == 0, Has("locked"), Has("prunable"));
        }).ToArray();
    }

    public async Task AddTree(string destination, string? newBranch, string start, bool detached)
    {
        if (!Path.IsPathFullyQualified(destination) || start.StartsWith('-') || newBranch?.StartsWith('-') == true)
            throw new ArgumentException(nameof(destination));
        List<string> args = ["worktree", "add"];
        if (detached) args.Add("--detach");
        else if (newBranch != null) args.AddRange(["-b", newBranch]);
        args.AddRange(["--", destination, start]);
        await Git(args.ToArray(), default);
    }

    public async Task ManageTree(Worktree tree, string operation, string? destination = null)
    {
        if (tree.Main || !(await Worktrees(default)).Contains(tree) ||
            ((operation is "remove" or "move") && string.Equals(tree.Path, Root, StringComparison.OrdinalIgnoreCase)))
            throw new InvalidOperationException("无法操作当前或主工作树。 / Can't modify the active or main worktree.");
        string[] args = operation switch
        {
            "lock" or "unlock" or "remove" => ["worktree", operation, "--", tree.Path],
            "move" when Path.IsPathFullyQualified(destination!) => ["worktree", "move", "--", tree.Path, destination!],
            _ => throw new ArgumentException(nameof(operation))
        };
        await Git(args, default);
    }

    public Task<string> PruneTrees() => Git(["worktree", "prune", "--expire=now"], default);
}
