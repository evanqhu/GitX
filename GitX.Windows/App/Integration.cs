using GitX.Client;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;

namespace GitX.Desktop;

public sealed partial class MainWindow
{
    private string? operation;

    private void IntegrationMenus()
    {
        var trees = Menu(T("工作树", "Worktrees"));
        Entry(trees, T("创建并打开", "Create and open"), NewTree);
        Entry(trees, T("切换或管理", "Switch or manage"), ManageTrees);
        Entry(trees, T("清理失效记录", "Prune stale records"), async () =>
        {
            var stale = (await repo!.Worktrees(lifetime.Token)).Where(t => t.Stale).Select(t => t.Path).ToArray();
            if (stale.Length == 0) { Notice.Text = T("没有失效记录", "No stale records"); return; }
            if (await Ask(T("清理失效记录？", "Prune stale records?"), Note(string.Join("\n", stale))))
                await RunGit(() => repo.PruneTrees());
        });
        var merge = Menu(T("冲突", "Conflicts"));
        Entry(merge, T("逐块解决…", "Resolve blocks…"), ResolveBlocks);
        foreach (var (name, key) in new[] {
            (T("保留当前版本", "Use ours"), "ours"), (T("采用传入版本", "Use theirs"), "theirs"),
            (T("标记已在外部解决", "Stage external resolution"), "stage"), (T("删除冲突文件", "Delete conflicted file"), "delete") })
            Entry(merge, name, async () =>
            {
                var change = SelectedFile;
                if (!change.Conflict) throw new InvalidOperationException(T("请选择冲突文件", "Select a conflict"));
                if (await Ask(name, Note(change.Path + "\n" + ConflictHint), name))
                    await RunGit(() => repo!.Resolve(change, key));
            });
        Entry(merge, T("继续当前操作", "Continue operation"), () => Finish(false));
        Entry(merge, T("中止当前操作", "Abort operation"), () => Finish(true));
    }

    private string ConflictHint => operation == "rebase"
        ? T("变基时，当前指目标分支，传入指重放的提交。", "Rebase: ours is the base, theirs is the replayed commit.")
        : T("将更新工作区和暂存区。", "This updates the working tree and index.");

    private async Task Finish(bool abort)
    {
        if (operation is not string op) { Notice.Text = T("没有进行中的操作", "No operation in progress"); return; }
        if (!abort && (await repo!.Status(lifetime.Token)).Changes.Any(c => c.Staged && ActiveProject.IsProtected(c)))
            throw new InvalidOperationException(T("暂存区包含受保护文件", "Index contains protected files"));
        if (await Ask(abort ? T("中止并撤销解决结果？", "Abort and undo resolutions?") : T("继续操作？", "Continue operation?"),
            Note(op + "\n" + repo!.Root))) await RunGit(() => repo.Finish(op, abort));
    }

    private async Task ResolveBlocks()
    {
        var c = SelectedFile;
        var doc = await repo!.ReadConflict(c);
        if (doc == null || doc.Blocks.Count == 0)
        {
            Notice.Text = T("请使用整文件选项或在外部解决。", "Choose a whole-file version or resolve externally.");
            return;
        }
        var results = new List<string>();
        for (int i = 0; i < doc.Blocks.Count; i++)
        {
            var block = doc.Blocks[i];
            var options = Choices(ConflictHint, [T("当前", "Ours"), T("传入", "Theirs"),
                T("当前 + 传入", "Ours + theirs"), T("传入 + 当前", "Theirs + ours"), T("手动编辑", "Edit")]);
            var edit = new TextBox { Header = T("结果", "Result"), Text = block.Ours, AcceptsReturn = true, MinHeight = 70, MaxHeight = 220 };
            string[] values = [block.Ours, block.Theirs, block.Ours + block.Theirs, block.Theirs + block.Ours];
            options.SelectionChanged += (_, _) => { if (options.SelectedIndex is >= 0 and < 4) edit.Text = values[options.SelectedIndex]; };
            var panel = Form(Note(T("当前", "Ours") + "\n" + block.Ours), Note(T("传入", "Theirs") + "\n" + block.Theirs));
            if (block.Base != null) panel.Children.Add(Note(T("共同祖先", "Base") + "\n" + block.Base));
            panel.Children.Add(options);
            panel.Children.Add(edit);
            if (!await Ask($"{c.Path}   {i + 1}/{doc.Blocks.Count}", panel, T("下一步", "Next"))) return;
            string newline = doc.Source.Contains("\r\n") ? "\r\n" : "\n";
            results.Add(edit.Text.ReplaceLineEndings(newline));
        }
        var text = doc.Resolve(results);
        if (await Ask(T("保存并标记已解决？", "Save and stage resolution?"), Note(text)))
            await RunGit(() => repo.Resolve(c, "edit", doc, text));
    }

    private async Task NewTree()
    {
        if (await Folder() is not string parent) return;
        var branches = await repo!.Names("local", lifetime.Token);
        var mode = Choices(T("模式", "Mode"), [T("新分支", "New branch"), T("已有分支", "Existing branch"), T("游离 HEAD", "Detached HEAD")]);
        var name = new TextBox { Header = T("新分支名称", "New branch") };
        var branch = Choices(T("已有分支", "Existing branch"), branches);
        var start = showingHistory && History.SelectedItem is LogItem row ? row.Value.Hash : "HEAD";
        var folder = new TextBox { Header = T("新目录名", "Folder name") };
        if (!await Ask(T("创建工作树", "Create worktree"), Form(Note(parent + "\n" + start), folder, mode, name, branch))) return;
        string leaf = folder.Text.Trim();
        if (leaf is "" or "." or ".." || Path.GetFileName(leaf) != leaf || leaf.IndexOfAny(Path.GetInvalidFileNameChars()) >= 0)
            throw new ArgumentException(nameof(folder));
        var path = Path.Combine(parent, leaf);
        if (mode.SelectedIndex == 1) start = (string?)branch.SelectedItem ?? throw new InvalidOperationException();
        await repo.AddTree(path, mode.SelectedIndex == 0 ? name.Text.Trim() : null, start, mode.SelectedIndex == 2);
        await Switch(path);
    }

    private async Task ManageTrees()
    {
        var trees = await repo!.Worktrees(lifetime.Token);
        var list = Choices(T("目录", "Directory"), trees.Select(t => $"{(t.Locked ? "🔒 " : "")}{t.Branch}   {t.Path}"));
        var action = Choices(T("操作", "Action"), [T("打开", "Open"), T("锁定", "Lock"), T("解锁", "Unlock"), T("移动", "Move"), T("移除", "Remove")]);
        if (!await Ask(T("管理工作树", "Manage worktrees"), Form(list, action))) return;
        var tree = trees[list.SelectedIndex];
        if (action.SelectedIndex == 0) { await Switch(tree.Path); return; }
        string[] keys = ["", "lock", "unlock", "move", "remove"];
        string? target = null;
        if (action.SelectedIndex == 3)
        {
            if (await Folder() is not string folder) return;
            target = Path.Combine(folder, Path.GetFileName(tree.Path));
        }
        if (action.SelectedIndex == 4 && !await Ask(T("确认移除整个工作树目录？", "Remove the worktree directory?"), Note(tree.Path))) return;
        await RunGit(() => repo.ManageTree(tree, keys[action.SelectedIndex], target));
    }
}
