using GitX.Client;
using Microsoft.UI;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Windows.UI;

namespace GitX.Desktop;

public sealed partial class MainWindow
{
    private async Task OpenSettings()
    {
        settingsDialogOpen = true;
        Release? pendingRelease = null;
        string activeTab = "general"; // "general" | "ai"
        string gitPath = "";
        string gitVersion = "";
        bool gitLoaded = false;
        bool isCheckingUpdate = false;
        bool isTestingAi = false;
        string? aiTestMessage = null;
        bool aiTestOk = false;
        bool dialogClosed = false;

        // Editable AI draft state preserved across tab/theme/language re-renders.
        string[] presetEndpoints = ["http://localhost:11434/v1", "https://api.openai.com/v1", "https://api.deepseek.com/v1", ""];
        string[] presetModels = ["qwen2.5-coder:7b", "gpt-4o-mini", "deepseek-chat", ""];
        string aiEndpoint = State.Assistant.Endpoint;
        string aiModel = State.Assistant.Model;
        string aiKey = State.Assistant.ApiKey;
        string aiPrompt = State.Assistant.Prompt;
        int aiPresetIndex = Array.IndexOf(presetEndpoints, aiEndpoint);
        if (aiPresetIndex < 0) aiPresetIndex = 3;

        void PersistAiDraft()
        {
            State.Assistant = new Assistant
            {
                Endpoint = aiEndpoint.Trim(),
                Model = aiModel.Trim(),
                ApiKey = aiKey,
                Prompt = aiPrompt
            };
            Save();
        }

        static string HostOf(string url) =>
            Uri.TryCreate(url.Trim(), UriKind.Absolute, out var uri) ? uri.Host : url.Trim();

        var dialog = new ContentDialog
        {
            XamlRoot = Shell.XamlRoot,
            RequestedTheme = Shell.RequestedTheme
        };
        dialog.Resources["ContentDialogMaxWidth"] = 700d;
        dialog.Resources["ContentDialogMinWidth"] = 560d;

        var shell = new StackPanel { Spacing = 12, MinWidth = 520 };
        var scroller = new ScrollViewer
        {
            MaxHeight = Math.Clamp(Shell.ActualHeight - 310, 220, 430),
            VerticalScrollBarVisibility = ScrollBarVisibility.Auto
        };
        var bodyHost = new StackPanel { Spacing = 10, Padding = new Thickness(0, 2, 14, 14) };
        scroller.Content = bodyHost;
        var tabBarHost = new Border { HorizontalAlignment = HorizontalAlignment.Left };
        shell.Children.Add(tabBarHost);
        shell.Children.Add(scroller);
        dialog.Content = shell;

        Border MakeCard(string title, string glyph, Color tint, IEnumerable<UIElement> rows)
        {
            var dark = IsDark;
            var stack = new StackPanel { Spacing = 10 };
            var head = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 9 };
            head.Children.Add(new Border
            {
                Width = 24, Height = 24, CornerRadius = new CornerRadius(7),
                Background = new SolidColorBrush(Color.FromArgb(dark ? (byte)56 : (byte)32, tint.R, tint.G, tint.B)),
                Child = new FontIcon
                {
                    Glyph = glyph, FontSize = 11.5, Foreground = new SolidColorBrush(tint),
                    HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center
                }
            });
            head.Children.Add(new TextBlock
            {
                Text = title, FontSize = 13.5, FontWeight = Microsoft.UI.Text.FontWeights.Bold,
                Foreground = GitXPalette.TextPrimary(dark), VerticalAlignment = VerticalAlignment.Center
            });
            stack.Children.Add(head);

            bool first = true;
            foreach (var row in rows)
            {
                if (!first)
                {
                    stack.Children.Add(new Border
                    {
                        Height = 1,
                        Background = GitXPalette.BorderBrush(dark)
                    });
                }
                stack.Children.Add(row);
                first = false;
            }

            return new Border
            {
                Background = GitXPalette.CardBrush(dark),
                BorderBrush = GitXPalette.BorderBrush(dark),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(12),
                Padding = new Thickness(14, 11, 14, 11),
                Child = stack
            };
        }

