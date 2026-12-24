using System.Globalization;
using GitX.Client;
using Microsoft.UI.Composition.SystemBackdrops;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Windows.Storage.Pickers;
using WinRT.Interop;

namespace GitX.Desktop;

public sealed partial class MainWindow : Window
{
    private Repository? repo;
    private Snapshot? snapshot;
    private Commit[] commits = [];
    private CancellationTokenSource? preview;
    private readonly CancellationTokenSource lifetime = new();

    private bool busy;
    private bool updating;
    private bool showingHistory => Mode.SelectedItem == HistoryTab;

    private static string T(string zh, string en) =>
        (State.Language.Length == 0 ? CultureInfo.CurrentUICulture.TwoLetterISOLanguageName : State.Language) == "zh" ? zh : en;

    public MainWindow()
    {
        InitializeComponent();
        Title = "GitX";
        try
        {
            var iconPath = Path.Combine(AppContext.BaseDirectory, "Assets", "GitX.ico");
            if (File.Exists(iconPath)) AppWindow.SetIcon(iconPath);
        }
        catch { }
        try
        {
            if (OperatingSystem.IsWindowsVersionAtLeast(10, 0, 22000) && MicaController.IsSupported())
            {
                SystemBackdrop = new MicaBackdrop();
                Shell.Background = null;
            }
        }
        catch { }
        InitializeWorkspace();
        Localize();
        Closed += (_, _) => { lifetime.Cancel(); preview?.Cancel(); StopWatching(); SaveDraft(); Save(); };
    }

    private void Localize()
    {
        RepoName.Text = T("本地工作区", "Local workspace");
        WelcomeTitle.Text = T("打开 Git 仓库", "Open a Git repository");
        WelcomeBody.Text = T("选择一个本地目录，查看改动和提交历史。", "Choose a local folder to review changes and history.");
        ChooseButton.Content = T("选择文件夹", "Choose folder");
        OpenButton.Content = T("打开仓库", "Open repository");
        ToolTipService.SetToolTip(RefreshButton, T("刷新 (F5)", "Refresh (F5)"));
        Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(RefreshButton, T("刷新", "Refresh"));
        Filter.PlaceholderText = T("筛选文件或提交", "Filter files or commits");
        StatusTab.Text = T("文件状态", "Changes");
        HistoryTab.Text = T("提交历史", "History");
        Message.PlaceholderText = T("提交说明", "Commit message");
        Notice.Text = T("打开仓库  Ctrl+O     刷新  F5", "Open  Ctrl+O     Refresh  F5");
        BuildToolbar();
    }

    private async void OpenClicked(object sender, RoutedEventArgs args)
    {
        await Execute(async () =>
        {
            var picker = new FolderPicker();
            picker.FileTypeFilter.Add("*");
            InitializeWithWindow.Initialize(picker, WindowNative.GetWindowHandle(this));
            var folder = await picker.PickSingleFolderAsync();
            if (folder == null) return;
            var candidate = await Repository.Open(folder.Path, lifetime.Token);
            await Load(candidate);
        });
    }

    private async void RefreshClicked(object sender, RoutedEventArgs args)
    {
        if (repo != null) await Execute(() => Load(repo));
    }

    private void SetControlsEnabled(bool enabled)
    {
        Toolbar.IsHitTestVisible = Tabs.IsHitTestVisible = enabled;
        OpenButton.IsEnabled = ChooseButton.IsEnabled = Mode.IsEnabled = Filter.IsEnabled = enabled;
        Message.IsEnabled = Files.IsEnabled = History.IsEnabled = enabled;
        RefreshButton.IsEnabled = enabled && repo != null;
        UpdateActions();
    }

    private async Task Execute(Func<Task> action)
    {
        if (busy) return;
        busy = true;
        SetControlsEnabled(false);
        Spinner.IsActive = true;
        try { await action(); }
        catch (OperationCanceledException) when (lifetime.IsCancellationRequested) { }
        catch (Exception ex) { Notice.Text = ex.Message; }
        finally
        {
            busy = false;
            Spinner.IsActive = false;
            SetControlsEnabled(true);
        }
    }

