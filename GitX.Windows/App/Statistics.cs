using GitX.Client;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Windows.UI;

namespace GitX.Desktop;

public sealed partial class MainWindow
{
    private void StatisticsMenu()
    {
        var menu = Menu(T("统计", "Activity"));
        if (repo != null) Entry(menu, T("当前仓库", "Current repository"), () => Dashboard(false));
        Entry(menu, T("全部仓库", "All repositories"), () => Dashboard(true));
    }

    private async Task Dashboard(bool all)
    {
        var roots = all ? State.Projects.Select(p => p.Root).ToArray() : [repo!.Root];
        var stats = await Repository.Statistics(roots, lifetime.Token);
        var streak = stats.Streaks();
        var total = stats.Days.Values.Sum();
        var content = Form(Note(T($"近 53 周   ·   {stats.Projects} 个仓库   ·   {total} 次提交",
            $"53 weeks   ·   {stats.Projects} repositories   ·   {total} commits")));
        var grid = new Canvas { Width = 424, Height = 56 };
        int peak = Math.Max(1, stats.Days.Values.DefaultIfEmpty(0).Max());
        for (int i = 0; i < 371; i++)
        {
            var date = stats.Start.AddDays(i);
            if (date > stats.Today) break;
            int count = stats.Days.GetValueOrDefault(date);
            byte alpha = count == 0 ? (byte)26 : (byte)(78 + 177 * Math.Sqrt((double)count / peak));
            var square = new Border { Width = 7, Height = 7, CornerRadius = new CornerRadius(1.5),
                Background = new SolidColorBrush(Color.FromArgb(alpha, 24, 174, 116)) };
            ToolTipService.SetToolTip(square, $"{date:yyyy-MM-dd}   ·   {count}");
            Canvas.SetLeft(square, i / 7 * 8);
            Canvas.SetTop(square, i % 7 * 8);
            grid.Children.Add(square);
        }
        content.Children.Add(new Viewbox { Child = grid, StretchDirection = StretchDirection.DownOnly });
        content.Children.Add(Note(T($"连续 {streak.Current} 天   ·   最长 {streak.Longest} 天",
            $"Current streak {streak.Current} days   ·   Best {streak.Longest} days")));
        var trend = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 5 };
        int[] weeks = stats.Weeks[^12..];
        for (int i = 0; i < weeks.Length; i++)
        {
            var bar = new Border { Width = 22, Height = 2 + 52.0 * weeks[i] / Math.Max(1, weeks.Max()),
                VerticalAlignment = VerticalAlignment.Bottom, CornerRadius = new CornerRadius(3),
                Background = new SolidColorBrush(Color.FromArgb(200, 75, 142, 227)) };
            ToolTipService.SetToolTip(bar, $"{stats.Start.AddDays((41 + i) * 7):yyyy-MM-dd}   ·   {weeks[i]}");
            trend.Children.Add(bar);
        }
        content.Children.Add(Note(T("近 12 周", "Last 12 weeks")));
        content.Children.Add(trend);
        void Ranking(string heading, Dictionary<string, int> counts)
        {
            content.Children.Add(new TextBlock { Text = heading, FontSize = 17 });
            content.Children.Add(Note(string.Join("\n", counts.OrderByDescending(p => p.Value).Take(8).Select(p => $"{p.Value}    {p.Key}"))));
        }
        Ranking(T("贡献者", "Contributors"), stats.Authors);
        Ranking(T("热点文件 · 每仓库最近 300 次提交", "Hot files · latest 300 commits per repository"), stats.Files);
        if (stats.Unavailable.Count > 0)
            content.Children.Add(Note(T("未计入：", "Skipped: ") + string.Join("\n", stats.Unavailable)));
        await new ContentDialog { XamlRoot = Shell.XamlRoot, RequestedTheme = Shell.RequestedTheme,
            Title = all ? T("全局统计", "All projects") : ActiveProject.Name,
            Content = new ScrollViewer { Content = content, MaxHeight = Math.Max(170, Shell.ActualHeight - 240) },
            CloseButtonText = T("关闭", "Close") }.ShowAsync();
    }
}
