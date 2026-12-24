using GitX.Client;
using Microsoft.UI;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Windows.UI;

namespace GitX.Desktop;

public sealed partial class MainWindow
{
    private string dashboardQuery = "";

    private void SidebarFilterChanged(object sender, TextChangedEventArgs args) => RenderSidebar();

    private void RenderSidebar()
    {
        SidebarGroups.Children.Clear();
        OverviewCountText.Text = State.Projects.Count.ToString();
        var dark = IsDark;
        var q = SidebarFilter.Text.Trim();
        var items = State.Projects
            .Where(p => q.Length == 0 || p.Name.Contains(q, StringComparison.OrdinalIgnoreCase)
                || p.Group.Contains(q, StringComparison.OrdinalIgnoreCase)
                || p.Root.Contains(q, StringComparison.OrdinalIgnoreCase))
            .ToArray();

        if (items.Length == 0)
        {
            SidebarGroups.Children.Add(new TextBlock
            {
                Text = q.Length > 0 ? T("无匹配仓库", "No matches") : T("点击下方「+ 添加」打开或扫描仓库", "Click + Add below to add repositories"),
                FontSize = 11.5, Foreground = GitXPalette.TextSecondary(dark),
                TextWrapping = TextWrapping.Wrap, Margin = new Thickness(6, 12, 6, 0)
            });
            return;
        }

        void AddSection(string title, IEnumerable<Project> projects)
        {
            var list = projects.ToArray();
            if (list.Length == 0) return;
            var header = new Grid { Padding = new Thickness(6, 6, 6, 2) };
            header.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            header.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            header.Children.Add(new TextBlock
            {
                Text = title, FontSize = 11, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
                Foreground = GitXPalette.TextSecondary(dark)
            });
            var count = new TextBlock
            {
                Text = list.Length.ToString(), FontSize = 10.5,
                Foreground = GitXPalette.TextSecondary(dark)
            };
            Grid.SetColumn(count, 1);
            header.Children.Add(count);
            SidebarGroups.Children.Add(header);

            foreach (var p in list.OrderBy(x => x.Name, StringComparer.OrdinalIgnoreCase))
            {
                bool active = topMode == "workspace" && repo != null
                    && string.Equals(p.Root, repo.Root, StringComparison.OrdinalIgnoreCase);
                var row = new Grid { ColumnSpacing = 9 };
                row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
                row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
                var avatar = GitXPalette.CreateRepoAvatar(p.Name, 24);
                row.Children.Add(avatar);
                var text = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
                text.Children.Add(new TextBlock
                {
                    Text = p.Name, FontSize = 12.5,
                    FontWeight = active ? Microsoft.UI.Text.FontWeights.SemiBold : Microsoft.UI.Text.FontWeights.Normal,
                    Foreground = GitXPalette.TextPrimary(dark), TextTrimming = TextTrimming.CharacterEllipsis
                });
                text.Children.Add(new TextBlock
                {
                    Text = p.Group.Length > 0 ? p.Group : Path.GetFileName(Path.GetDirectoryName(p.Root) ?? ""),
                    FontSize = 10.5, Foreground = GitXPalette.TextSecondary(dark),
                    TextTrimming = TextTrimming.CharacterEllipsis
                });
                Grid.SetColumn(text, 1);
                row.Children.Add(text);

                var btn = new Button
                {
                    Content = row, HorizontalAlignment = HorizontalAlignment.Stretch,
                    HorizontalContentAlignment = HorizontalAlignment.Stretch,
                    Padding = new Thickness(8, 6, 8, 6),
                    CornerRadius = new CornerRadius(9),
                    BorderThickness = new Thickness(active ? 1 : 0),
                    BorderBrush = active ? GitXPalette.AccentBrush(dark) : null,
                    Background = active ? GitXPalette.AccentSoftBrush(dark) : new SolidColorBrush(Colors.Transparent)
                };
                ToolTipService.SetToolTip(btn, p.Root);
                btn.Click += async (_, _) => await Execute(() => Switch(p.Root));

                var menu = new MenuFlyout();
                Entry(menu, p.Pinned ? T("取消置顶", "Unpin") : T("置顶", "Pin"), () =>
                {
                    p.Pinned = !p.Pinned;
                    Save();
                    RenderSidebar();
                    DrawTabs();
                    return Task.CompletedTask;
                });
                Entry(menu, T("在新窗口打开", "Open in new window"), () => NewWindow(p.Root));
                Entry(menu, T("从列表移除", "Remove from sidebar"), () =>
                {
                    State.Projects.Remove(p);
                    Save();
                    RenderSidebar();
                    if (topMode == "dashboard") RenderDashboard();
                    return Task.CompletedTask;
                });
                btn.ContextFlyout = menu;
                SidebarGroups.Children.Add(btn);
            }
        }

        AddSection(T("已置顶", "Pinned"), items.Where(x => x.Pinned));
        var grouped = items.Where(x => !x.Pinned)
            .GroupBy(x => x.Group.Length == 0 ? T("未分组", "Ungrouped") : x.Group)
            .OrderBy(g => g.Key == T("未分组", "Ungrouped") ? 1 : 0)
            .ThenBy(g => g.Key, StringComparer.OrdinalIgnoreCase);
        foreach (var g in grouped) AddSection(g.Key, g);
    }

