using GitX.Client;
using Microsoft.UI;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using System.Diagnostics;
using Windows.ApplicationModel.DataTransfer;
using Windows.UI;

namespace GitX.Desktop;

public sealed partial class MainWindow
{
    private void AttachContextMenus()
    {
        var sidebarMenu = new MenuFlyout();
        sidebarMenu.Opening += (_, _) =>
        {
            sidebarMenu.Items.Clear();
            Entry(sidebarMenu, T("新建分组…", "New group…"), () => CreateGroupDialog());
            sidebarMenu.Items.Add(new MenuFlyoutSeparator());
            Entry(sidebarMenu, T("打开本地仓库…", "Open repository…"), async () =>
            {
                if (await Folder() is string f) await Switch(f);
            });
            Entry(sidebarMenu, T("克隆仓库…", "Clone repository…"), () => CreateRepository(true));
            Entry(sidebarMenu, T("新建仓库…", "Initialize repository…"), () => CreateRepository(false));
            Entry(sidebarMenu, T("扫描目录…", "Scan folder…"), Scan);
            Entry(sidebarMenu, T("导入 Sourcetree 书签…", "Import Sourcetree…"), Import);
            sidebarMenu.Items.Add(new MenuFlyoutSeparator());
            Entry(sidebarMenu, T("刷新全部仓库状态", "Refresh all repositories"), () => RefreshDashboardDataAsync(true));
        };
        SidebarScroll.ContextFlyout = sidebarMenu;
        SidebarPanel.ContextFlyout = sidebarMenu;

        var filesMenu = new MenuFlyout();
        filesMenu.Opening += (_, _) => BuildFilesContextMenu(filesMenu);
        Files.ContextFlyout = filesMenu;

        var historyMenu = new MenuFlyout();
        historyMenu.Opening += (_, _) => BuildHistoryContextMenu(historyMenu);
        History.ContextFlyout = historyMenu;
    }

    private void AddProjectMenuItems(MenuFlyout menu, Project p)
    {
        Entry(menu, T("打开仓库", "Open repository"), () => Switch(p.Root));
        Entry(menu, T("在新窗口打开", "Open in new window"), () => NewWindow(p.Root));
        Entry(menu, T("Fetch 获取远程", "Fetch"), async () =>
        {
            var r = await Repository.Open(p.Root, lifetime.Token);
            await r.Fetch(lifetime.Token);
            await RefreshSingleSummaryAsync(p.Root);
            Notice.Text = T($"已完成 Fetch：{p.Name}", $"Fetched: {p.Name}");
        });
        menu.Items.Add(new MenuFlyoutSeparator());
        Entry(menu, p.Pinned ? T("取消置顶", "Unpin") : T("置顶", "Pin"), () =>
        {
            p.Pinned = !p.Pinned;
            Save();
            RenderSidebar();
            DrawTabs();
            if (topMode == "dashboard") RenderDashboard();
            return Task.CompletedTask;
        });

        var moveSub = new MenuFlyoutSubItem { Text = T("移动到分组", "Move to group") };
        var allGroups = AllGroupNames();
        var ungrouped = new MenuFlyoutItem { Text = T("未分组", "Ungrouped") + (p.Group.Length == 0 ? "  ✓" : "") };
        ungrouped.Click += (_, _) =>
        {
            p.Group = "";
            Save();
            RenderSidebar();
            if (topMode == "dashboard") RenderDashboard();
        };
        moveSub.Items.Add(ungrouped);
        foreach (var g in allGroups)
        {
            var target = g;
            var item = new MenuFlyoutItem
            {
                Text = target + (string.Equals(p.Group, target, StringComparison.OrdinalIgnoreCase) ? "  ✓" : "")
            };
            item.Click += (_, _) =>
            {
                p.Group = target;
                State.AddGroup(target);
                Save();
                RenderSidebar();
                if (topMode == "dashboard") RenderDashboard();
            };
            moveSub.Items.Add(item);
        }
        moveSub.Items.Add(new MenuFlyoutSeparator());
        var newGroupItem = new MenuFlyoutItem { Text = T("新建分组并移动…", "New group and move…") };
        newGroupItem.Click += async (_, _) => await Execute(() => CreateGroupDialog(p));
        moveSub.Items.Add(newGroupItem);
        menu.Items.Add(moveSub);

        Entry(menu, T("修改名称和分组…", "Rename and group…"), async () =>
        {
            var alias = new TextBox { Header = T("名称", "Name"), Text = p.Name };
            var groupBox = new TextBox { Header = T("分组", "Group"), Text = p.Group };
            if (!await Ask(T("仓库设置", "Repository settings"), Form(alias, groupBox))) return;
            p.Alias = alias.Text.Trim();
            p.Group = groupBox.Text.Trim();
            if (p.Group.Length > 0) State.AddGroup(p.Group);
            Save();
            if (repo != null && string.Equals(repo.Root, p.Root, StringComparison.OrdinalIgnoreCase))
            {
                RepoName.Text = p.Name;
                RepoAvatar.Content = GitXPalette.CreateRepoAvatar(p.Name, 36);
            }
            DrawTabs();
            RenderSidebar();
            if (topMode == "dashboard") RenderDashboard();
        });
        Entry(menu, T("在资源管理器中打开", "Show in Explorer"), () =>
        {
            OpenInExplorer(p.Root, selectFile: false);
            return Task.CompletedTask;
        });
        menu.Items.Add(new MenuFlyoutSeparator());
        Entry(menu, T("从列表移除", "Remove from sidebar"), () =>
        {
            State.Projects.Remove(p);
            repoSummaries.Remove(p.Root);
            Save();
            RenderSidebar();
            if (topMode == "dashboard") RenderDashboard();
            return Task.CompletedTask;
        });
    }

