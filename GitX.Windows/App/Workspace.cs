using GitX.Client;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Windows.System;
using WinRT.Interop;
using Windows.Storage.Pickers;

namespace GitX.Desktop;

public sealed partial class MainWindow
{
    private static readonly string SettingsFile = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "GitX", "workspace.json");
    private static WorkspaceState State = new();
    private static bool initialized;
    private readonly List<Project> tabs = [];
    private readonly List<Project> recent = [];
    private readonly List<FileSystemWatcher> watchers = [];
    private readonly DispatcherTimer debounce = new() { Interval = TimeSpan.FromMilliseconds(600) };
    private Project ActiveProject => State.Remember(repo!.Root);

    private void InitializeWorkspace()
    {
        if (!initialized)
        {
            try { State = WorkspaceState.Load(SettingsFile); }
            catch (Exception ex)
            {
                if (File.Exists(SettingsFile)) File.Copy(SettingsFile, SettingsFile + "." + Guid.NewGuid() + ".bak");
                ToolTipService.SetToolTip(RepoName, ex.Message);
            }
            initialized = true;
        }
        if (Enum.TryParse<ElementTheme>(State.Theme, out var theme)) Shell.RequestedTheme = theme;
        Shell.Loaded += StartupUpdate;
        Shortcut(VirtualKey.K, Library);
        Shortcut(VirtualKey.Tab, () => recent.Count < 2 ? Task.CompletedTask : Switch(recent[1].Root));
        Shortcut(VirtualKey.W, () => repo == null ? Task.CompletedTask : CloseTab(ActiveProject));
        Shortcut(VirtualKey.N, () => NewWindow());
        debounce.Tick += async (_, _) =>
        {
            if (busy) return;
            debounce.Stop();
            if (repo != null) await Execute(() => Load(repo));
        };
        Activated += (_, e) =>
        {
            if (repo != null && e.WindowActivationState != WindowActivationState.Deactivated) QueueRefresh();
        };
    }

    private void Shortcut(VirtualKey key, Func<Task> action)
    {
        var shortcut = new KeyboardAccelerator { Key = key, Modifiers = VirtualKeyModifiers.Control };
        shortcut.Invoked += async (_, e) => { e.Handled = true; await Execute(action); };
        Shell.KeyboardAccelerators.Add(shortcut);
    }

    private void SaveDraft()
    {
        if (repo != null) ActiveProject.Draft = Message.Text;
    }

    private void Save()
    {
        try { State.Save(SettingsFile); }
        catch (Exception ex) { Notice.Text = ex.Message; }
    }

    private void BuildToolbar()
    {
        Toolbar.Children.Clear();
        var library = Menu(T("仓库", "Repositories"));
        Entry(library, T("快速切换  Ctrl+K", "Switch  Ctrl+K"), Library);
        Entry(library, T("克隆仓库", "Clone"), () => CreateRepository(true));
        Entry(library, T("新建仓库", "Initialize"), () => CreateRepository(false));
        Entry(library, T("扫描目录", "Scan folder"), Scan);
        Entry(library, T("导入 Sourcetree", "Import Sourcetree"), Import);
        Entry(library, T("新建窗口  Ctrl+N", "New window  Ctrl+N"), () => NewWindow());
        if (repo != null)
        {
            Entry(library, T("修改名称和分组", "Rename and group"), EditProject);
            Entry(library, T("在新窗口打开", "Open in new window"), () => NewWindow(repo.Root));
        }
        AddTools();
        UpdateMenu(library);
        Entry(library, T("外观与语言", "Appearance and language"), Appearance);
    }

    private void AddTools()
    {
        if (repo != null) { GitMenus(); ChangesMenu(); IntegrationMenus(); InspectionMenu(); CompareMenu(); }
        StatisticsMenu();
    }

    private MenuFlyout Menu(string title)
    {
        var menu = new MenuFlyout();
        Toolbar.Children.Add(new DropDownButton { Content = title, Flyout = menu });
        return menu;
    }

    private void Entry(MenuFlyout menu, string title, Func<Task> action)
    {
        var item = new MenuFlyoutItem { Text = title };
        item.Click += async (_, _) => await Execute(action);
        menu.Items.Add(item);
    }

    private static TextBlock Note(string text) => new() { Text = text, TextWrapping = TextWrapping.Wrap, IsTextSelectionEnabled = true };
    private static StackPanel Form(params UIElement[] children)
    {
        var panel = new StackPanel { Spacing = 10, MinWidth = 310 };
        foreach (var child in children) panel.Children.Add(child);
        return panel;
    }

    private static ComboBox Choices(string label, IEnumerable<string> choices, int index = 0)
    {
        var box = new ComboBox { Header = label, HorizontalAlignment = HorizontalAlignment.Stretch };
        foreach (var choice in choices) box.Items.Add(choice);
        if (box.Items.Count > 0) box.SelectedIndex = Math.Clamp(index, 0, box.Items.Count - 1);
        return box;
    }

    private async Task<bool> Ask(string title, UIElement body, string? accept = null)
    {
        var dialog = new ContentDialog
        {
            XamlRoot = Shell.XamlRoot, RequestedTheme = Shell.RequestedTheme, Title = title,
            Content = new ScrollViewer { Content = body, MaxHeight = Math.Clamp(Shell.ActualHeight - 210, 160, 560) },
            PrimaryButtonText = accept ?? T("确定", "OK"), CloseButtonText = T("取消", "Cancel")
        };
        return await dialog.ShowAsync() == ContentDialogResult.Primary;
    }

    private async Task<string?> Folder()
    {
        var picker = new FolderPicker();
        picker.FileTypeFilter.Add("*");
        InitializeWithWindow.Initialize(picker, WindowNative.GetWindowHandle(this));
        return (await picker.PickSingleFolderAsync())?.Path;
    }

    private async Task Appearance()
    {
        string[] themes = ["Default", "Light", "Dark"], languages = ["", "zh", "en"];
        var theme = Choices(T("主题", "Theme"), [T("系统", "System"), T("浅色", "Light"), T("深色", "Dark")], Array.IndexOf(themes, State.Theme));
        var language = Choices(T("语言", "Language"), [T("系统", "System"), "简体中文", "English"], Array.IndexOf(languages, State.Language));
        var check = new CheckBox { Content = T("启动时检查更新", "Check updates at startup"), IsChecked = State.CheckUpdates };
        if (!await Ask(T("偏好设置", "Preferences"), Form(theme, language, check))) return;
        State.CheckUpdates = check.IsChecked == true;
        State.Theme = themes[theme.SelectedIndex];
        State.Language = languages[language.SelectedIndex];
        Shell.RequestedTheme = Enum.Parse<ElementTheme>(State.Theme);
        Save();
        Localize();
        if (repo != null) { DrawTabs(); await Load(repo); }
    }

    private async Task Switch(string root) => await Load(await Repository.Open(root, lifetime.Token));

    private static readonly HashSet<MainWindow> ExtraWindows = [];
    private async Task NewWindow(string? root = null)
    {
        var window = new MainWindow();
        ExtraWindows.Add(window);
        window.Closed += (_, _) => ExtraWindows.Remove(window);
        window.Activate();
        if (root != null) await window.Execute(() => window.Switch(root));
    }

    private void ActivateTab(string root)
    {
        var project = State.Remember(root);
        if (!tabs.Contains(project)) tabs.Add(project);
        recent.Remove(project);
        recent.Insert(0, project);
        DrawTabs();
        BuildToolbar();
        Save();
    }

    private void DrawTabs()
    {
        Tabs.Children.Clear();
        foreach (var p in tabs.OrderByDescending(x => x.Pinned))
        {
            var button = new Button { Content = (p.Pinned ? "◆  " : "") + p.Name, MaxWidth = 210 };
            if (p == ActiveProject) button.Style = OpenButton.Style;
            ToolTipService.SetToolTip(button, p.Root);
            button.Click += async (_, _) => await Execute(() => Switch(p.Root));
            var menu = new MenuFlyout();
            Entry(menu, p.Pinned ? T("取消固定", "Unpin") : T("固定", "Pin"), () =>
            {
                p.Pinned = !p.Pinned;
                DrawTabs();
                Save();
                return Task.CompletedTask;
            });
            Entry(menu, T("在新窗口打开", "Open in new window"), () => NewWindow(p.Root));
            Entry(menu, T("关闭标签", "Close tab"), () => CloseTab(p));
            button.ContextFlyout = menu;
            Tabs.Children.Add(button);
        }
    }

    private async Task CloseTab(Project p)
    {
        if (p == ActiveProject)
        {
            SaveDraft();
            if (recent.Count > 1) await Switch(recent[1].Root);
            else
            {
                StopWatching();
                preview?.Cancel();
                pinnedCompareBase = null;
                repo = null;
                snapshot = null;
                commits = [];
                History.ItemsSource = Files.ItemsSource = Lines.ItemsSource = null;
                Welcome.Visibility = Visibility.Visible;
                Workspace.Visibility = Visibility.Collapsed;
                RepoPath.Text = "";
                Title = "GitX";
                Localize();
            }
        }
        tabs.Remove(p);
        recent.Remove(p);
        DrawTabs();
        Save();
    }

    private async Task EditProject()
    {
        var alias = new TextBox { Header = T("名称", "Name"), Text = ActiveProject.Name };
        var group = new TextBox { Header = T("分组", "Group"), Text = ActiveProject.Group };
        if (!await Ask(T("仓库设置", "Repository settings"), Form(alias, group))) return;
        ActiveProject.Alias = alias.Text.Trim();
        ActiveProject.Group = group.Text.Trim();
        DrawTabs();
        Save();
    }

    private async Task Library()
    {
        var query = new TextBox { PlaceholderText = T("搜索仓库、分组、路径", "Search repositories, groups and paths") };
        var list = new ListView { Height = 250 };
        void FilterLibrary()
        {
            list.Items.Clear();
            foreach (var p in State.Projects.OrderByDescending(x => x.Pinned).ThenBy(x => x.Group).ThenBy(x => x.Name))
            {
                var title = $"{p.Group}  {p.Name}\n{p.Root}".Trim();
                if (title.Contains(query.Text, StringComparison.OrdinalIgnoreCase))
                    list.Items.Add(new ListViewItem { Content = title, Tag = p });
            }
            if (list.Items.Count > 0) list.SelectedIndex = 0;
        }
        query.TextChanged += (_, _) => FilterLibrary();
        FilterLibrary();
        if (await Ask(T("仓库列表", "Repositories"), Form(query, list), T("打开", "Open"))
            && list.SelectedItem is ListViewItem { Tag: Project p }) await Switch(p.Root);
    }

    private async Task Scan()
    {
        if (await Folder() is not string root) return;
        var found = await Task.Run(() => WorkspaceState.Scan(root).ToList());
        foreach (var path in found) State.Remember(path);
        Save();
        Notice.Text = T($"找到 {found.Count} 个仓库", $"Found {found.Count} repositories");
        await Library();
    }

    private async Task Import()
    {
        var picker = new FileOpenPicker();
        picker.FileTypeFilter.Add(".xml");
        InitializeWithWindow.Initialize(picker, WindowNative.GetWindowHandle(this));
        if (await picker.PickSingleFileAsync() is not { } file) return;
        foreach (var (path, group) in WorkspaceState.ImportBookmarks(file.Path))
        {
            var value = State.Remember(path);
            if (value.Group.Length == 0) value.Group = group;
        }
        Save();
        await Library();
    }

    private void StopWatching()
    {
        debounce.Stop();
        foreach (var watcher in watchers) watcher.Dispose();
        watchers.Clear();
    }

    private void QueueRefresh()
    {
        if (lifetime.IsCancellationRequested) return;
        debounce.Stop();
        debounce.Start();
    }

    private async Task Watch(Repository candidate)
    {
        StopWatching();
        try
        {
            var queue = DispatcherQueue;
            foreach (string path in await candidate.WatchPaths(lifetime.Token))
            {
                var watcher = new FileSystemWatcher(path) { IncludeSubdirectories = true };
                watchers.Add(watcher);
                void Changed(object sender, FileSystemEventArgs args)
                {
                    var file = args.FullPath.Replace('\\', '/');
                    if (file.EndsWith(".lock") || file.Contains("/.git/objects/") || file.Contains("/.git/logs/")) return;
                    queue.TryEnqueue(QueueRefresh);
                }
                watcher.Created += Changed;
                watcher.Deleted += Changed;
                watcher.Changed += Changed;
                watcher.Renamed += Changed;
                watcher.Error += (_, _) => queue.TryEnqueue(QueueRefresh);
                watcher.EnableRaisingEvents = true;
            }
        }
        catch (Exception ex) { Notice.Text = T("自动刷新不可用。", "Auto-refresh unavailable. ") + ex.Message; }
    }
}
