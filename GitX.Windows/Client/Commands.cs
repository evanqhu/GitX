using System.Diagnostics;
using System.Text;

namespace GitX.Client;

internal static class Commands
{
    private static readonly Encoding Utf8 = new UTF8Encoding(false);

    public static string FindGit()
    {
        string name = OperatingSystem.IsWindows() ? "git.exe" : "git";
        var directories = (Environment.GetEnvironmentVariable("PATH") ?? "").Split(Path.PathSeparator)
            .Select(p => p.Trim('"')).Where(Path.IsPathFullyQualified).ToList();
        if (OperatingSystem.IsWindows())
        {
            directories.Add(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "Git", "cmd"));
            directories.Add(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs", "Git", "cmd"));
        }
        return directories.Select(d => Path.Combine(d, name)).FirstOrDefault(File.Exists)
            ?? throw new FileNotFoundException("请先安装 Git for Windows。 / Install Git for Windows first.");
    }

    public static async Task<string> Run(string executable, string directory, IEnumerable<string> args,
        CancellationToken token, string? input = null, bool allowDifference = false, int limit = 8_000_000)
    {
        token.ThrowIfCancellationRequested();
        var start = new ProcessStartInfo(executable)
        {
            WorkingDirectory = directory,
            UseShellExecute = false, CreateNoWindow = true,
            RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true,
            StandardInputEncoding = Utf8, StandardOutputEncoding = Utf8, StandardErrorEncoding = Utf8
        };
        foreach (var arg in args) start.ArgumentList.Add(arg);
        start.Environment["GIT_TERMINAL_PROMPT"] = "0";
        start.Environment["GIT_EDITOR"] = "true";
        using var process = Process.Start(start) ?? throw new IOException(executable);
        void Stop()
        {
            try { if (!process.HasExited) process.Kill(entireProcessTree: true); }
            catch (InvalidOperationException) { }
            catch (System.ComponentModel.Win32Exception) { }
        }
        using var registration = token.Register(Stop);
        async Task<string> Read(StreamReader stream, int max)
        {
            var text = new StringBuilder();
            var buffer = new char[8192];
            int n;
            while ((n = await stream.ReadAsync(buffer, token).ConfigureAwait(false)) > 0)
            {
                if (text.Length + n > max)
                {
                    Stop();
                    throw new InvalidDataException("输出过大，已停止加载。 / Output exceeds the preview limit.");
                }
                text.Append(buffer, 0, n);
            }
            return text.ToString();
        }
        var output = Read(process.StandardOutput, limit);
        var error = Read(process.StandardError, 256_000);
        try
        {
            using (var writer = process.StandardInput)
                if (input != null) await writer.WriteAsync(input.AsMemory(), token).ConfigureAwait(false);
            await Task.WhenAll(output, error, process.WaitForExitAsync(token)).ConfigureAwait(false);
            token.ThrowIfCancellationRequested();
            if (process.ExitCode != 0 && !(allowDifference && process.ExitCode == 1))
                throw new IOException(string.IsNullOrWhiteSpace(error.Result)
                    ? $"{Path.GetFileName(executable)} ({process.ExitCode})" : error.Result.Trim());
            return output.Result;
        }
        catch
        {
            Stop();
            token.ThrowIfCancellationRequested();
            throw;
        }
    }
}