    private void BuildFilesContextMenu(MenuFlyout menu)
    {
        menu.Items.Clear();
        if (repo == null || snapshot == null) return;
        if (Files.SelectedItem is not FileItem item)
        {
            Entry(menu, T("刷新", "Refresh"), () => Load(repo));
            return;
        }
        var c = item.Value;
        if (c.Conflict)
        {
            Entry(menu, T("逐块解决冲突…", "Resolve conflict blocks…"), ResolveBlocks);
            foreach (var (label, key) in new[] {
                (T("保留当前版本 (Ours)", "Use ours"), "ours"),
                (T("采用传入版本 (Theirs)", "Use theirs"), "theirs"),
                (T("标记已在外部解决", "Stage external resolution"), "stage"),
                (T("删除冲突文件", "Delete conflicted file"), "delete") })
            {
                var opKey = key;
                var opLabel = label;
                Entry(menu, opLabel, async () =>
                {
                    if (await Ask(opLabel, Note(c.Path + "\n" + ConflictHint), opLabel))
                        await RunGit(() => repo.Resolve(c, opKey));
                });
            }
            menu.Items.Add(new MenuFlyoutSeparator());
        }
        else
        {
            Entry(menu, c.Staged ? T("取消暂存", "Unstage") : T("暂存文件", "Stage file"), async () =>
            {
                await repo.ToggleStage(c);
                await Load(repo);
            });
        }
        Entry(menu, T("移动到变更分组…", "Move to changelist…"), Assign);
        Entry(menu, ActiveProject.IsProtected(c) ? T("取消不提交保护", "Unprotect file") : T("设为不提交保护", "Protect (do not commit)"), () =>
        {
            ActiveProject.Assign(c, ActiveProject.IsProtected(c) ? "" : Project.Protected);
            Save();
            Populate();
            return Task.CompletedTask;
        });
        Entry(menu, T("只提交当前组…", "Commit this list only…"), CommitList);
        menu.Items.Add(new MenuFlyoutSeparator());
        if (!c.Conflict && c.Code == 'M')
        {
            Entry(menu, c.Staged ? T("取消暂存代码块…", "Unstage hunk…") : T("暂存代码块…", "Stage hunk…"), () => HunkAction(false));
            if (!c.Staged)
                Entry(menu, T("丢弃未暂存代码块…", "Discard unstaged hunk…"), () => HunkAction(true));
        }
        if (!c.Staged && !c.Conflict && c.Code != '?')
        {
            Entry(menu, T("回滚文件到暂存区", "Restore file from index"), async () =>
            {
                if (await Ask(T("永久丢弃未暂存更改？", "Permanently discard unstaged changes?"), Note(c.Path)))
                    await RunGit(() => repo.Discard(c));
            });
        }
        Entry(menu, T("复制文件补丁", "Copy file patch"), () => Export(false));
        Entry(menu, T("导出当前组补丁…", "Export list patch…"), () => Export(true));
        menu.Items.Add(new MenuFlyoutSeparator());
        if (!c.Conflict && c.Code != '?')
        {
            Entry(menu, T("文件历史 (--follow)…", "File history (--follow)…"), () => OpenFileHistory(c.Path));
            Entry(menu, T("逐行追溯 (Blame)…", "Git Blame…"), () => OpenBlame(c.Path));
        }
        Entry(menu, T("在资源管理器中显示", "Show in Explorer"), () =>
        {
            OpenInExplorer(Path.Combine(repo.Root, c.Path), selectFile: true);
            return Task.CompletedTask;
        });
    }

