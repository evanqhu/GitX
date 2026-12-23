using GitX.Client;
using Microsoft.UI.Xaml.Controls;
using Windows.ApplicationModel.DataTransfer;
using Windows.Storage.Pickers;
using WinRT.Interop;

namespace GitX.Desktop;

public sealed partial class MainWindow
{
    private Change SelectedFile => !showingHistory && Files.SelectedItem is FileItem item ? item.Value
        : throw new InvalidOperationException(T("请先选择一个文件", "Select a file in Changes"));
    private static string ListName(string list) => list switch
    {
        "" => T("默认变更", "Default"), Project.Protected => T("不提交", "Do not commit"), _ => list
    };

    private void ChangesMenu()
    {
        var menu = Menu(T("变更", "Changes"));
        Entry(menu, T("AI 生成提交说明", "AI commit message"), GenerateMessage);
        Entry(menu, T("移动到分组…", "Move to list…"), Assign);
        Entry(menu, T("切换不提交保护", "Toggle commit protection"), () =>
        {
            var change = SelectedFile;
            ActiveProject.Assign(change, ActiveProject.IsProtected(change) ? "" : Project.Protected);
            Save();
            Populate();
            return Task.CompletedTask;
        });
        Entry(menu, T("只提交当前组…", "Commit this list only…"), CommitList);
        Entry(menu, T("暂存或取消暂存代码块", "Stage or unstage hunk"), () => HunkAction(false));
        Entry(menu, T("丢弃未暂存代码块", "Discard unstaged hunk"), () => HunkAction(true));
        Entry(menu, T("回滚文件到暂存区版本", "Restore file from index"), async () =>
        {
            var c = SelectedFile;
            if (c.Staged || c.Conflict || c.Code == '?') throw new InvalidOperationException(T("请选择未暂存的已跟踪文件", "Select an unstaged tracked file"));
            if (await Ask(T("永久丢弃未暂存更改？", "Permanently discard unstaged changes?"), Note(c.Path)))
                await RunGit(() => repo!.Discard(c));
        });
        Entry(menu, T("复制文件补丁", "Copy file patch"), () => Export(false));
        Entry(menu, T("导出当前组补丁", "Export list patch"), () => Export(true));
        Entry(menu, T("在资源管理器中显示", "Show in Explorer"), () =>
        {
            var path = Path.Combine(repo!.Root, SelectedFile.Path);
            System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "explorer.exe"))
            { Arguments = "/select,\"" + path + "\"", UseShellExecute = false });
            return Task.CompletedTask;
        });
    }

    private async Task Assign()
    {
        var c = SelectedFile;
        string[] names = ["", .. ActiveProject.Lists, Project.Protected];
        var lists = Choices(c.Label, names.Select(ListName), Array.IndexOf(names, ActiveProject.GroupOf(c)));
        var name = new TextBox { Header = T("或输入新组名", "Or enter a new list name") };
        if (!await Ask(T("分配变更列表", "Assign changelist"), Form(lists, name))) return;
        ActiveProject.Assign(c, name.Text.Trim().Length > 0 ? name.Text.Trim() : names[lists.SelectedIndex]);
        Save();
        Populate();
    }

    private async Task CommitList()
    {
        var list = ActiveProject.GroupOf(SelectedFile);
        if (list == Project.Protected) throw new InvalidOperationException(ListName(list));
        var files = snapshot!.Changes.Where(c => ActiveProject.GroupOf(c) == list && !ActiveProject.IsProtected(c));
        var message = new TextBox { Header = T("提交说明", "Message"), AcceptsReturn = true,
            Text = ActiveProject.Drafts.GetValueOrDefault(list, list), MaxHeight = 120 };
        bool accepted = await Ask(ListName(list), Form(message,
            Note(T("提交以下文件的全部工作区内容，包含未暂存部分。", "Commit full working copies including unstaged edits.")),
            Note(string.Join("\n", files.Select(c => c.Path).Distinct()))), T("只提交此组", "Commit only this list"));
        ActiveProject.Drafts[list] = message.Text;
        Save();
        if (!accepted) return;
        await RunGit(async () =>
        {
            await repo!.CommitList(ActiveProject, list, message.Text, snapshot);
            ActiveProject.Drafts.Remove(list);
            Save();
        });
    }

    private async Task HunkAction(bool discard)
    {
        var change = SelectedFile;
        if (change.Staged && discard) throw new InvalidOperationException(T("请先取消暂存", "Unstage first"));
        var hunks = await repo!.Hunks(change);
        if (hunks.Length == 0) { Notice.Text = T("仅支持已修改的 UTF-8 文本", "Select a modified UTF-8 file"); return; }
        var list = Choices(change.Path, hunks.Select(h => h.Header));
        var text = Note(hunks[0].Patch);
        list.SelectionChanged += (_, _) => { if (list.SelectedIndex >= 0) text.Text = hunks[list.SelectedIndex].Patch; };
        string action = discard ? T("永久丢弃此代码块", "Permanently discard hunk")
            : change.Staged ? T("取消暂存此块", "Unstage hunk") : T("暂存此块", "Stage hunk");
        if (await Ask(action, Form(list, text), action)) await RunGit(() => repo.ApplyHunk(change, hunks[list.SelectedIndex], discard));
    }

    private async Task Export(bool group)
    {
        var c = SelectedFile;
        string list = ActiveProject.GroupOf(c);
        var patch = await repo!.Patch(snapshot!.Changes.Where(f => group ? ActiveProject.GroupOf(f) == list : f.Path == c.Path));
        if (patch.Length == 0) throw new InvalidOperationException(T("没有差异", "No diff"));
        if (group)
        {
            var picker = new FileSavePicker { SuggestedFileName = "GitX" };
            picker.FileTypeChoices.Add("Unified patch", new List<string> { ".patch" });
            InitializeWithWindow.Initialize(picker, WindowNative.GetWindowHandle(this));
            if (await picker.PickSaveFileAsync() is { } file) await File.WriteAllTextAsync(file.Path, patch);
        }
        else
        {
            var data = new DataPackage();
            data.SetText(patch);
            Clipboard.SetContent(data);
            Notice.Text = T("已复制补丁", "Patch copied");
        }
    }
}
