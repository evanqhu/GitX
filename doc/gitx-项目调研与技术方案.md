# GitX (macOS Git 客户端) 项目调研与技术方案

本文档整理了基于 macOS 原生技术栈自研 Git 管理软件（对标并优化 Sourcetree）的功能调研、技术选型、分发策略及 Xcode 基础环境配置步骤。

---

## 一、 Sourcetree (macOS) 现有功能拆解

Sourcetree 采用“仓库浏览器 + 多标签仓库主窗口”的双窗口架构，核心能力覆盖以下三大模块：

### 1. 仓库管理与工作台导航

* **本地与远程视图切换**：管理本地已添加的仓库，支持绑定 GitHub、GitLab、Bitbucket 等账号直接浏览和一键克隆。
* **仓库组织与状态监控**：支持文件夹分组、按名称实时过滤；列表项展示当前分支、变更/待同步数量徽标，并自动检测失效路径（提示“仓库已被移动或已删除”）。
* **仓库创建入口**：支持从 URL 克隆、添加已有本地仓库、初始化全新本地仓库。
* **多标签页（Tabs）切换**：主窗口支持同时打开多个仓库，类似浏览器标签页快速切换。
* **快捷外部联动**：顶部工具栏内置“在 Finder 中显示”、“打开终端”、“显示远程服务器”等高频入口。

### 2. 工作区、提交与 Diff 审阅

* **文件状态与暂存（File Status）**：区分已暂存与未暂存文件，支持按路径排序、切换平铺/树状目录视图，以及按修改/未跟踪/冲突状态过滤。
* **精细化代码块操作**：支持整文件暂存/丢弃，也支持在 Diff 视图中按**代码块（Hunk）或**选中行进行暂存、取消暂存或回滚区块。
* **提交（Commit）辅助**：支持修补上次提交（Amend）、提交后立即推送、复用历史提交信息、自定义提交模板及 GPG 签名。
* **可视化提交历史（History）**：绘制多分支拓扑图谱（Graph），支持筛选分支、显隐远程分支、切换时间序/层级拓扑序、紧凑视图及快速跳转。
* **多维度搜索（Search）**：支持按提交说明、作者、Commit Hash、文件路径或代码改动内容检索历史，支持单文件历史（Log Selected）与逐行追溯（Blame）。

### 3. 分支流、远程同步与高级 Git 能力

* **常规同步与分支操作**：拉取（Pull，可选 Rebase）、推送（Push，可选推送标签/强推）、抓取（Fetch）、新建/切换/合并（Merge）；右键历史支持 Rebase、交互式变基（Interactive Rebase）、Cherry-pick、Revert 和 Reset。
* **贮藏与标签管理**：侧边栏独立管理 Stash（保存、应用、弹出、预览 Diff）以及 Tag 的创建与推送。
* **子模块与子树**：支持 Submodules 和 Subtrees 的添加、更新与管理。
* **工程化进阶功能**：
  * **Git Flow 向导**：内置标准化分支工作流（Feature / Release / Hotfix）。
  * **Git LFS 集成**：大文件跟踪规则初始化与配置。
  * **补丁（Patch）**：生成与应用 `.patch` 文件。
  * **冲突解决与外部工具**：支持标记已解决、采用己方/对方版本，可对接外部 Diff/Merge 工具（如 Beyond Compare、Kaleidoscope、VS Code）。
  * **自定义操作（Custom Actions）**：绑定自定义 Shell 脚本扩展菜单。
  * **细粒度设置**：区分全局配置与单仓库配置（Remote、局部用户名邮箱、`.gitignore` 编辑等）。

---

## 二、 自研替代品（GitX）的核心优化方向

针对 Sourcetree 界面老旧、缺少数据分析等痛点，自研工具可重点补齐以下能力：

1. **数据统计与项目洞察**：
   * 类似 GitHub 的提交热力图（Contribution Heatmap）。
   * 按时间/作者统计的代码增删行数趋势图、贡献者分布条。
   * 高频修改文件（热点文件）排行，以及跨仓库的全局工作量汇总看板。
2. **多仓库批量运维**：
   * 一键全局 Fetch、批量清理已失效/已删除的仓库记录。
   * 快速筛选所有“有未提交改动”或“有未推送提交”的活跃项目。
3. **现代化交互与 AI 辅助**：
   * 重构拥挤的多栏与标签布局，采用现代 macOS 原生视觉风格（毛玻璃材质、暗黑模式）。
   * 将高频操作（如 Squash、Amend、清理已合并分支）前置，减少深层右键菜单。
   * 接入 LLM 自动读取 Diff，一键生成规范的 Conventional Commits 提交信息和变更日志。

---

## 三、 技术架构与可行性分析

采用 **macOS 原生方案（SwiftUI + AppKit 局部兜底 + `git` CLI）** 是开发 Mac 专属 Git 客户端的最优解，在启动速度、内存占用和系统级交互质感上均优于 Electron/Web 方案。

### 1. Git 底层引擎选型：`git CLI` vs `libgit2`

