using System.Globalization;

namespace GitX.Client;

public sealed class Activity
{
    public DateOnly Today { get; } = DateOnly.FromDateTime(DateTime.Now);
    public DateOnly Start => Today.AddDays(-364 - ((int)Today.DayOfWeek + 6) % 7);
    public Dictionary<DateOnly, int> Days { get; } = [];
    public Dictionary<string, int> Authors { get; } = [];
    public Dictionary<string, int> Files { get; } = [];
    public List<string> Unavailable { get; } = [];
    public int Projects { get; internal set; }
    public int[] Weeks => Enumerable.Range(0, 53).Select(i =>
        Enumerable.Range(0, 7).Sum(d => Days.GetValueOrDefault(Start.AddDays(i * 7 + d)))).ToArray();

    public (int Current, int Longest) Streaks()
    {
        int current = 0, best = 0;
        var last = Days.ContainsKey(Today) ? Today : Today.AddDays(-1);
        for (var day = Start; day <= last; day = day.AddDays(1))
        {
            current = Days.ContainsKey(day) ? current + 1 : 0;
            best = Math.Max(current, best);
        }
        return (current, best);
    }
}

public sealed partial class Repository
{
    public static async Task<Activity> Statistics(IEnumerable<string> roots, CancellationToken token)
    {
        var activity = new Activity();
        HashSet<string> seen = new(OperatingSystem.IsWindows() ? StringComparer.OrdinalIgnoreCase : StringComparer.Ordinal);
        var pathsToRead = roots.ToArray();
        foreach (var path in pathsToRead)
        {
            token.ThrowIfCancellationRequested();
            try
            {
                var project = await Open(path, token).ConfigureAwait(false);
                var common = (await project.Git(["rev-parse", "--path-format=absolute", "--git-common-dir"], token)
                    .ConfigureAwait(false)).TrimEnd('\r', '\n');
                if (!seen.Add(Path.GetFullPath(common))) continue;
                var history = await project.Git(["log", "--all", "--since=375 days ago", "--date=short", "--format=%ad%x09%aN"], token)
                    .ConfigureAwait(false);
                var paths = await project.Git(["log", "--all", "-n", "300", "--name-only", "-z", "--format="], token)
                    .ConfigureAwait(false);
                activity.Projects++;
                foreach (var line in history.Split('\n'))
                {
                    if (line.Length < 12 || !DateOnly.TryParseExact(line[..10], "yyyy-MM-dd", CultureInfo.InvariantCulture,
                        DateTimeStyles.None, out var date) || date < activity.Start || date > activity.Today) continue;
                    activity.Days[date] = activity.Days.GetValueOrDefault(date) + 1;
                    string author = line[11..].TrimEnd('\r');
                    activity.Authors[author] = activity.Authors.GetValueOrDefault(author) + 1;
                }
                foreach (var name in paths.Split('\0', StringSplitOptions.RemoveEmptyEntries))
                {
                    var key = pathsToRead.Length == 1 ? name : Path.GetFileName(project.Root) + " / " + name;
                    activity.Files[key] = activity.Files.GetValueOrDefault(key) + 1;
                }
            }
            catch (Exception e) when (e is IOException or System.ComponentModel.Win32Exception or UnauthorizedAccessException)
            {
                activity.Unavailable.Add(path);
            }
        }
        return activity;
    }
}