    private void RenderDashboard()
    {
        DashboardHost.Children.Clear();
        var dark = IsDark;

        var hero = new Border
        {
            Background = GitXPalette.HeroGradient(false),
            CornerRadius = new CornerRadius(16),
            Padding = new Thickness(22, 18, 22, 18)
        };
        var heroStack = new StackPanel { Spacing = 14 };
        var topRow = new Grid { ColumnSpacing = 12 };
        topRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        topRow.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        var titleBlock = new StackPanel { Spacing = 4 };
        titleBlock.Children.Add(new TextBlock
        {
            Text = T("今天  ", "Today  ") + DateTime.Now.ToString("yyyy-MM-dd"),
            FontSize = 22, FontWeight = Microsoft.UI.Text.FontWeights.Bold,
            Foreground = new SolidColorBrush(Colors.White)
        });
        titleBlock.Children.Add(new TextBlock
        {
            Text = T("统一掌控全部本地仓库状态、批量同步与年度提交脉络", "Manage local repositories, batch sync, and yearly commit activity"),
            FontSize = 12.5, Foreground = new SolidColorBrush(Color.FromArgb(220, 255, 255, 255))
        });
        topRow.Children.Add(titleBlock);

        var heroActions = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8, VerticalAlignment = VerticalAlignment.Center };
        Button HeroBtn(string text, Func<Task> action)
        {
            var b = new Button
            {
                Content = text, CornerRadius = new CornerRadius(9),
                Padding = new Thickness(12, 6, 12, 6), FontSize = 12,
                Foreground = new SolidColorBrush(Colors.White),
                Background = new SolidColorBrush(Color.FromArgb(48, 255, 255, 255)),
                BorderBrush = new SolidColorBrush(Color.FromArgb(80, 255, 255, 255)),
                BorderThickness = new Thickness(1)
            };
            b.Click += async (_, _) => await Execute(action);
            return b;
        }
        heroActions.Children.Add(HeroBtn(T("打开仓库", "Open repo"), async () =>
        {
            if (await Folder() is string f) await Switch(f);
        }));
        heroActions.Children.Add(HeroBtn(T("导入 Sourcetree", "Import Sourcetree"), Import));
        heroActions.Children.Add(HeroBtn(T("扫描目录", "Scan folder"), Scan));
        Grid.SetColumn(heroActions, 1);
        topRow.Children.Add(heroActions);
        heroStack.Children.Add(topRow);

        var kpiGrid = new Grid { ColumnSpacing = 12 };
        for (int i = 0; i < 4; i++) kpiGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        Border Kpi(int col, string label, string value, string hint)
        {
            var box = new Border
            {
                Background = new SolidColorBrush(Color.FromArgb(42, 255, 255, 255)),
                BorderBrush = new SolidColorBrush(Color.FromArgb(55, 255, 255, 255)),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(12),
                Padding = new Thickness(14, 10, 14, 10)
            };
            var st = new StackPanel { Spacing = 2 };
            st.Children.Add(new TextBlock { Text = label, FontSize = 11.5, Foreground = new SolidColorBrush(Color.FromArgb(225, 255, 255, 255)) });
            var valRow = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            valRow.Children.Add(new TextBlock { Text = value, FontSize = 24, FontWeight = Microsoft.UI.Text.FontWeights.Bold, Foreground = new SolidColorBrush(Colors.White) });
            valRow.Children.Add(new TextBlock { Text = hint, FontSize = 11, Foreground = new SolidColorBrush(Color.FromArgb(210, 255, 255, 255)), VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(0, 0, 0, 4) });
            st.Children.Add(valRow);
            box.Child = st;
            Grid.SetColumn(box, col);
            return box;
        }
        kpiGrid.Children.Add(Kpi(0, T("全部仓库", "Repositories"), State.Projects.Count.ToString(), T("已加入侧边栏", "tracked")));
        kpiGrid.Children.Add(Kpi(1, T("已置顶", "Pinned"), State.Projects.Count(p => p.Pinned).ToString(), T("常用项目", "favorites")));
        kpiGrid.Children.Add(Kpi(2, T("分组数", "Groups"), State.Projects.Select(p => p.Group).Where(g => g.Length > 0).Distinct().Count().ToString(), T("目录归类", "categories")));
        kpiGrid.Children.Add(Kpi(3, T("打开标签", "Open tabs"), tabs.Count.ToString(), T("快速切换 Ctrl+Tab", "Ctrl+Tab")));
        heroStack.Children.Add(kpiGrid);
        hero.Child = heroStack;
        DashboardHost.Children.Add(hero);

