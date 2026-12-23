# GitX

<p align="center">
  <strong>基于 SwiftUI &amp; AppKit 原生打造的轻量、现代化 macOS Git 客户端。</strong><br/>
  更快、更省内存、毛玻璃视觉质感的 Sourcetree 替代方案。
</p>

<p align="center">
  <img alt="Platform" src="https://img.shields.io/badge/platform-macOS%2015.5%2B-0A84FF?style=flat-square&logo=apple">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-5%20%7C%20SwiftUI%20%2B%20AppKit-F05138?style=flat-square&logo=swift">
  <img alt="License" src="https://img.shields.io/badge/license-MIT-22C55E?style=flat-square">
</p>

<p align="center">
  <a href="README.md">English</a> | <strong>简体中文</strong> | <a href="docs/USER_GUIDE.md">📖 完整使用手册（使用字典）</a>
</p>

<p align="center">
  <img src="docs/images/gitx-ui.jpg" alt="GitX 现代化毛玻璃 macOS 界面预览" width="100%">
</p>

---

## [v0.1.5](CHANGELOG.md#015---2026-12-23) 新功能：代码追溯与版本对比

无需切换分支，即可在 GitX 中直接追溯任意文件的演变历史、逐行作者归属、历史提交时的完整仓库文件树，并对比任意分支、提交、标签、贮藏或当前工作区。

### 1. 文件历史（File History）

**入口**（未跟踪的新文件自动隐藏）：
- 最快方式：查看任意文件 Diff 时，点击标题栏右上角的**时钟图标**；
- 右键菜单：在**文件状态**或**提交历史**中右键任意已跟踪文件 → **查看文件历史**。

**常用操作**：
- 默认开启**跟踪重命名（`--follow`）**，顶部支持按提交说明搜索与分页加载；
- 右侧一键切换**本次差异 / 完整源码 / 与当前对比**（兼容重命名前后路径对比）；
- 工具栏提供 **Blame 此版本**、复制源码、导出到本地、**恢复此版本**（二次确认，仅还原工作区不破坏暂存区）及定位提交。

<p align="center">
  <img src="docs/images/file-history.jpg" alt="GitX 文件历史检视弹窗" width="100%">
</p>

### 2. Git Blame（逐行追溯）

**入口**：在文件检视弹窗切到**逐行追溯**，或直接右键文件 / 点击 Diff 标题栏右侧的 **Blame 图标**。

**交互技巧**：
- 基于 AppKit `NSTableView` 虚拟化渲染，左侧配有**提交新旧热度色带**，连续提交块合并展示短 Hash、作者与日期，未提交修改以 `WIP` 橙色高亮；
- **单击任意代码行**：自动高亮同一提交的全部行，并在底部显示完整提交说明、作者邮箱与快捷操作；
- **逐层往前追溯**：点击底部（或右键）的**追溯前一次修改**跳到修改前的历史版本，随时用左上角**返回上一版本**逐层退回；
- **搜索定位**：顶部输入代码片段、作者名或提交说明，按回车或上下箭头快速跳转匹配行。

<p align="center">
  <img src="docs/images/git-blame.jpg" alt="GitX Git Blame 逐行追溯视图" width="100%">
</p>

### 3. 历史完整文件树（Historical File Tree）

1. 在**提交历史**中单击选中任意一条历史提交；
2. 将左下角切换胶囊切至**完整文件树**，即可浏览当时整个仓库的完整目录结构；
3. 支持搜索过滤（自动展开匹配目录）、一键展开/折叠全部以及查看文件大小；
4. 点击任意文件即可在右侧切换**源码 / 与当前对比**预览（支持二进制识别与超大文件截断提示），也可直接查看文件历史、Blame、复制、导出或恢复到此版本。

<p align="center">
  <img src="docs/images/historical-file-tree.jpg" alt="GitX 历史完整文件树浏览器" width="100%">
</p>

### 4. 分支对比与任意版本对比（Compare Revisions）

**入口**：
- 点击**提交历史**顶部栏的**对比**按钮，或在**分支贮藏**（`⌥3`）顶部点击**对比分支**；
- 在左侧分支抽屉（`⌥⌘B`）或**分支贮藏**中，右键任意本地分支、远程分支、标签或贮藏 → **版本对比**。

