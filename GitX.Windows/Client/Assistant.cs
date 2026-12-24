using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;

namespace GitX.Client;

public sealed class Assistant
{
    public string Endpoint { get; set; } = "http://localhost:11434/v1";
    public string Model { get; set; } = "qwen2.5-coder:7b";
    public string Prompt { get; set; } = "Write a concise Conventional Commit message for this diff. Return only the message.";

    public Uri Destination()
    {
        var path = Endpoint.Trim().TrimEnd('/');
        if (!path.EndsWith("/chat/completions")) path += "/chat/completions";
        if (!Uri.TryCreate(path, UriKind.Absolute, out var uri) || uri.UserInfo.Length > 0 || uri.Query.Length > 0 ||
            uri.Fragment.Length > 0 || !(uri.Scheme == "https" || uri.Scheme == "http" && uri.IsLoopback))
            throw new InvalidOperationException("仅支持 HTTPS 或本机 HTTP。 / Use HTTPS or loopback HTTP.");
        return uri;
    }

    public async Task<string> Generate(HttpClient http, string key, string diff, CancellationToken token)
    {
        if (string.IsNullOrWhiteSpace(diff) || diff.Length > 12000 || string.IsNullOrWhiteSpace(Model))
            throw new ArgumentException("请检查模型和差异。 / Check the model and diff.");
        using var request = new HttpRequestMessage(HttpMethod.Post, Destination());
        if (!string.IsNullOrWhiteSpace(key)) request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", key.Trim());
        request.Content = JsonContent.Create(new
        {
            model = Model, stream = false,
            messages = new[] { new { role = "system", content = Prompt }, new { role = "user", content = diff } }
        });
        using var response = await http.SendAsync(request, token).ConfigureAwait(false);
        response.EnsureSuccessStatusCode();
        using var json = JsonDocument.Parse(await response.Content.ReadAsStreamAsync(token).ConfigureAwait(false));
        var result = json.RootElement;
        if (result.TryGetProperty("status_code", out var status) && status.GetInt32() is < 200 or >= 300)
            throw new HttpRequestException($"HTTP {status.GetInt32()}");
        if (result.TryGetProperty("body", out var body)) result = body;
        if (result.TryGetProperty("choices", out var choices) && choices.GetArrayLength() > 0 &&
            choices[0].GetProperty("message").GetProperty("content").GetString()?.Trim() is { Length: > 0 } value)
            return value.Trim('`').Trim();
        throw new InvalidDataException("未返回提交信息。 / No commit message returned.");
    }
}

public sealed partial class Repository
{
    public async Task<string> AssistantDiff(Project project, string? list, CancellationToken token)
    {
        var current = await Status(token);
        var files = current.Changes.Where(c => !c.Conflict && !project.IsProtected(c)
            && (list == null ? c.Staged : project.GroupOf(c) == list)).ToArray();
        if (files.Length == 0) throw new InvalidOperationException("没有可发送的更改。 / No eligible changes.");
        var patch = await Patch(files, list == null, binary: false);
        if (patch.Length == 0) throw new InvalidOperationException("没有差异。 / No diff.");
        return patch[..Math.Min(12000, patch.Length)];
    }
}
