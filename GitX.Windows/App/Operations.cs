using GitX.Client;
using Microsoft.UI.Xaml.Controls;

namespace GitX.Desktop;

public sealed partial class MainWindow
{
    private async Task RunGit(Func<Task> operation)
    {
        var current = repo!;
        try { await operation(); }
        catch
        {
            // Merge, pull and cherry-pick can fail after changing the worktree.
            try { await Load(current); } catch { QueueRefresh(); }
            throw;
        }
        await Load(current);
    }

    private async Task CreateRepository(bool clone)
    {
        if (await Folder() is not string parent) return;
        var source = new TextBox { Header = T("仓库地址", "Repository URL"), PlaceholderText = "https://… / git@…" };
        var name = new TextBox { Header = T("新目录名", "New folder name") };
        var body = clone ? Form(source, name, Note(parent)) : Form(name, Note(parent));
        if (!await Ask(clone ? T("克隆仓库", "Clone") : T("新建仓库", "Initialize"), body)) return;
        var leaf = name.Text.Trim();
        if (leaf is "" or "." or ".." || Path.GetFileName(leaf) != leaf || leaf.IndexOfAny(Path.GetInvalidFileNameChars()) >= 0
            || (clone && string.IsNullOrWhiteSpace(source.Text))) throw new ArgumentException(T("请检查地址和目录名。", "Check the URL and folder name."));
        var dest = Path.Combine(parent, leaf);
        if (Directory.Exists(dest)) throw new IOException(T("目录已存在。", "Folder already exists."));
        await Switch(await Repository.Create(dest, clone ? source.Text.Trim() : null, lifetime.Token));
    }

    private void GitMenus()
    {
        var sync = Menu(T("同步", "Sync"));
        Entry(sync, T("获取并清理远程引用", "Fetch and prune"), () => RunGit(() => repo!.Fetch(lifetime.Token)));
        Entry(sync, T("获取所有已打开仓库", "Fetch all open projects"), async () =>
        {
            var failures = new List<string>();
            foreach (var p in tabs)
            {
                try { await (await Repository.Open(p.Root, lifetime.Token)).Fetch(lifetime.Token); }
                catch (Exception ex) { failures.Add(p.Name + "  " + ex.Message); }
            }
            await Load(repo!);
            if (failures.Count > 0) Notice.Text = string.Join("\n", failures);
        });
        Entry(sync, T("拉取", "Pull"), () => Pull(false));
        Entry(sync, T("拉取并变基", "Pull with rebase"), () => Pull(true));
        Entry(sync, T("推送…", "Push…"), Push);
        Entry(sync, T("添加远程仓库", "Add remote"), async () =>
        {
            var name = new TextBox { Header = T("名称", "Name"), Text = "origin" };
            var url = new TextBox { Header = "HTTPS / SSH" };
            if (await Ask(T("添加远程仓库", "Add remote"), Form(name, url)) && url.Text.Trim().Length > 0)
                await RunGit(() => repo!.Action("remote", name.Text.Trim(), url.Text.Trim()));
        });

        var refs = Menu(T("分支与贮藏", "Branches"));
        void Choose(string zh, string en, string op, string kind = "local") =>
            Entry(refs, T(zh, en), () => ChooseRef(T(zh, en), op, kind));
        void New(string zh, string en, string op) =>
            Entry(refs, T(zh, en), () => CreateRef(T(zh, en), op));
        New("新建分支", "New branch", "create");
        Choose("切换本地分支", "Switch branch", "switch");
        Choose("跟踪远程分支", "Track remote branch", "track", "tracking");
        Choose("合并到当前分支", "Merge into current", "merge");
        Choose("删除已合并分支", "Delete merged branch", "delete");
        New("新建标签", "New tag", "tag");
        Choose("推送标签至 origin", "Push tag to origin", "publish", "tag");
        Choose("删除本地标签", "Delete local tag", "untag", "tag");
        New("贮藏全部（含未跟踪）", "Stash all including untracked", "stash");
        Choose("应用贮藏", "Apply stash", "apply", "stash");
        Choose("弹出贮藏", "Pop stash", "pop", "stash");
        Choose("丢弃贮藏", "Drop stash", "drop", "stash");
        var history = Menu(T("提交操作", "Commit"));
        void At(string zh, string en, string op) => Entry(history, T(zh, en), async () =>
        {
            if (!showingHistory || History.SelectedItem is not LogItem item)
                throw new InvalidOperationException(T("请先在提交历史中选择记录。", "Select a commit in History first."));
            var c = item.Value;
            var info = $"{c.ShortHash}  {c.Subject}\n{repo!.Root}";
            if (op == "hard") info += T("\n将永久丢弃本地已跟踪的更改。", "\nLocal tracked changes will be permanently lost.");
            if (await Ask(T(zh, en), Note(info), T(zh, en))) await RunGit(() => repo.Action(op, c.Hash));
        });
        At("拣选提交", "Cherry-pick", "pick");
        At("回退提交", "Revert", "revert");
        At("重置并保留暂存", "Reset soft", "soft");
        At("重置并取消暂存", "Reset mixed", "mixed");
        At("硬重置并丢弃更改", "Reset hard", "hard");
    }

    private async Task CreateRef(string title, string operation)
    {
        var name = new TextBox { Header = operation == "stash" ? T("说明", "Message") : T("名称", "Name") };
        string start = showingHistory && History.SelectedItem is LogItem item && operation != "stash" ? item.Value.Hash : "HEAD";
        if (await Ask(title, Form(name, Note(start))) && !string.IsNullOrWhiteSpace(name.Text))
            await RunGit(() => repo!.Action(operation, name.Text.Trim(), start));
    }

    private async Task ChooseRef(string title, string operation, string kind)
    {
        var names = await repo!.Names(kind, lifetime.Token);
        if (names.Length == 0) { Notice.Text = T("没有可选记录", "No entries"); return; }
        var choice = Choices(repo.Root, names);
        if (!await Ask(title, choice, title)) return;
        string name = names[choice.SelectedIndex];
        if (kind == "stash" && !(await repo.Names(kind, lifetime.Token)).SequenceEqual(names))
            throw new InvalidOperationException(T("贮藏列表已变化", "Stashes changed"));
        await RunGit(() => repo.Action(operation, name));
    }

    private async Task Pull(bool rebase)
    {
        if (await Ask(rebase ? T("拉取并变基", "Pull with rebase") : T("拉取", "Pull"), Note(snapshot!.Branch + "\n" + repo!.Root)))
            await RunGit(() => repo.Pull(rebase));
    }

    private async Task Push()
    {
        var remotes = await repo!.Names("remote", lifetime.Token);
        if (remotes.Length == 0) { Notice.Text = T("请先添加远程仓库", "Add a remote first"); return; }
        var remote = Choices(T("目标", "Destination"), remotes, Array.IndexOf(remotes, "origin"));
        var tags = new CheckBox { Content = T("包含全部标签", "Include all tags") };
        var lease = new CheckBox { Content = T("受保护的强制推送", "Force with lease") };
        string branch = snapshot!.Branch;
        if (!await Ask(T("推送", "Push"), Form(Note(branch + " → " + branch), remote, tags, lease), T("推送", "Push"))) return;
        await RunGit(() => repo.Push(remotes[remote.SelectedIndex], branch, tags.IsChecked == true, lease.IsChecked == true));
    }
}