**使用要点**：
- 顶部两个胶囊直接显示分支/版本名称，点开支持**实时搜索切换**（覆盖本地/远程分支、标签、最近提交、贮藏与当前工作区），点击中间 **`⇄`** 一键对调方向；
- 右上角切换**直接对比（`A..B`）**与**分支增量（`A...B`）**（类似 PR 视图，只展示目标分支分叉后的自身改动，不混入主分支后续提交），并实时显示文件数、`+add / -del` 与 `↑ahead ↓behind` 提交差；
- 左侧支持**差异文件 / 差异提交**切换、关键词过滤（同时匹配重命名前旧路径）及平铺/目录树切换；右键文件或点 Diff 右上角图标可嵌套打开文件历史与 Blame。

<p align="center">
  <img src="docs/images/branch-compare.jpg" alt="GitX 分支与版本对比弹窗" width="100%">
</p>

### 5. 提交历史 `⌘` 双选内联对比 & 跨处“设为对比基准”

**快捷操作一：双提交内联对比**
1. 进入**提交历史**（`⌥2`），先**普通单击**选中第 1 条提交；
2. **按住键盘 `⌘`（Command）键**，再点击第 2 条提交；
3. 提交图谱会自动高亮这两条记录，将较早提交标记为**「基准」**、较新提交标记为**「对比」**，并在下方立即展开**内联对比面板**；
4. 面板右上支持一键**交换方向**、**在独立对比窗口展开**、**退出对比**（普通单击任意提交或再次 `⌘` 点击已选提交也可退出）。

**快捷操作二：跨位置“设为对比基准”**
- 当两个版本相隔较远，或分属不同类型（例如**标签 vs 分支**、**远期提交 vs 远程分支**）时，右键第一个目标选择**版本对比 → 设为对比基准**，再右键第二个目标选择**与基准对比**即可直达完整差异窗口。

<p align="center">
  <img src="docs/images/commit-compare.jpg" alt="GitX 双提交内联对比视图" width="100%">
</p>

---

## [v0.1.4](CHANGELOG.md#014---2026-12-23) 更新亮点

更新弹窗现在会排版显示标题、列表和链接。GitX 会在重启前关闭更新弹窗，如果应用未能退出，安装会暂停并提示重试。

**从 v0.1.2 或 v0.1.3 可以直接升级。** 为避开旧版更新器的重启问题，建议先保存工作并退出 GitX，再将安装包中的 GitX.app 拖入「应用程序」。如果使用应用内更新后旧窗口仍未关闭，请按照新版窗口的提示退出旧实例。

## [v0.1.3](CHANGELOG.md#013---2026-12-23) 新功能

### 用工作树同时处理两个分支

手头的改动可以留在原目录。要审查另一个分支或临时修复问题，可以把它检出到独立目录。

1. 按 `⌥3`，选择**工作树 → 新建工作树**。也可以右键点击分支或历史提交，以它为起点创建工作树。
2. 选择**新建分支**、**已有分支**或**游离 HEAD**，指定目标目录。勾选**创建后在 GitX 中打开**，即可在新标签页中打开工作树。
3. 在侧边栏展开主仓库，切换已打开的工作树。如果分支已在其他工作树中检出，可以从分支列表点击**前往工作树**。

右键点击关联工作树可锁定、解锁、移动或移除它。**移除工作树**会删除对应目录，默认保留本地分支。**强制移除**可能永久丢弃未提交的改动。

### 在 GitX 中解决冲突

1. 打开**文件状态**（`⌥1`），选中冲突文件。对每个文本冲突块选择**保留当前**、**采用传入**、**保留双方**（可选顺序）或**微调**。如果文件使用 `diff3` 冲突标记，还可以查看共同祖先的内容。
2. 点击**保存并标记已解决**，将结果写入文件并暂存。遇到二进制文件冲突或删除与修改冲突时，可保留可用的文件版本或删除文件。
3. 所有文件解决后，在顶部横幅中完成合并，或继续变基、拣选、回退。也可以从横幅中止当前操作。

> 变基时，**当前**指目标分支（HEAD），**传入**指 Git 正在重放的那次提交。

---

## 为什么选择 GitX？

Sourcetree 等传统 macOS Git 客户端普遍存在界面老旧、多仓库驻留时内存暴涨的问题。**GitX** 从零基于原生 SwiftUI、关键路径 AppKit 虚拟化以及系统 `git` CLI 构建，兼顾极速响应、低内存占用与现代桌面视觉体验。

### 1. 极致低内存占用（约 76–100+ MB vs. Sourcetree 1.43 GB）

在真实日常多仓库使用场景下，GitX 的内存占用通常仅在 **76 MB～100 多 MB** 左右，相比 Sourcetree 降低约 **10～18 倍**：

