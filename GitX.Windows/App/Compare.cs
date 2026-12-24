using GitX.Client;
using Microsoft.UI.Xaml.Controls;

namespace GitX.Desktop;

public sealed partial class MainWindow
{
    private CompareEndpoint? pinnedCompareBase;

    private void CompareMenu()
    {
        var menu = Menu(T("对比", "Compare"));
        Entry(menu, T("统一版本对比…", "Compare revisions…"), OpenComparePicker);
        Entry(menu, T("对比当前提交与工作区", "Compare selected commit vs working tree"), async () =>
        {
            var commit = showingHistory && History.SelectedItem is LogItem row ? row.Value : null;
            if (commit == null) throw new InvalidOperationException(T("请先在提交历史中选择提交。", "Select a commit in History first."));
            var baseEnd = new CompareEndpoint("commit", commit.Hash, $"{commit.ShortHash}  {commit.Subject}");
            await ShowCompareResult(baseEnd, CompareEndpoint.WorkingTree(T("当前工作区", "Working tree")), false);
        });
        Entry(menu, T("固定当前提交为对比基准", "Pin selected commit as compare base"), () =>
        {
            var commit = showingHistory && History.SelectedItem is LogItem row ? row.Value : null;
            if (commit == null) throw new InvalidOperationException(T("请先在提交历史中选择提交。", "Select a commit in History first."));
            pinnedCompareBase = new CompareEndpoint("commit", commit.Hash, $"{commit.ShortHash}  {commit.Subject}");
            BuildToolbar();
            Notice.Text = T($"已固定对比基准：{commit.ShortHash}", $"Pinned compare base: {commit.ShortHash}");
            return Task.CompletedTask;
        });
        if (pinnedCompareBase != null)
        {
            var shortLabel = pinnedCompareBase.Ref[..Math.Min(7, pinnedCompareBase.Ref.Length)];
            Entry(menu, T($"与固定基准 ({shortLabel}) 对比", $"Compare with pinned ({shortLabel})"), async () =>
            {
                var target = showingHistory && History.SelectedItem is LogItem row && row.Value.Hash != pinnedCompareBase.Ref
                    ? new CompareEndpoint("commit", row.Value.Hash, $"{row.Value.ShortHash}  {row.Value.Subject}")
                    : CompareEndpoint.WorkingTree(T("当前工作区", "Working tree"));
                await ShowCompareResult(pinnedCompareBase, target, false);
            });
            Entry(menu, T($"清除固定基准 ({shortLabel})", $"Clear pinned base ({shortLabel})"), () =>
            {
                pinnedCompareBase = null;
                BuildToolbar();
                Notice.Text = T("已清除固定对比基准", "Cleared pinned compare base");
                return Task.CompletedTask;
            });
        }
    }

    private async Task<CompareEndpoint[]> LoadCompareEndpoints()
    {
        var list = new List<CompareEndpoint>
        {
            CompareEndpoint.WorkingTree(T("当前工作区", "Working tree"))
        };
        foreach (var b in await repo!.Names("local", lifetime.Token))
            list.Add(new("branch", b, T($"[本地] {b}", $"[Branch] {b}")));
        foreach (var r in await repo.Names("tracking", lifetime.Token))
            list.Add(new("remote", r, T($"[远程] {r}", $"[Remote] {r}")));
        foreach (var t in await repo.Names("tag", lifetime.Token))
            list.Add(new("tag", t, T($"[标签] {t}", $"[Tag] {t}")));
        foreach (var s in await repo.Names("stash", lifetime.Token))
        {
            var refName = s.Split(' ')[0];
            list.Add(new("stash", refName, $"[Stash] {s}"));
        }
        foreach (var c in commits.Take(100))
            list.Add(new("commit", c.Hash, $"{c.ShortHash}  {c.Subject}"));
        return list.ToArray();
    }