    private void BuildHistoryContextMenu(MenuFlyout menu)
    {
        menu.Items.Clear();
        if (repo == null) return;
        if (History.SelectedItem is not LogItem row)
        {
            Entry(menu, T("刷新", "Refresh"), () => Load(repo));
            return;
        }
        var c = row.Value;
        Entry(menu, T("固定为对比基准", "Pin as compare base"), () =>
        {
            pinnedCompareBase = new CompareEndpoint("commit", c.Hash, $"{c.ShortHash}  {c.Subject}");
            Localize();
            Notice.Text = T($"已固定对比基准：{c.ShortHash}", $"Pinned compare base: {c.ShortHash}");
            return Task.CompletedTask;
        });
        if (pinnedCompareBase != null && pinnedCompareBase.Ref != c.Hash)
        {
            var shortBase = pinnedCompareBase.Ref[..Math.Min(7, pinnedCompareBase.Ref.Length)];
            Entry(menu, T($"与固定基准 ({shortBase}) 对比", $"Compare with pinned ({shortBase})"), () =>
                ShowCompareResult(pinnedCompareBase, new CompareEndpoint("commit", c.Hash, $"{c.ShortHash}  {c.Subject}"), false));
        }
        Entry(menu, T("与当前工作区对比", "Compare vs working tree"), () =>
            ShowCompareResult(new CompareEndpoint("commit", c.Hash, $"{c.ShortHash}  {c.Subject}"),
                CompareEndpoint.WorkingTree(T("当前工作区", "Working tree")), false));
        Entry(menu, T("浏览完整文件树…", "Browse full file tree…"), () => OpenHistoricalTree(c.Hash));
        menu.Items.Add(new MenuFlyoutSeparator());
        Entry(menu, T("基于此提交新建分支…", "New branch from commit…"), () => CreateRef(T("新建分支", "New branch"), "create"));
        Entry(menu, T("基于此提交新建标签…", "New tag at commit…"), () => CreateRef(T("新建标签", "New tag"), "tag"));
        Entry(menu, T("基于此提交新建工作树…", "New worktree from commit…"), NewTree);
        menu.Items.Add(new MenuFlyoutSeparator());
        void At(string zh, string en, string op) => Entry(menu, T(zh, en), async () =>
        {
            var info = $"{c.ShortHash}  {c.Subject}\n{repo.Root}";
            if (op == "hard") info += T("\n将永久丢弃本地已跟踪的更改。", "\nLocal tracked changes will be permanently lost.");
            if (await Ask(T(zh, en), Note(info), T(zh, en))) await RunGit(() => repo.Action(op, c.Hash));
        });
        At("拣选提交 (Cherry-pick)", "Cherry-pick", "pick");
        At("回退提交 (Revert)", "Revert", "revert");
        At("重置并保留暂存 (Soft)", "Reset soft", "soft");
        At("重置并取消暂存 (Mixed)", "Reset mixed", "mixed");
        At("硬重置并丢弃更改 (Hard)", "Reset hard", "hard");
        menu.Items.Add(new MenuFlyoutSeparator());
        Entry(menu, T("复制完整提交哈希", "Copy full hash"), () =>
        {
            var data = new DataPackage();
            data.SetText(c.Hash);
            Clipboard.SetContent(data);
            Notice.Text = T($"已复制：{c.Hash}", $"Copied: {c.Hash}");
            return Task.CompletedTask;
        });
    }

    private static void OpenInExplorer(string path, bool selectFile)
    {
        var explorer = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "explorer.exe");
        var args = selectFile ? $"/select,\"{path}\"" : $"\"{path}\"";
        Process.Start(new ProcessStartInfo(explorer) { Arguments = args, UseShellExecute = false });
    }
}