<table>
  <tr>
    <th align="center">GitX（原生 SwiftUI + AppKit）</th>
    <th align="center">Sourcetree</th>
  </tr>
  <tr>
    <td align="center">
      <img src="docs/images/memory-gitx.png" alt="GitX 内存占用：76 MB" width="400"><br/>
      <strong>76 MB</strong>
    </td>
    <td align="center">
      <img src="docs/images/memory-sourcetree.png" alt="Sourcetree 内存占用：1.43 GB" width="400"><br/>
      <strong>1.43 GB</strong>
    </td>
  </tr>
</table>

### 2. 更现代的 macOS 原生界面

GitX 告别拥挤陈旧的传统多栏界面与灰旧系统弹窗，采用全新的**毛玻璃设计系统（Frosted Glass）**、柔和环境光配色、浅色 / 深色 / 跟随系统三模式主题（`⇧⌘D`）、自定义仓库图标、基于 `NSVisualEffectView` 的**毛玻璃悬浮右键菜单与确认弹窗**，以及清晰的排版层次，天然融入现代 macOS 桌面审美。

### 核心能力对比：GitX vs. Sourcetree

| 对比维度 | GitX | Sourcetree |
| :--- | :--- | :--- |
| **内存占用** | **约 76–100+ MB**（实测 76 MB） | 同等场景下高达 **1.43 GB** |
| **界面与主题** | 现代毛玻璃视觉、毛玻璃悬浮菜单与弹窗、浅色/深色/系统主题、自定义仓库图标 | 传统桌面界面 |
| **变更列表与补丁** | IDEA 风格文件变更列表、防误提交保护、按组独占提交、可折叠目录树与 Unified Patch 导出 | 仅传统暂存区 |
| **多窗口与标签** | 标签固定置顶、`⌃Tab` 秒切最近项目、拖拽撕离独立窗口、跨窗口移入与双击标题栏最大化/还原 | 常规窗口标签页 |
| **Diff 渲染性能** | AppKit `NSTableView` 虚拟化大文件 Diff、行内词级高亮、大未跟踪文件快速截断预览 | 常规 Diff 视图 |
| **代码追溯与历史浏览** | 内置文件历史（`--follow` 跟踪重命名）、虚拟化 Git Blame（热度条与回溯栈）、任意提交完整文件树与单文件恢复 | 基础日志与 Blame |
| **分支与版本对比** | 统一对比弹窗（本地/远程分支、标签、提交、贮藏、工作区）、两点/三点模式、`⌘` 双选内联对比与对比基准固定 | 基础两提交对比 |
| **数据统计洞察** | 内置全局与单仓库 53 周提交热力图、连续提交天数、周趋势、贡献者与热点文件排行 | 无内置统计看板 |
| **AI 提交信息** | 内置支持 Ollama 本地模型、OpenAI、DeepSeek 及自定义兼容接口生成规范提交信息 | 无内置能力 |
| **实时自动刷新** | 原生 `FSEvents` 分类监听（工作区 vs. `.git` 元数据），自动同步外部提交并保留选区 | 基础刷新机制 |
| **应用内自动更新** | 内置 GitHub Releases 检查、SHA-256 校验与原子替换重启 | 依赖外部更新框架 |
| **Sourcetree 迁移** | 一键读取 `browser.plist` 导入已有仓库及分组结构 | — |
| **中英文双语** | 应用内实时切换简体中文 / English | 仅跟随系统 |

---

## 核心特性

- **一键迁移 Sourcetree 与高效仓库管理**：支持直接从 `~/Library/Application Support/SourceTree/browser.plist` 导入已有仓库与文件夹分组；提供批量目录扫描、URL 克隆、侧边栏拖拽分组、自定义项目图标以及 `⌘K` 全局快速切换。
- **IDEA 风格变更列表（Changelists）与补丁工作流**：
  - 支持在**变更列表**与传统**暂存区**模式间一键切换，按任务将未提交文件归类到带色标和备注的自定义分组，并独立展示**新增 / 未跟踪**文件分区。
  - 内置**不提交保护（Do Not Commit）**：保护本地配置或临时调试文件不被误提交，自动记忆保护路径并在下次修改时自动归入保护组。
  - 支持拖拽文件跨分组归类、平铺与**可折叠目录树视图**切换，以及覆盖分组标题、文件行、目录行与空白区的**毛玻璃悬浮右键菜单**。
  - **按组独占提交与草稿联动**：右键分组选择「只提交此分组...」自动独占勾选该组、自动保存/恢复并预填各分组的提交说明草稿、同步聚焦输入框。
  - 支持按组或按单文件**回滚改动**、**搁置 / 贮藏（Stash）**、**打开源文件 / 在 Finder 中显示**，以及生成完整 **Unified Patch**（导出 `.patch` 文件或一键复制到剪贴板，同时兼容已跟踪与未跟踪文件）。