    private async Task OpenComparePicker()
    {
        var endpoints = await LoadCompareEndpoints();
        if (endpoints.Length < 2) { Notice.Text = T("没有足够的对比端点", "Not enough revisions to compare"); return; }
        int branchIndex = Array.FindIndex(endpoints, e => e.Kind == "branch" && e.Ref == snapshot?.Branch);
        var baseBox = Choices(T("基准 (Base)", "Base"), endpoints.Select(e => e.Label), branchIndex >= 0 ? branchIndex : 0);
        var targetBox = Choices(T("目标 (Target)", "Target"), endpoints.Select(e => e.Label), 0);
        var swap = new CheckBox { Content = T("互换基准与目标", "Swap base and target") };
        var mode = Choices(T("模式", "Mode"),
        [
            T("直接对比 (A..B)", "Direct (A..B)"),
            T("分支增量 (A...B)", "Changes since merge base (A...B)")
        ], 0);
        if (!await Ask(T("统一版本对比", "Compare revisions"), Form(baseBox, targetBox, swap, mode), T("开始对比", "Compare"))) return;
        var baseEnd = endpoints[baseBox.SelectedIndex];
        var targetEnd = endpoints[targetBox.SelectedIndex];
        if (swap.IsChecked == true) (baseEnd, targetEnd) = (targetEnd, baseEnd);
        await ShowCompareResult(baseEnd, targetEnd, mode.SelectedIndex == 1);
    }

    private async Task ShowCompareResult(CompareEndpoint baseEnd, CompareEndpoint targetEnd, bool threeDot)
    {
        var summary = await repo!.Compare(baseEnd, targetEnd, threeDot, lifetime.Token);
        var sep = threeDot && !baseEnd.IsWorkingTree && !targetEnd.IsWorkingTree ? "..." : "..";
        var header = $"{baseEnd.Label}  {sep}  {targetEnd.Label}\n" +
            T($"{summary.Files.Length} 个文件   +{summary.TotalAdditions} / -{summary.TotalDeletions}",
              $"{summary.Files.Length} files   +{summary.TotalAdditions} / -{summary.TotalDeletions}");
        if (!baseEnd.IsWorkingTree && !targetEnd.IsWorkingTree)
            header += T($"   ·   领先 {summary.Ahead.Length} / 落后 {summary.BehindCount}",
                        $"   ·   Ahead {summary.Ahead.Length} / Behind {summary.BehindCount}");
        if (summary.Files.Length == 0 && summary.Ahead.Length == 0)
        {
            await Ask(T("版本对比结果", "Comparison"), Note(header + "\n\n" + T("没有差异。", "No differences.")), T("关闭", "Close"));
            return;
        }
        var query = new TextBox { PlaceholderText = T("筛选变更文件路径", "Filter changed file paths") };
        var list = new ListView { Height = 260 };
        var action = Choices(T("操作", "Action"),
        [
            T("在主预览区查看文件差异", "Show file diff in preview"),
            T("查看文件历史", "Open file history"),
            T("查看逐行追溯 (Blame)", "Open Blame")
        ]);
        void Fill()
        {
            list.Items.Clear();
            var q = query.Text.Trim();
            foreach (var f in summary.Files)
            {
                var name = f.OldPath != null ? $"{f.OldPath} → {f.Path}" : f.Path;
                if (q.Length > 0 && !name.Contains(q, StringComparison.OrdinalIgnoreCase)) continue;
                var stat = f.IsBinary ? "Binary" : $"+{f.Additions} -{f.Deletions}";
                list.Items.Add(new ListViewItem { Content = $"[{f.Status}] {name}   ({stat})", Tag = f });
            }
            if (list.Items.Count > 0) list.SelectedIndex = 0;
        }
        query.TextChanged += (_, _) => Fill();
        Fill();
        var body = Form(Note(header), query, list, action);
        if (summary.Ahead.Length > 0)
        {
            var commitLines = string.Join("\n", summary.Ahead.Take(12).Select(c => $"{c.ShortHash}  {c.Author}  —  {c.Subject}"));
            body.Children.Add(Note(T("领先提交：", "Commits ahead:") + "\n" + commitLines));
        }
        if (!await Ask(T("版本对比结果", "Comparison"), body, T("执行", "Open"))) return;
        if (list.SelectedItem is not ListViewItem { Tag: CompareFile selected }) return;
        switch (action.SelectedIndex)
        {
            case 0:
                var diff = await repo.CompareFileDiff(baseEnd, targetEnd, threeDot, selected.Path, selected.OldPath, lifetime.Token);
                ShowDiffInPreview($"{selected.Path}  ({sep})", diff);
                break;
            case 1:
                await OpenFileHistory(selected.Path, targetEnd.IsWorkingTree ? null : targetEnd.Ref);
                break;
            case 2:
                await OpenBlame(selected.Path, targetEnd.IsWorkingTree ? null : targetEnd.Ref);
                break;
        }
    }
}
