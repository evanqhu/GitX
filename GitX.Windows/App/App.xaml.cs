using Microsoft.UI.Xaml;
using System.Runtime.InteropServices;

namespace GitX.Desktop;

public partial class App : Application
{
    private MainWindow? window;
    private static int crashReported;

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int MessageBoxW(IntPtr hWnd, string text, string caption, uint type);

    public App()
    {
        UnhandledException += (_, e) => LogCrash("UI", e.Exception, e.Message);
        AppDomain.CurrentDomain.UnhandledException += (_, e) =>
            LogCrash("Domain", e.ExceptionObject as Exception, e.ExceptionObject?.ToString());
        InitializeComponent();
    }

    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        try
        {
            window = new MainWindow();
            window.Activate();
        }
        catch (Exception ex)
        {
            LogCrash("Launch", ex, ex.Message);
            throw;
        }
    }

    private static void LogCrash(string stage, Exception? ex, string? fallback = null)
    {
        string logPath = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "GitX", "crash.log");
        string detail = ex != null ? ex.ToString() : (fallback ?? "Unknown error");
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(logPath)!);
            string entry = $"[{DateTimeOffset.Now:O}] [{stage}] HResult=0x{(ex?.HResult ?? 0):X8}{Environment.NewLine}{detail}{Environment.NewLine}{Environment.NewLine}";
            File.AppendAllText(logPath, entry);
        }
        catch { }

        if (Environment.GetEnvironmentVariable("GITX_NO_ERROR_DIALOG") == "1") return;
        if (Interlocked.Exchange(ref crashReported, 1) != 0) return;
        try
        {
            string message = $"GitX failed during {stage}.{Environment.NewLine}{Environment.NewLine}" +
                $"{(ex?.Message ?? fallback ?? "Unknown error")}{Environment.NewLine}{Environment.NewLine}" +
                $"Crash log: {logPath}";
            MessageBoxW(IntPtr.Zero, message, "GitX Startup Error", 0x00000010);
        }
        catch { }
    }
}
