# GitX for Windows · 开发预览

Windows 10 1809（内部版本 17763）及以上、Windows 11，当前构建目标为 x64。系统版本下限是工程配置，发布前仍需在两代桌面系统上验证。应用跟随系统语言显示简体中文或英文，Windows 11 支持 Mica 时启用，其他环境使用系统主题背景。

## 构建与调试

在 Windows x64 开发机上准备 Visual Studio 2026（WinUI 和 MSVC C++ 桌面开发工具、Windows 11 SDK）、.NET 10 SDK、[Swift for Windows](https://www.swift.org/install/windows/) 6.4.x、Git for Windows 和 PowerShell 7。确保 `dotnet`、`swiftc` 和 `git` 在 PATH 中。

从仓库根目录运行以下命令。构建脚本生成本地开发目录，并在一次性仓库中测试随程序输出的 Swift 桥接程序。

```powershell
pwsh -File ./GitX.Windows/build.ps1
& ./.build/publish/win-x64/Release/GitX.exe
```

使用 Visual Studio 时打开 `GitX.Windows.slnx`，选择 x64 和 GitX.Windows 启动项目。构建时 MSBuild 自动编译并复制 GitXBridge.exe。开发预览依赖已安装的 Swift 运行时和 Git for Windows。发布前需要处理 Swift 运行库分发、安装签名和升级验证。请勿仅复制 GitX.exe。

## 当前功能

- Ctrl+O 打开本地仓库或子目录，F5 刷新。只打开信任的仓库，提交会运行仓库配置的 Git hooks。
- 文件状态分列显示暂存和未暂存的同一路径，支持筛选、预览、按文件暂存与取消暂存。冲突文件仅预览。
- 输入提交说明后，确认列表会列出全部暂存文件，包括被筛选隐藏的文件。提交前重新检查 HEAD、分支和暂存对象。
- 最近 200 条提交可按作者、摘要和哈希筛选。选中提交查看差异，合并提交与第一父提交对比。普通文本差异最多解析 6000 行，超过 200 万字符的预览会停止加载。

## 代码和测试

`Client` 负责调用系统 Git、读取 porcelain v2、控制进程和处理结果。`App` 包含 WinUI 3 窗口及视图。桥接程序直接编译 Mac 工程里的 DiffParser、CommitGraphLayout 及其模型，文件清单见 `GitX.Bridge/sources.rsp`。每次预览或读取历史启动一次桥接程序，标准输入传 UTF-8 Git 输出，标准输出返回 JSON。Mac 应用不依赖这个进程。

在 macOS 上可单独验证 Swift 与 .NET 客户端的集成。需要 Swift 编译器、Git 和 .NET 10 SDK。

```sh
mkdir -p .build
swiftc -O @GitX.Bridge/sources.rsp -o .build/GitXBridge
dotnet run --project GitX.Windows/Tests -c Release -- .build/GitXBridge
```

## 发布前检查

- Windows 10 1809、22H2 和 Windows 11 分别验证启动、文件夹选择、窗口缩放、浅色与深色模式。确认 Windows 10 不依赖 Mica。
- 在包含中文和空格的路径验证 CRLF、重命名、空仓库首次提交、部分暂存、外部修改后刷新及大文件预览。
- 在没有开发工具的干净系统上检查 Swift 运行时、Git 缺失提示和安装升级。当前工作流只构建和测试，不创建 GitHub Release。
- 仍待实现多仓库标签、远程同步、按块暂存、变更列表、冲突编辑、工作树管理、AI、统计和自动更新等 Mac 版功能。