- **浏览器级多标签与多窗口工作流**：顶部活跃标签栏支持固定置顶、`⌃Tab` 秒切最近仓库、`⇧⌘[` / `⇧⌘]` 切换相邻标签，支持将标签直接**拖拽撕离为新窗口**或**跨窗口拖拽移入**（带目标窗口高亮提示），并支持**双击侧边栏顶部或标签栏空白区**在工作区最大化与原尺寸间平滑切换。
- **可视化提交图谱与完整 Git 工作流**：
  - 拓扑多分支提交图谱，内置实时置顶的**工作区未提交改动（WIP）**行。
  - 可折叠的分支 / 贮藏 / 标签 / 工作树侧边栏（`⌥⌘B`）。
  - 支持文件级与 **Hunk 代码块级** 暂存、取消暂存与丢弃改动，提供行内词级高亮。
  - 基于 AppKit `NSTableView` 虚拟化的 Diff 渲染器，大文件滚动流畅；超大未跟踪文件自动快速截断预览。
  - **代码追溯与历史文件树**：内置统一毛玻璃文件检视弹窗（支持 `--follow` 文件历史、带热度色带与前溯导航栈的虚拟化 Git Blame），以及提交详情内的**完整文件树浏览器**与单文件源码预览、对比、导出和恢复。
  - **分支与任意版本对比**：支持在统一毛玻璃弹窗中对比任意分支、远程分支、标签、提交、贮藏或当前工作区（可切换 `A..B` / `A...B` 模式并带搜索过滤器），也支持在提交历史中按住 `⌘` 双选提交进行**内联对比**或使用**设为对比基准**跨菜单对比。
  - 支持 Amend、Cherry-pick、Revert、Reset、Merge、Pull（可选 Rebase）、Push（可选推送标签 / Force-with-lease）、Fetch（自动 prune）以及一键 **Fetch All**（`⇧⌘F`）。
- **智能实时刷新（`FSEvents`）**：基于 macOS 原生 `FSEvents` 区分工作区文件变更与 `.git` 元数据变动，自动过滤 `.lock`、`objects/` 等瞬态噪声；在终端或 IDE 完成外部提交后自动同步并保留当前选中的提交记录。
- **零依赖应用内自动更新**：直连 GitHub Releases 检查最新版本（支持启动自动检查、菜单栏/设置页手动检查与跳过指定版本），在毛玻璃更新弹窗中展示更新日志与下载进度，自动完成 **SHA-256 完整性校验**、隔离属性清理与原子替换重启（非可写安装路径时自动安全降级为打开 `.dmg`）。
- **数据统计与提交热力图**：全局总览与单仓库统计看板，内置单 `Canvas` 绘制的 53 周贡献热力图、当前/最长连续提交天数、近 12 周提交趋势、贡献者分布及高频变更热点文件排行。
- **内置 AI 提交信息助手**：可选接入 **Ollama（本地）**、**OpenAI**、**DeepSeek** 或任意兼容 OpenAI 格式的自定义接口，根据当前已勾选变更列表文件或已暂存 Diff 一键生成规范的 Conventional Commits 提交信息。
- **100% 兼容系统原生 `git`**：采用非沙盒架构直接调用系统 `git` CLI，无缝沿用你本机的 SSH 密钥/代理、GPG 签名、`~/.gitconfig`、Git Hooks 与 Git LFS 配置。
- **中英文双语实时切换**：在设置窗口（`⌘,`）中一键切换简体中文 / English，即切即生效并自动持久化。

---

## 常用快捷键

