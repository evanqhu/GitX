using GitX.Client;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using System.Diagnostics;

namespace GitX.Desktop;

public sealed partial class MainWindow
{
    private static readonly HttpClient ReleasesHttp = new() { Timeout = TimeSpan.FromSeconds(30), MaxResponseContentBufferSize = 4_000_000 };
    private static bool checkedOnLaunch;
    private static Version Installed => typeof(App).Assembly.GetName().Version!;

    private void UpdateMenu(MenuFlyout library)
    {
        Entry(library, T("检查更新", "Check for updates"), () => CheckUpdate(false));
        Entry(library, T("打开发布页", "Open Releases"), () =>
        {
            Process.Start(new ProcessStartInfo(Release.RepositoryUrl + "/releases") { UseShellExecute = true });
            return Task.CompletedTask;
        });
    }

    private async void StartupUpdate(object sender, RoutedEventArgs args)
    {
        if (checkedOnLaunch || !State.CheckUpdates) return;
        checkedOnLaunch = true;
        try
        {
            var release = await Release.Latest(ReleasesHttp, Installed, lifetime.Token);
            if (release != null && release.Version.ToString() != State.SkippedVersion && !busy && !lifetime.IsCancellationRequested)
                await Execute(() => CheckUpdate(true, release));
        }
        catch (Exception ex) when (ex is HttpRequestException or OperationCanceledException or IOException or System.Text.Json.JsonException or InvalidOperationException)
        {
            if (!lifetime.IsCancellationRequested) Notice.Text = T("自动检查更新失败，可手动重试。", "Update check failed. Retry manually.");
        }
    }

    private async Task CheckUpdate(bool automatic, Release? release = null)
    {
        release ??= await Release.Latest(ReleasesHttp, Installed, lifetime.Token);
        if (release == null)
        {
            if (!automatic) Notice.Text = T("暂无新版 Windows x64 安装包", "No newer Windows x64 installer");
            return;
        }
        var dialog = new ContentDialog
        {
            XamlRoot = Shell.XamlRoot, RequestedTheme = Shell.RequestedTheme,
            Title = $"GitX  {Installed.ToString(3)} → {release.Version}",
            PrimaryButtonText = T("下载并校验", "Download and verify"),
            SecondaryButtonText = T("跳过此版本", "Skip version"), CloseButtonText = T("稍后", "Later"),
            Content = new ScrollViewer { MaxHeight = 340, Content = Note(release.Notes) }
        };
        var choice = await dialog.ShowAsync();
        if (choice == ContentDialogResult.Secondary) { State.SkippedVersion = release.Version.ToString(); Save(); }
        if (choice != ContentDialogResult.Primary) return;
        string path = await release.DownloadVerified(ReleasesHttp,
            new Progress<int>(percent => Notice.Text = T("下载更新 ", "Downloading ") + percent + "%"), lifetime.Token);
        bool started = false;
        try
        {
            await using var guard = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read);
            await Release.VerifyPublisher(path, lifetime.Token);
            if (!await Ask(T("开始安装？", "Install update?"), Note(T("请先保存工作并关闭其他 GitX 窗口。", "Save your work and close other GitX windows first.")))) return;
            started = Process.Start(new ProcessStartInfo(path) { UseShellExecute = true }) != null;
            if (started) Close();
        }
        finally
        {
            if (!started)
            {
                if (File.Exists(path)) File.Delete(path);
                var dir = Path.GetDirectoryName(path);
                if (dir != null && Directory.Exists(dir)) Directory.Delete(dir);
            }
        }
    }
}