    private async Task Load(Repository candidate)
    {
        var token = lifetime.Token;
        var status = await candidate.Status(token);
        var log = await candidate.History(token);
        operation = await candidate.Operation(token);
        token.ThrowIfCancellationRequested();
        bool switching = repo?.Root != candidate.Root;
        if (switching)
        {
            SaveDraft();
            pinnedCompareBase = null;
            Message.Text = State.Remember(candidate.Root).Draft;
            Filter.Text = "";
        }
        repo = candidate;
        snapshot = status;
        commits = log;
        Title = $"GitX  —  {Path.GetFileName(repo.Root)}";
        RepoName.Text = $"{Path.GetFileName(repo.Root)}    /    {status.Branch}";
        RepoPath.Text = repo.Root;
        Welcome.Visibility = Visibility.Collapsed;
        Workspace.Visibility = Visibility.Visible;
        int total = status.Changes.Select(c => c.Path).Distinct().Count();
        StatusTab.Text = T($"文件状态 ({total})", $"Changes ({total})");
        Notice.Text = T($"{total} 个变更文件   ·   最近 {log.Length} 条提交", $"{total} changed files   ·   {log.Length} recent commits");
        if (operation != null || status.Changes.Any(c => c.Conflict))
        {
            int conflicts = status.Changes.Count(c => c.Conflict);
            Notice.Text = operation + T($"   {conflicts} 个冲突 · 请从冲突菜单继续或中止", $"   {conflicts} conflicts · See Conflicts menu");
        }
        if (switching)
        {
            ActivateTab(candidate.Root);
            await Watch(candidate);
        }
        Populate();
    }

    private void ModeChanged(SelectorBar sender, SelectorBarSelectionChangedEventArgs args)
    {
        if (snapshot == null) return;
        Filter.Text = "";
        Populate();
    }

    private void FilterChanged(object sender, TextChangedEventArgs args)
    {
        if (snapshot != null) Populate();
    }

    private void Populate()
    {
        if (snapshot == null) return;
        updating = true;
        string query = Filter.Text.Trim();
        bool Matches(string s) => s.Contains(query, StringComparison.OrdinalIgnoreCase);
        bool history = showingHistory;
        Files.Visibility = Composer.Visibility = history ? Visibility.Collapsed : Visibility.Visible;
        History.Visibility = history ? Visibility.Visible : Visibility.Collapsed;
        if (history)
        {
            string? last = (History.SelectedItem as LogItem)?.Value.Hash;
            // Keep lane positions consistent across rows. Filtering removes intermediate edges.
            int lastLane = commits.Select(c => c.Lane).DefaultIfEmpty(0).Max();
            double spacing = query.Length == 0 ? Math.Min(12, 84.0 / Math.Max(1, lastLane)) : 0;
            var rows = commits.Where(c => Matches(c.Subject) || Matches(c.Author) || Matches(c.Hash))
                .Select(c => new LogItem(c, spacing)).ToArray();
            History.ItemsSource = rows;
            History.SelectedItem = rows.FirstOrDefault(r => r.Value.Hash == last) ?? rows.FirstOrDefault();
        }
        else
        {
            var last = (Files.SelectedItem as FileItem)?.Value;
            var rows = snapshot.Changes.Where(c => Matches(c.Label) || Matches(ListName(ActiveProject.GroupOf(c))))
                .OrderBy(ActiveProject.GroupOf).ThenByDescending(c => c.Staged)
                .Select(c => new FileItem(c, ActiveProject.GroupOf(c))).ToArray();
            Files.ItemsSource = rows;
            Files.SelectedItem = rows.FirstOrDefault(r => r.Value == last)
                ?? rows.FirstOrDefault(r => r.Value.Path == last?.Path) ?? rows.FirstOrDefault();
        }
        bool empty = (history ? History : Files).Items.Count == 0;
        EmptyList.Visibility = empty ? Visibility.Visible : Visibility.Collapsed;
        EmptyList.Text = query.Length > 0 ? T("没有匹配项", "No matches")
            : history ? T("暂无提交", "No commits yet") : T("工作区干净", "Working tree clean");
        updating = false;
        ShowSelection();
    }