| 快捷键 | 功能 |
| :--- | :--- |
| `⌘K` | 快速切换仓库 |
| `⌃Tab` | 切换上一个最近访问的仓库 |
| `⇧⌘[` / `⇧⌘]` | 上一个 / 下一个活跃标签 |
| `⇧⌘W` | 关闭当前仓库标签 |
| `⌘1` / `⌘2` | 全局总览 / 数据统计 |
| `⌥1` / `⌥2` / `⌥3` / `⌥4` | 文件状态 / 提交历史 / 分支贮藏 / 仓库统计 |
| `⌘ + 点击提交` | 在提交历史中双选任意两条提交进行内联对比 |
| `⌘C` | 在 Diff、历史源码或 Blame 视图中复制选中代码行 |
| `Esc` | 关闭文件历史、Blame 或版本对比弹窗 |
| `⌘\` | 显示 / 隐藏侧边栏 |
| `⌥⌘B` | 显示 / 隐藏分支栏 |
| `⇧⌘D` | 切换深色 / 浅色模式 |
| `⌘N` | 新建窗口 |
| `⇧⌘O` | 添加本地仓库 |
| `⇧⌘N` | 从 URL 克隆仓库 |
| `⌘R` | 刷新所有仓库状态 |
| `⇧⌘F` | 一键全部 Fetch |
| `⌘,` | 打开设置 |

---

## 运行环境与安装

### 环境要求

- **macOS 15.5** 及以上版本
- 系统已安装 `git`（随 Xcode Command Line Tools 自动提供）
- **Xcode 16+**（仅在从源码编译时需要）

### 方式一：下载安装包（推荐）

1. 前往 [GitHub Releases](https://github.com/zcnovice/GitX/releases) 下载最新版本的 `GitX-v*.dmg`。
2. 打开 `.dmg`，将 **GitX.app** 拖入 `/Applications`（应用程序）目录。
3. 由于开源安装包可能未经过苹果开发者账号公证（Notarization），首次打开若系统提示“无法验证开发者”或“应用已损坏”，在终端执行以下命令解除隔离属性即可正常打开：

```bash
xattr -cr /Applications/GitX.app
```

4. 安装到 `/Applications` 后，后续新版本可直接在应用内通过 **GitX → 检查更新...** 或 **设置 → 软件更新** 一键检查、校验（SHA-256）并自动更新重启。

### 方式二：从源码编译运行

```bash
git clone https://github.com/zcnovice/GitX.git
cd GitX
open GitX/GitX.xcodeproj
```

在 Xcode 中选择 **GitX** Scheme，按 `⌘R` 编译并运行。

也可以通过命令行运行单元与集成测试：

```bash
xcodebuild test -project GitX/GitX.xcodeproj -scheme GitX -destination 'platform=macOS' -only-testing:GitXTests
```

> **关于 App Sandbox**：GitX 有意关闭了 App Sandbox，以便直接调用系统 `git`、读取 `~/.ssh` 与 `~/.gitconfig` 并完整执行仓库 Git Hooks。

---

## 目录结构

```text
GitX/
├── GitX/
│   ├── Assets.xcassets/       # 应用图标 AppIcon 与强调色
│   ├── DesignSystem/          # Theme、GlassContextMenu（毛玻璃悬浮菜单）、GlassConfirmSheet（确认弹窗）
│   ├── Models/                # AppSettings、ChangeList、ContributionStats、GitBranch、GitCommit、GitCompare、GitDiff、
│   │                          # GitConflict、GitFileChange、GitFileInspection、GitWorktree、Repository
│   ├── Services/              # GitRunner、GitService、AppUpdateService、DiffParser、CommitGraphLayout、
│   │                          # DirectoryWatcher、StatsService、AICommitService、SourcetreeImporter、
│   │                          # RepoStorePersistence、RepoIconCache、Localization
│   ├── State/                 # AppStore、WindowSession、RepositoryWorkspaceModel
│   ├── Views/
│   │   ├── Dashboard/         # GlobalDashboardView（全局总览）
│   │   ├── Settings/          # SettingsView（设置窗口与软件更新卡片）
│   │   ├── Sheets/            # 版本对比、文件检视（历史/Blame）、工作树管理、变更列表、自动更新、克隆、扫描、快速切换、Sourcetree 导入等弹窗
│   │   ├── Sidebar/           # SidebarView（分组侧边栏与新版本徽标）
│   │   ├── Stats/             # ContributionHeatmapView、StatsDashboardView（统计与热力图）
│   │   ├── Workspace/         # 活跃标签栏、分支贮藏、文件状态/变更列表、Diff、Blame、历史源码预览、冲突解决、提交历史、分支抽屉与工作区主视图
│   │   ├── MainView.swift
│   │   └── WindowTitlebarInteraction.swift
│   ├── ContentView.swift
│   ├── GitX.entitlements
│   └── GitXApp.swift
├── GitXTests/                 # 单元与端到端集成测试
├── GitXUITests/               # UI 测试
└── GitX.xcodeproj
```

---

## 更新日志与参与贡献

- [完整中文使用手册（docs/USER_GUIDE.md）](docs/USER_GUIDE.md) — 图文版使用字典，覆盖 `v0.1.0`～`v0.1.5` 全部功能、开发版本与快捷键。
- [更新日志 (CHANGELOG.md)](CHANGELOG.md) — 查看版本演进与最新特性。
- [贡献指南 (CONTRIBUTING.md)](CONTRIBUTING.md) — 了解构建步骤、提交规范与 PR 检查清单。

## 开源协议

本项目基于 **MIT License** 开源，版权所有 © 2026 zcnovice。完整条款请参阅 [LICENSE](LICENSE)。