        Grid SettingRow(string label, string? subtitle, UIElement control)
        {
            var dark = IsDark;
            var grid = new Grid { ColumnSpacing = 12 };
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var info = new StackPanel { VerticalAlignment = VerticalAlignment.Center, Spacing = 2 };
            info.Children.Add(new TextBlock
            {
                Text = label, FontSize = 12.5, FontWeight = Microsoft.UI.Text.FontWeights.Medium,
                Foreground = GitXPalette.TextPrimary(dark)
            });
            if (!string.IsNullOrEmpty(subtitle))
            {
                info.Children.Add(new TextBlock
                {
                    Text = subtitle, FontSize = 11,
                    Foreground = GitXPalette.TextSecondary(dark), TextWrapping = TextWrapping.Wrap
                });
            }
            grid.Children.Add(info);
            if (control is FrameworkElement fe)
            {
                fe.VerticalAlignment = VerticalAlignment.Center;
                Grid.SetColumn(fe, 1);
            }
            grid.Children.Add(control);
            return grid;
        }

        Border SegmentedControl(IEnumerable<(string Key, string Label)> options, string current, Action<string> onPick)
        {
            var dark = IsDark;
            var panel = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 2 };
            foreach (var (key, label) in options)
            {
                bool active = key == current;
                var target = key;
                var btn = new Button
                {
                    Content = label,
                    FontSize = 11.5,
                    Padding = new Thickness(11, 4, 11, 4),
                    CornerRadius = new CornerRadius(9),
                    BorderThickness = new Thickness(0),
                    FontWeight = active ? Microsoft.UI.Text.FontWeights.SemiBold : Microsoft.UI.Text.FontWeights.Normal,
                    Background = active ? GitXPalette.AccentBrush(dark) : new SolidColorBrush(Colors.Transparent),
                    Foreground = active ? new SolidColorBrush(Colors.White) : GitXPalette.TextSecondary(dark)
                };
                btn.Click += (_, _) => onPick(target);
                panel.Children.Add(btn);
            }
            return new Border
            {
                Background = GitXPalette.PillBrush(dark),
                BorderBrush = GitXPalette.BorderBrush(dark),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(12),
                Padding = new Thickness(3),
                Child = panel
            };
        }

        void Render()
        {
            if (dialogClosed) return;
            var dark = IsDark;
            dialog.RequestedTheme = Shell.RequestedTheme;
            dialog.Title = T("设置", "Settings");
            dialog.CloseButtonText = T("完成", "Done");

            tabBarHost.Child = SegmentedControl(
                [("general", T("通用", "General")), ("ai", T("AI 助手", "AI Assistant"))],
                activeTab,
                key => { activeTab = key; Render(); });

            bodyHost.Children.Clear();
            if (activeTab == "general")
            {
                // Card 1: Appearance & Experience
                var langSeg = SegmentedControl(
                    [("", T("系统", "System")), ("zh", "简体中文"), ("en", "English")],
                    State.Language,
                    val =>
                    {
                        State.Language = val;
                        Save();
                        Localize();
                        if (repo != null) DrawTabs();
                        RenderSidebar();
                        if (topMode == "dashboard") RenderDashboard();
                        else if (topMode == "stats") _ = LoadStatsInto(StatsHost, true);
                        Render();
                    });

                var themeSeg = SegmentedControl(
                    [("Default", T("系统", "System")), ("Light", T("浅色", "Light")), ("Dark", T("深色", "Dark"))],
                    State.Theme,
                    val =>
                    {
                        State.Theme = val;
                        Shell.RequestedTheme = Enum.Parse<ElementTheme>(val);
                        Save();
                        ApplyTitleBarColors();
                        Localize();
                        if (repo != null) DrawTabs();
                        RenderSidebar();
                        if (topMode == "dashboard") RenderDashboard();
                        else if (topMode == "stats") _ = LoadStatsInto(StatsHost, true);
                        Render();
                    });

                var autoRefreshToggle = new ToggleSwitch
                {
                    IsOn = State.AutoRefresh,
                    OnContent = "", OffContent = "", MinWidth = 0
                };
                autoRefreshToggle.Toggled += (_, _) =>
                {
                    State.AutoRefresh = autoRefreshToggle.IsOn;
                    Save();
                    if (!State.AutoRefresh) StopWatching();
                    else if (repo != null) _ = Watch(repo);
                };

                bodyHost.Children.Add(MakeCard(
                    T("外观与体验", "Appearance & Experience"), "\uE790",
                    Color.FromArgb(255, 0x4A, 0x8E, 0xF7),
                    [
                        SettingRow(T("界面语言", "Language"), T("实时切换全应用显示语言", "Switch app display language immediately"), langSeg),
                        SettingRow(T("主题模式", "Theme Mode"), T("支持浅色、深色或跟随系统", "Light, dark, or match system appearance"), themeSeg),
                        SettingRow(T("自动监听本地文件改动", "Auto-watch Local Changes"), T("通过文件系统监听自动刷新工作区状态", "Automatically refresh workspace status on file changes"), autoRefreshToggle)
                    ]));

                // Card 2: Git Environment
                UIElement pathValue = !gitLoaded
                    ? new TextBlock { Text = T("检测中…", "Detecting…"), FontSize = 11.5, Foreground = GitXPalette.TextSecondary(dark) }
                    : gitPath.Length == 0
                        ? GitXPalette.CreatePillBadge(T("未检测到", "Not detected"),
                            Color.FromArgb(255, 0xD9, 0x6B, 0x27), Color.FromArgb(32, 0xF5, 0x9E, 0x0B), 11)
                        : new Border
                        {
                            Background = GitXPalette.PillBrush(dark), CornerRadius = new CornerRadius(8),
                            Padding = new Thickness(9, 4, 9, 4),
                            Child = new TextBlock
                            {
                                Text = gitPath, FontFamily = new FontFamily("Consolas"), FontSize = 11,
                                Foreground = GitXPalette.TextPrimary(dark), IsTextSelectionEnabled = true,
                                MaxWidth = 340, TextTrimming = TextTrimming.CharacterEllipsis
                            }
                        };
                UIElement versionValue = new Border
                {
                    Background = GitXPalette.PillBrush(dark), CornerRadius = new CornerRadius(8),
                    Padding = new Thickness(9, 4, 9, 4),
                    Child = new TextBlock
                    {
                        Text = !gitLoaded ? T("检测中…", "Detecting…") : (gitVersion.Length > 0 ? gitVersion : T("未知", "Unknown")),
                        FontFamily = new FontFamily("Consolas"), FontSize = 11,
                        Foreground = GitXPalette.TextPrimary(dark), IsTextSelectionEnabled = true
                    }
                };
                bodyHost.Children.Add(MakeCard(
                    T("Git 环境", "Git Environment"), "\uE756",
                    Color.FromArgb(255, 0x39, 0xB8, 0x7A),
                    [
                        SettingRow(T("Git 路径", "Git Path"), null, pathValue),
                        SettingRow(T("Git 版本", "Git Version"), null, versionValue)
                    ]));

                // Card 3: Software Updates
                var verStack = new StackPanel { Spacing = 4 };
                var verTitleLine = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
                verTitleLine.Children.Add(new TextBlock
                {
                    Text = T("当前版本", "Current Version"), FontSize = 12.5,
                    FontWeight = Microsoft.UI.Text.FontWeights.Medium, Foreground = GitXPalette.TextPrimary(dark),
                    VerticalAlignment = VerticalAlignment.Center
                });
                verTitleLine.Children.Add(GitXPalette.CreatePillBadge($"v{Installed.ToString(3)}",
                    GitXPalette.TextPrimary(dark).Color, GitXPalette.PillBrush(dark).Color, 11));
                verStack.Children.Add(verTitleLine);

                UIElement statusBadge;
                if (isCheckingUpdate)
                {
                    statusBadge = new TextBlock
                    {
                        Text = T("正在检查最新版本…", "Checking latest release…"),
                        FontSize = 11, Foreground = GitXPalette.TextSecondary(dark)
                    };
                }
                else if (lastUpdateError != null)
                {
                    statusBadge = GitXPalette.CreatePillBadge(lastUpdateError,
                        Color.FromArgb(255, 0xDC, 0x26, 0x26), Color.FromArgb(28, 0xEF, 0x44, 0x44), 10.5);
                }
                else if (lastUpdateResult?.Status == ReleaseCheckStatus.Available && lastUpdateResult.Release is { } avail)
                {
                    statusBadge = GitXPalette.CreatePillBadge(
                        T($"发现新版本 v{avail.Version}", $"Update available: v{avail.Version}"),
                        Color.FromArgb(255, 0xD9, 0x4E, 0x3B), Color.FromArgb(30, 0xF0, 0x6A, 0x4E), 10.5);
                }
                else if (lastUpdateResult?.Status == ReleaseCheckStatus.NoWindowsAsset)
                {
                    statusBadge = GitXPalette.CreatePillBadge(
                        T($"v{lastUpdateResult.LatestVersion} Windows 包未就绪", $"v{lastUpdateResult.LatestVersion} Windows installer pending"),
                        Color.FromArgb(255, 0xD9, 0x6B, 0x27), Color.FromArgb(30, 0xF5, 0x9E, 0x0B), 10.5);
                }
                else if (lastUpdateResult?.Status == ReleaseCheckStatus.UpToDate)
                {
                    statusBadge = GitXPalette.CreatePillBadge(
                        T("✓ 已是最新版本", "✓ Up to date"),
                        Color.FromArgb(255, 0x05, 0x96, 0x69), Color.FromArgb(28, 0x10, 0xB9, 0x81), 10.5);
                }
                else
                {
                    statusBadge = new TextBlock
                    {
                        Text = T("来源：github.com/zcnovice/GitX/releases", "Source: github.com/zcnovice/GitX/releases"),
                        FontSize = 11, Foreground = GitXPalette.TextSecondary(dark)
                    };
                }
                verStack.Children.Add(statusBadge);

                var updateHeader = new Grid { ColumnSpacing = 12 };
                updateHeader.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
                updateHeader.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
                updateHeader.Children.Add(verStack);

                Button updateBtn;
                if (lastUpdateResult?.Status == ReleaseCheckStatus.Available && lastUpdateResult.Release is { } readyRelease)
                {
                    updateBtn = new Button
                    {
                        Content = T($"查看更新 v{readyRelease.Version}", $"View v{readyRelease.Version}"),
                        Style = (Style)Application.Current.Resources["AccentButtonStyle"],
                        CornerRadius = new CornerRadius(9), Padding = new Thickness(12, 6, 12, 6), FontSize = 12,
                        VerticalAlignment = VerticalAlignment.Center
                    };
                    updateBtn.Click += (_, _) =>
                    {
                        pendingRelease = readyRelease;
                        dialog.Hide();
                    };
                }
                else
                {
                    updateBtn = new Button
                    {
                        Content = isCheckingUpdate ? T("检查中…", "Checking…") : T("检查更新", "Check for Updates"),
                        IsEnabled = !isCheckingUpdate,
                        CornerRadius = new CornerRadius(9), Padding = new Thickness(12, 6, 12, 6), FontSize = 12,
                        VerticalAlignment = VerticalAlignment.Center
                    };
                    updateBtn.Click += async (_, _) =>
                    {
                        isCheckingUpdate = true;
                        Render();
                        try { await PerformUpdateCheckAsync(); }
                        catch (Exception ex) { lastUpdateError = ex.Message; }
                        finally
                        {
                            isCheckingUpdate = false;
                            Render();
                        }
                    };
                }
                Grid.SetColumn(updateBtn, 1);
                updateHeader.Children.Add(updateBtn);

                var autoCheckToggle = new ToggleSwitch
                {
                    IsOn = State.CheckUpdates,
                    OnContent = "", OffContent = "", MinWidth = 0
                };
                autoCheckToggle.Toggled += (_, _) =>
                {
                    State.CheckUpdates = autoCheckToggle.IsOn;
                    Save();
                };

                var updateRows = new List<UIElement>
                {
                    updateHeader,
                    SettingRow(
                        T("启动时自动检查更新", "Check for Updates on Launch"),
                        T("通过 GitHub Releases API 静默检查新版本", "Silently check GitHub Releases for new versions"),
                        autoCheckToggle)
                };

                if (!string.IsNullOrWhiteSpace(State.SkippedVersion))
                {
                    var clearSkipBtn = new Button
                    {
                        Content = T("清除跳过", "Reset"),
                        FontSize = 11.5, Padding = new Thickness(10, 4, 10, 4), CornerRadius = new CornerRadius(8)
                    };
                    clearSkipBtn.Click += (_, _) =>
                    {
                        State.SkippedVersion = "";
                        Save();
                        Render();
                    };
                    updateRows.Add(SettingRow(
                        T($"已跳过版本 v{State.SkippedVersion}", $"Skipped version v{State.SkippedVersion}"),
                        T("清除后将在启动时再次提醒此版本", "Reset to be notified about this version again"),
                        clearSkipBtn));
                }

                var footerRow = new Grid();
                footerRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
                footerRow.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
                var releasesLink = new Button
                {
                    Content = T("在 GitHub Releases 查看所有版本 ↗", "View All Releases on GitHub ↗"),
                    FontSize = 11.5, Padding = new Thickness(0, 2, 0, 2),
                    Background = new SolidColorBrush(Colors.Transparent), BorderThickness = new Thickness(0),
                    Foreground = GitXPalette.AccentBrush(dark)
                };
                releasesLink.Click += (_, _) => OpenExternalUrl(Release.RepositoryUrl + "/releases");
                footerRow.Children.Add(releasesLink);
                if (lastUpdateCheckedAt is { } checkedAt)
                {
                    var tsText = new TextBlock
                    {
                        Text = T($"上次检查：{checkedAt.LocalDateTime:HH:mm:ss}", $"Last checked: {checkedAt.LocalDateTime:HH:mm:ss}"),
                        FontSize = 10.5, Foreground = GitXPalette.TextSecondary(dark),
                        VerticalAlignment = VerticalAlignment.Center
                    };
                    Grid.SetColumn(tsText, 1);
                    footerRow.Children.Add(tsText);
                }
                updateRows.Add(footerRow);

                bodyHost.Children.Add(MakeCard(
                    T("软件更新", "Software Updates"), "\uE896",
                    Color.FromArgb(255, 0xF0, 0x6A, 0x4E),
                    updateRows));
            }
            else
            {
                // AI Assistant tab
                var presetSeg = SegmentedControl(
                    [("0", "Ollama"), ("1", "OpenAI"), ("2", "DeepSeek"), ("3", T("自定义", "Custom"))],
                    aiPresetIndex.ToString(),
                    val =>
                    {
                        int next = int.Parse(val);
                        var prevHost = HostOf(aiEndpoint);
                        aiPresetIndex = next;
                        if (next < 3)
                        {
                            aiEndpoint = presetEndpoints[next];
                            aiModel = presetModels[next];
                            if (!string.Equals(prevHost, HostOf(aiEndpoint), StringComparison.OrdinalIgnoreCase))
                                aiKey = "";
                        }
                        aiTestMessage = null;
                        PersistAiDraft();
                        Render();
                    });

                var urlBox = new TextBox
                {
                    Text = aiEndpoint, PlaceholderText = "http://localhost:11434/v1",
                    FontFamily = new FontFamily("Consolas"), FontSize = 12,
                    CornerRadius = new CornerRadius(8), Width = 320
                };
                var modelBox = new TextBox
                {
                    Text = aiModel, PlaceholderText = "qwen2.5-coder:7b",
                    FontFamily = new FontFamily("Consolas"), FontSize = 12,
                    CornerRadius = new CornerRadius(8), Width = 320
                };
                var keyBox = new PasswordBox
                {
                    Password = aiKey, PlaceholderText = T("Ollama 本地可留空", "Optional for local Ollama"),
                    FontSize = 12, CornerRadius = new CornerRadius(8), Width = 320
                };
                urlBox.TextChanged += (_, _) =>
                {
                    var oldHost = HostOf(aiEndpoint);
                    aiEndpoint = urlBox.Text;
                    if (!string.Equals(oldHost, HostOf(aiEndpoint), StringComparison.OrdinalIgnoreCase))
                    {
                        aiKey = "";
                        keyBox.Password = "";
                    }
                    PersistAiDraft();
                };
                modelBox.TextChanged += (_, _) => { aiModel = modelBox.Text; PersistAiDraft(); };
                keyBox.PasswordChanged += (_, _) => { aiKey = keyBox.Password; PersistAiDraft(); };

                var testRow = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 10 };
                var testBtn = new Button
                {
                    Content = isTestingAi ? T("测试中…", "Testing…") : T("测试连接", "Test Connection"),
                    IsEnabled = !isTestingAi,
                    Style = (Style)Application.Current.Resources["AccentButtonStyle"],
                    CornerRadius = new CornerRadius(9), Padding = new Thickness(13, 6, 13, 6), FontSize = 12
                };
                testBtn.Click += async (_, _) =>
                {
                    PersistAiDraft();
                    isTestingAi = true;
                    aiTestMessage = null;
                    Render();
                    try
                    {
                        var reply = await State.Assistant.TestConnection(AssistantHttp, State.Assistant.ApiKey, lifetime.Token);
                        aiTestOk = true;
                        var snippet = reply.Length > 36 ? reply[..36] + "…" : reply;
                        aiTestMessage = T($"✓ 连接成功：{snippet}", $"✓ Connected: {snippet}");
                    }
                    catch (Exception ex)
                    {
                        aiTestOk = false;
                        aiTestMessage = T($"失败：{ex.Message}", $"Failed: {ex.Message}");
                    }
                    finally
                    {
                        isTestingAi = false;
                        Render();
                    }
                };
                testRow.Children.Add(testBtn);
                if (!string.IsNullOrEmpty(aiTestMessage))
                {
                    var badge = GitXPalette.CreatePillBadge(aiTestMessage,
                        aiTestOk ? Color.FromArgb(255, 0x05, 0x96, 0x69) : Color.FromArgb(255, 0xDC, 0x26, 0x26),
                        aiTestOk ? Color.FromArgb(28, 0x10, 0xB9, 0x81) : Color.FromArgb(28, 0xEF, 0x44, 0x44),
                        10.5);
                    if (badge.Child is TextBlock tb) { tb.MaxWidth = 310; tb.TextTrimming = TextTrimming.CharacterEllipsis; }
                    testRow.Children.Add(badge);
                }

                bodyHost.Children.Add(MakeCard(
                    T("AI 自动生成提交信息", "AI Commit Message Generation"), "\uE945",
                    Color.FromArgb(255, 0x8A, 0x63, 0xF2),
                    [
                        SettingRow(T("服务预设", "Provider Preset"), null, presetSeg),
                        SettingRow("Base URL", null, urlBox),
                        SettingRow(T("模型名称", "Model Name"), null, modelBox),
                        SettingRow("API Key", null, keyBox),
                        testRow
                    ]));

                var promptHeader = new Grid();
                promptHeader.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
                promptHeader.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
                promptHeader.Children.Add(new TextBlock
                {
                    Text = T("自定义提交信息生成提示词", "Custom commit message system prompt"),
                    FontSize = 11.5, Foreground = GitXPalette.TextSecondary(dark),
                    VerticalAlignment = VerticalAlignment.Center
                });
                var resetPromptBtn = new Button
                {
                    Content = T("恢复默认", "Reset Default"),
                    FontSize = 11.5, Padding = new Thickness(10, 4, 10, 4), CornerRadius = new CornerRadius(8)
                };
                resetPromptBtn.Click += (_, _) =>
                {
                    aiPrompt = Assistant.DefaultPrompt;
                    PersistAiDraft();
                    Render();
                };
                Grid.SetColumn(resetPromptBtn, 1);
                promptHeader.Children.Add(resetPromptBtn);

                var promptBox = new TextBox
                {
                    Text = aiPrompt,
                    AcceptsReturn = true,
                    TextWrapping = TextWrapping.Wrap,
                    FontFamily = new FontFamily("Consolas"),
                    FontSize = 11.5,
                    MinHeight = 120,
                    MaxHeight = 180,
                    CornerRadius = new CornerRadius(8)
                };
                promptBox.TextChanged += (_, _) => { aiPrompt = promptBox.Text; PersistAiDraft(); };

                bodyHost.Children.Add(MakeCard(
                    "System Prompt", "\uE8A5",
                    Color.FromArgb(255, 0x8A, 0x63, 0xF2),
                    [promptHeader, promptBox]));
            }
        }

        Render();
        _ = Task.Run(async () =>
        {
            var env = await Repository.GitEnvironment(lifetime.Token);
            DispatcherQueue.TryEnqueue(() =>
            {
                gitPath = env.Path;
                gitVersion = env.Version;
                gitLoaded = true;
                if (!dialogClosed && activeTab == "general") Render();
            });
        });

        try
        {
            await dialog.ShowAsync();
        }
        finally
        {
            dialogClosed = true;
            settingsDialogOpen = false;
            PersistAiDraft();
        }

        if (pendingRelease != null)
            await CheckUpdate(false, pendingRelease);
    }
}