| 对比维度 | 调用系统 `git` CLI (`Process`) | 集成 `libgit2` (C 库桥接) |
| :--- | :--- | :--- |
| **功能完整度** | **100% 原生兼容**：完美支持 SSH 配置、GPG 签名、Git Hooks、LFS、Sparse Checkout、代理设置 | 偏核心子集：不自动跑 Hooks，对 LFS、部分 SSH 代理和新特性支持滞后 |
| **开发效率** | **极高**：配合 `--porcelain=v2`、`-z` 和自定义 `--format` 解析，快速跑通 MVP | 较低：C 指针内存管理与 Swift 桥接繁琐，复杂 Merge/Rebase 边界情况多 |
| **运行性能** | Apple Silicon 上进程启动开销极小（毫秒级），常规操作与 `git log --numstat` 统计完全够用 | **进程内直接读写**，零进程开销，适合十万级提交的极端大仓库 |
| **维护成本** | 低，随用户本机 Git 自动升级 | 需自行编译维护 Universal Binary (arm64 + x86_64) 静态库 |

* **落地建议**：第一版直接采用 **纯 `git CLI`** 起步，封装异步 `GitRunner`（Swift Concurrency + `Process`），并做好命令取消与并发限流。后续若遇到超大仓库性能瓶颈，再将只读查询链路局部替换为 `libgit2`（混合架构）。

### 2. UI 层架构：SwiftUI 为主 + AppKit 兜底

* **纯 SwiftUI 模块**：仓库列表、侧边栏、顶部工具栏、多标签管理、提交面板，以及**统计界面**（直接使用苹果官方 **`Swift Charts`** 绘制热力图与趋势柱状图）。
* **AppKit 兜底的重型组件**：
  * **分支拓扑历史图（Commit Graph）**：使用 `NSViewRepresentable` 包装 `NSTableView`（利用强虚拟化复用保证万级提交滚动流畅），分支连线用 CoreGraphics / `Canvas` 绘制。
  * **代码 Diff 视图**：面对大文件变更、行内高亮（Word-level diff）及按行选中暂存，桥接 `NSTextView` 或轻量原生文本渲染组件。
* **文件变动监听**：使用 macOS 原生 `FSEvents` 监听打开的仓库目录（过滤 `.git/index.lock` 等瞬态事件并做防抖），实现工作区状态自动刷新。

---

## 四、 App Sandbox 与开源分发策略

**App Sandbox（应用沙盒）** 是上架 Mac App Store 的强制限制，开启后会阻止应用自由调用本机 `/usr/bin/git`、读取 `~/.ssh` 私钥、全局 `~/.gitconfig` 以及执行 Git Hooks。

走 **“非沙盒 + 自用 + GitHub 开源”** 路线是最省心的方案：

* **开发与自用**：完全免费、零阻碍。关闭 App Sandbox 后即可自由访问磁盘与系统 `git`，无需购买苹果开发者账号。
* **GitHub 开源分发**：
  * **仅开源源码**：完全免费，用户 `git clone` 后自行用 Xcode 编译运行。
  * **发布 `.dmg` 安装包（无开发者账号）**：可正常打包上传 GitHub Releases。因未经苹果签名与公证（Notarization），其他用户首次打开时系统会拦截提示“应用已损坏”或“无法验证开发者”。在项目 README 中附上解除隔离命令即可：

    ```bash
    xattr -cr /Applications/GitX.app
    ```
  * **发布 `.dmg` 安装包（有 \$99/年 开发者账号）**：进行 Developer ID 签名与 Apple 公证后，用户下载即可直接双击无弹窗运行。

---

## 五、 Xcode 关闭 App Sandbox 操作步骤

在 Xcode（如 Xcode 16.0）新建 macOS 项目后，按以下步骤关闭沙盒限制：

1. **打开项目根设置**：点击左侧 Project Navigator 最顶部的蓝色 **GitX** 图标。
2. **移除 App Sandbox 能力**：
   * 在中间区域的 **TARGETS** 列表中选中 **GitX**。
   * 切换到顶部的 **Signing & Capabilities** 标签页，并确认下方子标签选中 **All**。
   * 找到 **App Sandbox** 卡片，点击其右上角的删除图标（垃圾桶或 `×`）将其移除（若存在 **Hardened Runtime** 可暂保留）。
3. **核对 Entitlements 文件**：
   * 打开左侧的 `GitX.entitlements`，确认内容为空（`0 items`）或不再包含 `App Sandbox` 条目（右侧 Target Membership 显示 `No Targets` 属正常现象）。
4. **Build Settings 双保险确认**：
   * 切回蓝色 **GitX** 项目设置 -> **TARGETS** 选 **GitX** -> 切换到 **Build Settings** -> 选中 **All**。
   * 右上角搜索 `App Sandbox`（对应 `ENABLE_APP_SANDBOX`），确认 **Enable App Sandbox** 为 **No**（若为 Yes 则手动改为 No）。
5. **运行验证**：按 `Command + R` 编译运行，确认窗口正常弹出且无签名/权限报错，即表示环境配置完成。