        var filterRow = new Grid { ColumnSpacing = 10 };
        filterRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        filterRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(260) });
        filterRow.Children.Add(new TextBox
        {
            PlaceholderText = T("搜索仓库名称、分组或路径…", "Search repositories, groups, or paths…"),
            Text = dashboardQuery, CornerRadius = new CornerRadius(9), FontSize = 12,
            VerticalAlignment = VerticalAlignment.Center
        });
        var searchBox = (TextBox)filterRow.Children[0];
        searchBox.TextChanged += (_, _) => { dashboardQuery = searchBox.Text; RenderDashboard(); };
        Grid.SetColumn(searchBox, 1);
        filterRow.Children.Remove(searchBox);
        filterRow.Children.Add(new TextBlock
        {
            Text = T($"本地仓库 ({State.Projects.Count})", $"Local Repositories ({State.Projects.Count})"),
            FontSize = 15, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
            Foreground = GitXPalette.TextPrimary(dark), VerticalAlignment = VerticalAlignment.Center
        });
        filterRow.Children.Add(searchBox);
        DashboardHost.Children.Add(filterRow);

        var filtered = State.Projects
            .Where(p => dashboardQuery.Trim().Length == 0
                || p.Name.Contains(dashboardQuery.Trim(), StringComparison.OrdinalIgnoreCase)
                || p.Group.Contains(dashboardQuery.Trim(), StringComparison.OrdinalIgnoreCase)
                || p.Root.Contains(dashboardQuery.Trim(), StringComparison.OrdinalIgnoreCase))
            .OrderByDescending(p => p.Pinned).ThenBy(p => p.Group).ThenBy(p => p.Name).ToArray();

        if (filtered.Length == 0)
        {
            var emptyCard = new Border
            {
                Background = GitXPalette.CardBrush(dark), BorderBrush = GitXPalette.BorderBrush(dark),
                BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(14),
                Padding = new Thickness(32)
            };
            var st = new StackPanel { Spacing = 10, HorizontalAlignment = HorizontalAlignment.Center };
            st.Children.Add(new TextBlock
            {
                Text = T("还没有添加 Git 仓库", "No Git repositories yet"),
                FontSize = 16, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
                HorizontalAlignment = HorizontalAlignment.Center
            });
            st.Children.Add(new TextBlock
            {
                Text = T("点击下方按钮打开本地仓库、批量扫描目录，或直接导入 Sourcetree 书签。", "Open a local folder, scan a directory, or import Sourcetree bookmarks."),
                FontSize = 12.5, Foreground = GitXPalette.TextSecondary(dark),
                HorizontalAlignment = HorizontalAlignment.Center
            });
            var openBtn = new Button
            {
                Content = T("选择文件夹打开", "Choose folder"),
                Style = (Style)Application.Current.Resources["AccentButtonStyle"],
                CornerRadius = new CornerRadius(9), Padding = new Thickness(16, 8, 16, 8),
                HorizontalAlignment = HorizontalAlignment.Center
            };
            openBtn.Click += OpenClicked;
            st.Children.Add(openBtn);
            emptyCard.Child = st;
            DashboardHost.Children.Add(emptyCard);
            return;
        }

        const int columns = 3;
        var grid = new Grid { ColumnSpacing = 12, RowSpacing = 12 };
        for (int c = 0; c < columns; c++) grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        int rows = (filtered.Length + columns - 1) / columns;
        for (int r = 0; r < rows; r++) grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });

        for (int i = 0; i < filtered.Length; i++)
        {
            var p = filtered[i];
            var cardContent = new StackPanel { Spacing = 10 };
            var head = new Grid { ColumnSpacing = 10 };
            head.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            head.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            head.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            head.Children.Add(GitXPalette.CreateRepoAvatar(p.Name, 36));
            var info = new StackPanel { VerticalAlignment = VerticalAlignment.Center, Spacing = 1 };
            info.Children.Add(new TextBlock
            {
                Text = (p.Pinned ? "📌 " : "") + p.Name, FontSize = 14,
                FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
                Foreground = GitXPalette.TextPrimary(dark), TextTrimming = TextTrimming.CharacterEllipsis
            });
            info.Children.Add(new TextBlock
            {
                Text = p.Root, FontSize = 10.5,
                Foreground = GitXPalette.TextSecondary(dark), TextTrimming = TextTrimming.CharacterEllipsis
            });
            Grid.SetColumn(info, 1);
            head.Children.Add(info);
            if (p.Group.Length > 0)
            {
                var tag = GitXPalette.CreatePillBadge(p.Group, GitXPalette.AccentBrush(dark).Color,
                    GitXPalette.AccentSoftBrush(dark).Color, 10.5);
                Grid.SetColumn(tag, 2);
                head.Children.Add(tag);
            }
            cardContent.Children.Add(head);

            var cardBtn = new Button
            {
                Content = cardContent,
                HorizontalAlignment = HorizontalAlignment.Stretch,
                HorizontalContentAlignment = HorizontalAlignment.Stretch,
                Background = GitXPalette.CardBrush(dark),
                BorderBrush = GitXPalette.BorderBrush(dark),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(14),
                Padding = new Thickness(14, 12, 14, 12)
            };
            cardBtn.Click += async (_, _) => await Execute(() => Switch(p.Root));
            Grid.SetRow(cardBtn, i / columns);
            Grid.SetColumn(cardBtn, i % columns);
            grid.Children.Add(cardBtn);
        }
        DashboardHost.Children.Add(grid);
    }
}