    private void SelectionChanged(object sender, SelectionChangedEventArgs args)
    {
        if (!updating && snapshot != null) ShowSelection();
    }

    private async void ShowSelection()
    {
        UpdateActions();
        preview?.Cancel();
        preview = null;
        Lines.ItemsSource = null;
        DiffScroll.ChangeView(0, 0, null, true);
        var change = (Files.SelectedItem as FileItem)?.Value;
        var commit = (History.SelectedItem as LogItem)?.Value;
        bool history = showingHistory;
        PreviewTitle.Text = (history ? commit?.Subject : change?.Label) ?? T("差异", "Diff");
        if (repo == null || (history ? commit == null : change == null))
        {
            PreviewHint.Text = T("选择文件或提交以查看差异", "Select a file or commit to see the diff");
            return;
        }
        using var request = CancellationTokenSource.CreateLinkedTokenSource(lifetime.Token);
        preview = request;
        PreviewHint.Text = T("正在载入…", "Loading…");
        try
        {
            var lines = history ? await repo.Preview(commit!, request.Token) : await repo.Preview(change!, request.Token);
            request.Token.ThrowIfCancellationRequested();
            PreviewHint.Text = lines.Length == 0 ? T("没有可预览的差异", "No diff available") : "";
            Lines.ItemsSource = lines.Select(line => new LineItem(line)).ToArray();
        }
        catch (OperationCanceledException) when (request.IsCancellationRequested) { }
        catch (Exception ex) { if (!request.IsCancellationRequested) PreviewHint.Text = ex.Message; }
        finally { if (preview == request) preview = null; }
    }

    private void MessageChanged(object sender, TextChangedEventArgs args)
    {
        if (snapshot != null) UpdateActions();
    }

    private void UpdateActions()
    {
        if (snapshot == null) return;
        var change = (Files.SelectedItem as FileItem)?.Value;
        StageButton.Content = change?.Staged == true ? T("取消暂存", "Unstage") : T("暂存文件", "Stage file");
        StageButton.IsEnabled = !busy && change is { Conflict: false };
        int count = snapshot.Changes.Count(c => c.Staged);
        bool blocked = snapshot.Changes.Any(c => c.Staged && ActiveProject.IsProtected(c));
        CommitButton.Content = blocked ? T("请取消暂存受保护文件", "Unstage protected files") : T($"提交全部暂存文件 ({count})", $"Commit all staged ({count})");
        CommitButton.IsEnabled = !blocked && !busy && count > 0 && !string.IsNullOrWhiteSpace(Message.Text)
            && !snapshot.Changes.Any(c => c.Conflict);
    }

    private async void StageClicked(object sender, RoutedEventArgs args)
    {
        if (repo == null || Files.SelectedItem is not FileItem selected) return;
        await Execute(async () =>
        {
            await repo.ToggleStage(selected.Value);
            await Load(repo);
        });
    }

    private async void CommitClicked(object sender, RoutedEventArgs args)
    {
        if (repo == null || snapshot == null) return;
        await Execute(async () =>
        {
            var dialog = new ContentDialog
            {
                XamlRoot = Shell.XamlRoot,
                Title = T("提交全部暂存文件？", "Commit all staged files?"),
                Content = new ScrollViewer
                {
                    MaxHeight = 260,
                    Content = new TextBlock
                    {
                        TextWrapping = TextWrapping.Wrap,
                        Text = Message.Text + "\n\n" + string.Join("\n", snapshot.Changes.Where(c => c.Staged).Select(c => c.Label))
                    }
                },
                PrimaryButtonText = T("提交", "Commit"),
                CloseButtonText = T("取消", "Cancel")
            };
            if (await dialog.ShowAsync() != ContentDialogResult.Primary) return;
            if (snapshot.Changes.Any(c => c.Staged && ActiveProject.IsProtected(c))) return;
            await repo.CommitStaged(Message.Text, snapshot);
            Message.Text = "";
            await Load(repo);
        });
    }
}
