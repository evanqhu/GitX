using System.Security.Cryptography;
using System.Text.Json;

namespace GitX.Client;

public sealed record Release(Version Version, string Notes, Uri Download, long Size, string Digest)
{
    public const string RepositoryUrl = "https://github.com/zcnovice/GitX";
    private const long MaxSize = 1024L * 1024 * 1024;

    public static Release? Parse(string json, Version installed)
    {
        using var data = JsonDocument.Parse(json);
        var root = data.RootElement;
        if (root.GetProperty("draft").GetBoolean() || root.GetProperty("prerelease").GetBoolean()) return null;
        string? tag = root.GetProperty("tag_name").GetString();
        if (tag == null || !tag.StartsWith('v') || !Version.TryParse(tag[1..], out var version)
            || version.Build < 0 || version.Revision >= 0 || tag != "v" + version || version <= installed) return null;
        string name = $"GitX-{tag}-Windows-x64.exe";
        string url = $"{RepositoryUrl}/releases/download/{tag}/{name}";
        foreach (var asset in root.GetProperty("assets").EnumerateArray())
        {
            if (asset.GetProperty("name").GetString() != name || asset.GetProperty("browser_download_url").GetString() != url) continue;
            long size = asset.GetProperty("size").GetInt64();
            if (size is <= 0 or > MaxSize || !asset.TryGetProperty("digest", out var d) ||
                d.GetString() is not string digest || !digest.StartsWith("sha256:") || digest.Length != 71 ||
                !digest[7..].All(Uri.IsHexDigit)) throw new InvalidDataException("安装包校验信息无效。 / Invalid installer metadata.");
            return new(version, root.TryGetProperty("body", out var body) ? body.GetString() ?? "" : "", new Uri(url), size, digest[7..]);
        }
        return null;
    }

    public static async Task<Release?> Latest(HttpClient http, Version installed, CancellationToken token)
    {
        using var request = new HttpRequestMessage(HttpMethod.Get, "https://api.github.com/repos/zcnovice/GitX/releases/latest");
        request.Headers.UserAgent.ParseAdd("GitX-Windows/" + installed);
        using var response = await http.SendAsync(request, token).ConfigureAwait(false);
        response.EnsureSuccessStatusCode();
        return Parse(await response.Content.ReadAsStringAsync(token).ConfigureAwait(false), installed);
    }

    public async Task<string> DownloadVerified(HttpClient http, IProgress<int>? progress, CancellationToken token)
    {
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(token);
        timeout.CancelAfter(TimeSpan.FromMinutes(10));
        token = timeout.Token;
        using var response = await http.GetAsync(Download, HttpCompletionOption.ResponseHeadersRead, token).ConfigureAwait(false);
        response.EnsureSuccessStatusCode();
        await using var input = await response.Content.ReadAsStreamAsync(token).ConfigureAwait(false);
        var directory = Directory.CreateTempSubdirectory("GitX-update-");
        string path = Path.Combine(directory.FullName, "GitX-Setup.exe");
        try
        {
            await using var file = new FileStream(path, FileMode.CreateNew, FileAccess.Write, FileShare.None, 81920, true);
            using var hash = IncrementalHash.CreateHash(HashAlgorithmName.SHA256);
            byte[] buffer = new byte[81920];
            int n, reported = -1;
            long total = 0;
            while ((n = await input.ReadAsync(buffer, token).ConfigureAwait(false)) > 0)
            {
                total += n;
                if (total > Size) throw new InvalidDataException("Invalid size");
                hash.AppendData(buffer, 0, n);
                await file.WriteAsync(buffer.AsMemory(0, n), token).ConfigureAwait(false);
                int percent = (int)(total * 100 / Size);
                if (percent != reported) progress?.Report(reported = percent);
            }
            if (total != Size || !string.Equals(Convert.ToHexString(hash.GetHashAndReset()), Digest, StringComparison.OrdinalIgnoreCase))
                throw new InvalidDataException("SHA-256 校验失败。 / SHA-256 mismatch.");
            return path;
        }
        catch { File.Delete(path); directory.Delete(); throw; }
    }

    public static async Task VerifyPublisher(string installer, CancellationToken token)
    {
        if (!OperatingSystem.IsWindows()) throw new PlatformNotSupportedException();
        var powershell = Path.Combine(Environment.SystemDirectory, "WindowsPowerShell", "v1.0", "powershell.exe");
        // Both paths come from the process, never the release description. Read via stdin as Base64 UTF-8.
        var paths = Convert.ToBase64String(System.Text.Encoding.UTF8.GetBytes(Environment.ProcessPath + "\n" + installer));
        const string script = """
            $ErrorActionPreference = 'Stop'
            $files = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String([Console]::ReadLine())).Split([char]10)
            $app = Get-AuthenticodeSignature -LiteralPath $files[0]
            $setup = Get-AuthenticodeSignature -LiteralPath $files[1]
            if ($app.Status -eq 'Valid' -and $setup.Status -eq 'Valid' -and
                $app.SignerCertificate.Thumbprint -eq $setup.SignerCertificate.Thumbprint) { 'verified' }
            """;
        var result = await Commands.Run(powershell, Environment.SystemDirectory,
            ["-NoProfile", "-NonInteractive", "-Command", script], token, paths + "\n");
        if (result.Trim() != "verified")
            throw new InvalidDataException("发布者签名不匹配或开发版未签名，请从发布页手动更新。 / Publisher not verified. Update manually from Releases.");
    }
}
