using GitX.Client;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Windows.UI;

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
        var dark = IsDark;
        var dialog = new ContentDialog
        {
            PrimaryButtonText = clone ? T("开始克隆", "Clone") : T("创建仓库", "Create Repository"),
            CloseButtonText = T("取消", "Cancel"),
            DefaultButton = ContentDialogButton.Primary
        };
        ConfigureSheetDialog(dialog, 540);

        var root = new StackPanel { Spacing = 12, MinWidth = 500 };
        root.Children.Add(clone
            ? SheetHeader(
                T("从 URL 克隆仓库", "Clone Repository from URL"),
                T("支持 HTTPS、SSH 或本地路径，克隆完成后自动加入列表", "Supports HTTPS, SSH or local path; automatically added after cloning"),
                "\uE896", Windows.UI.Color.FromArgb(255, 0x3B, 0x82, 0xF6))
            : SheetHeader(
                T("新建本地 Git 仓库", "Initialize Local Git Repository"),
                T("在指定目录初始化 Git 仓库并自动加入 GitX", "Initialize a new Git repository and add it to GitX"),
                "\uE8F4", Windows.UI.Color.FromArgb(255, 0x10, 0xB9, 0x81)));

        var urlBox = new TextBox
        {
            PlaceholderText = "https://github.com/user/repo.git",
            FontFamily = new Microsoft.UI.Xaml.Media.FontFamily("Consolas"),
            CornerRadius = new CornerRadius(8), FontSize = 12.5
        };
        var parentBox = new TextBox
        {
            Text = DefaultWorkspaceParent(),
            FontFamily = new Microsoft.UI.Xaml.Media.FontFamily("Consolas"),
            CornerRadius = new CornerRadius(8), FontSize = 12
        };
        var browseBtn = new Button { Content = T("浏览…", "Browse…"), CornerRadius = new CornerRadius(8), Padding = new Thickness(12, 6, 12, 6) };
        browseBtn.Click += async (_, _) =>
        {
            if (await Folder() is string folder) parentBox.Text = folder;
        };
        var parentGrid = new Grid { ColumnSpacing = 8 };
        parentGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        parentGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        parentGrid.Children.Add(parentBox);
        Grid.SetColumn(browseBtn, 1);
        parentGrid.Children.Add(browseBtn);

        var nameBox = new TextBox
        {
            PlaceholderText = clone ? T("默认自动从 URL 提取", "Auto-derived from URL") : T("例如：my-project", "e.g. my-project"),
            FontFamily = new Microsoft.UI.Xaml.Media.FontFamily("Consolas"),
            CornerRadius = new CornerRadius(8), FontSize = 12.5
        };
        var previewText = new TextBlock
        {
            FontFamily = new Microsoft.UI.Xaml.Media.FontFamily("Consolas"),
            FontSize = 11, Foreground = GitXPalette.TextSecondary(dark),
            TextWrapping = TextWrapping.Wrap
        };
        var warningBanner = SheetWarningBanner(out var warningText);

        var fields = new List<UIElement>();
        if (clone) fields.Add(SheetFieldRow(T("仓库地址 (URL)", "Repository URL"), urlBox));
        fields.Add(SheetFieldRow(T("目标父目录", "Destination Parent Folder"), parentGrid));
        fields.Add(SheetFieldRow(clone ? T("文件夹名（可选）", "Folder Name (optional)") : T("仓库目录名", "Repository Folder Name"), nameBox));
        fields.Add(previewText);

        root.Children.Add(SheetCard([.. fields]));
        root.Children.Add(warningBanner);
        dialog.Content = root;

        string ResolvedLeaf() =>
            nameBox.Text.Trim().Length > 0 ? nameBox.Text.Trim()
            : clone ? Repository.DeriveRepoFolderName(urlBox.Text) : "";

        string? Validate()
        {
            var url = urlBox.Text.Trim();
            if (clone && url.Length == 0) return T("请输入仓库地址 (HTTPS / SSH / 本地路径)", "Enter a repository URL");
            var parent = parentBox.Text.Trim();
            if (parent.Length == 0 || !Path.IsPathFullyQualified(parent))
                return T("目标父目录必须是完整绝对路径", "Destination parent must be an absolute path");
            var leaf = ResolvedLeaf();
            if (leaf.Length == 0)
                return clone ? T("请填写文件夹名或检查 URL 格式", "Enter a folder name or check the URL") : T("请输入仓库目录名", "Enter a repository folder name");
            if (leaf is "." or ".." || Path.GetFileName(leaf) != leaf || leaf.IndexOfAny(Path.GetInvalidFileNameChars()) >= 0)
                return T("文件夹名包含非法字符", "Folder name contains invalid characters");
            var dest = Path.Combine(parent, leaf);
            if (Directory.Exists(dest) || File.Exists(dest))
                return T($"目标路径已存在：{dest}", $"Destination already exists: {dest}");
            return null;
        }

        void Refresh()
        {
            var parent = parentBox.Text.Trim();
            var leaf = ResolvedLeaf();
            if (parent.Length > 0 && leaf.Length > 0)
            {
                var dest = Path.Combine(parent, leaf);
                previewText.Text = (clone ? T("将克隆至：", "Clone to: ") : T("将创建于：", "Create at: ")) + dest;
            }
            else
            {
                previewText.Text = clone ? T("填写 URL 和父目录后自动预览目标路径", "Full path preview appears here") : T("填写父目录和目录名后自动预览目标路径", "Full path preview appears here");
            }
            var err = Validate();
            SetSheetWarning(warningBanner, warningText, err);
            dialog.IsPrimaryButtonEnabled = err == null;
        }

        urlBox.TextChanged += (_, _) => Refresh();
        parentBox.TextChanged += (_, _) => Refresh();
        nameBox.TextChanged += (_, _) => Refresh();
        Refresh();

        if (await dialog.ShowAsync() != ContentDialogResult.Primary) return;
        var destPath = Path.Combine(parentBox.Text.Trim(), ResolvedLeaf());
        await Switch(await Repository.Create(destPath, clone ? urlBox.Text.Trim() : null, lifetime.Token));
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
