<a id="english" name="english"></a>
<p align="center">
<a href="#english"><img src="docs/brand/badges/english.svg" alt="English"></a>
<a href="#中文"><img src="docs/brand/badges/chinese.svg" alt="简体中文"></a>
<a href="https://github.com/QiushanHuang/MindDesk/releases/tag/v3.5.0"><img src="docs/brand/badges/release.svg" alt="Release v3.5.0"></a>
<a href="#installation"><img src="docs/brand/badges/platform.svg" alt="Install on Apple silicon, macOS 14 or later"></a>
<a href="LICENSE"><img src="docs/brand/badges/license.svg" alt="MIT license"></a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/brand/workspace-tour-en.png">
    <img width="100%" src="docs/brand/workspace-tour-en.gif" alt="MindDesk illustrated tour. Connect a photo to a shoot plan, write a note, check off a task and use Quick Open to return.">
  </picture>
</p>

<h1 align="center">MindDesk</h1>
<p align="center">A project canvas for Mac. Keep files, notes and the next task together so you can pick up where you left off.</p>

<p align="center">
<a href="https://github.com/QiushanHuang/MindDesk/releases/download/v3.5.0/MindDesk-v3.5.0-macOS-arm64-adhoc.dmg"><img src="docs/brand/badges/dmg.svg" alt="Download MindDesk v3.5.0 for Mac (DMG)"></a>
<a href="https://github.com/QiushanHuang/MindDesk/releases/download/v3.5.0/MindDesk-v3.5.0-macOS-arm64-adhoc.zip"><img src="docs/brand/badges/zip.svg" alt="Download the ZIP instead"></a>
<a href="https://github.com/QiushanHuang/MindDesk/releases/download/v3.5.0/SHA256SUMS.txt"><img src="docs/brand/badges/sha256.svg" alt="Download SHA-256 checksums"></a>
<a href="docs/releases/v3.5.0.md"><img src="docs/brand/badges/notes.svg" alt="Release notes"></a>
<a href="docs/user-manual.md"><img src="docs/brand/badges/guide.svg" alt="User guide"></a>
<a href="docs/brand/workspace-tour-en.png"><img src="docs/brand/badges/still.svg" alt="Still image"></a>
</p>

**New in v3.5.0** · Jump from Overview to the exact task, search as you type with ⌘K, and review a command’s working folder before you run it.

## Installation

The **DMG** and **ZIP** contain the same app for **Apple silicon and macOS 14 or later**. The interface is in English. This build uses an **ad-hoc signature** and has **no Apple notarization**.

1. Updating? Quit MindDesk and back up `~/Library/Application Support/studio.qiushan.minddesk/` first. Keep a separate backup of your original files.
2. Download the DMG. From your Downloads folder, run `shasum -a 256 MindDesk-v3.5.0-macOS-arm64-adhoc.dmg` and compare the result with the matching line in **SHA-256**. Stop if it differs.
3. Open the disk image or unzip the archive. Drag **MindDesk.app** into **Applications**. If macOS blocks opening, review the source and the warning before deciding whether to allow the app in **System Settings → Privacy & Security**. See [Apple’s guidance](https://support.apple.com/en-us/102445).

## Try a project

Planning a night shoot? Keep the location photo in Finder and put the decisions about that photo on your canvas.

1. **Create a workspace.** Press <kbd>⌘N</kbd>, name it *Night shoot* and choose **Create**. In **Resources**, add the photo and your sky map. Both stay in their original folders.
2. **Connect the pieces.** In **Canvas**, add the two resources. Press <kbd>⇧⌘N</kbd>, write *Moonrise at 21:15* and save with <kbd>⌘Return</kbd>. Use **Connect** to link the note to the photo.
3. **Set the next task.** In **Tasks**, press <kbd>⇧⌘T</kbd> to add *Pack a tripod*. The **Open Tasks** panel lets you check it off without leaving the canvas.
4. **Come back tomorrow.** Press <kbd>⌘K</kbd>, type *Night shoot* and press Return. In **Overview**, click an open task to reveal its group and highlight the row.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/workspace-overview-dark.png">
    <img src="docs/screenshots/workspace-overview.png" width="760" alt="Research project overview with a canvas map, three open tasks, a PDF to reconnect and two snippets">
  </picture>
</p>

*Overview in the app, using a fictional research project. Select **Review** to reconnect a missing PDF or copy a recent snippet directly.*

| To do this | In MindDesk |
| --- | --- |
| Switch workspace pages | <kbd>⌥⌘1</kbd> through <kbd>⌥⌘5</kbd> open Overview, Tasks, Canvas, Resources and Snippets in order. |
| Find a specific item | <kbd>⌘K</kbd> searches workspaces, resources, snippets and web cards. Filter by type, then use ↑ ↓ and Return. It does not index file contents. |
| Arrange a canvas | <kbd>⌘1</kbd> selects, <kbd>⌘2</kbd> connects and <kbd>⌘3</kbd> box-selects. Shift-click to change the selection. Drag a frame to move its contents together. |
| Change the view | <kbd>⌘+</kbd> and <kbd>⌘−</kbd> zoom. <kbd>⌘0</kbd> returns to your baseline. **Fit Selection** frames just the selected cards. |

<details>
<summary><strong>See the canvas and task board</strong></summary>

Here the reading notes lead to an experiment plan. Each frame keeps a set of related cards together.

![Two frames on the canvas connect reading notes to the next experiment](docs/screenshots/canvas-compact.png)

Tasks can have a due date, a group and a linked resource. Due dates follow your local calendar. Undo can restore a deleted group while preserving later task edits.

![Task board with open and completed work for the experiment](docs/screenshots/tasks.png)

</details>

## Your files and privacy

**The core workspace runs locally.** MindDesk stores project records in SwiftData. Removing a resource reference leaves the Finder file in place. A Manifest can contain private paths, notes, snippets and tasks. It omits file contents, macOS permissions, paired Workweft canvases and their pairing state. Keep the full data folder for recovery.

- **Commands** run with your Mac account’s privileges. Review the command and folder first. **Open Terminal** prefills the input. **Run** submits it after confirmation.
- **Optional organizer** requires a separately installed, signed-in Codex CLI and network access. Select unlocked cards for a summary, groups, tasks or a new layout. **Inspect request** shows the text, relationships and instructions. **Generate preview** sends this context through Codex to the model service. Revisions can include your draft and feedback. MindDesk does not read the referenced files for this request. Review, edit or discard the proposal before **Apply changes**.
- **Optional Workweft bridge** exchanges local JSON files. Compare **Current** with **After Import**, resolve conflicts and export the graph separately. A matching link opens an existing paired canvas or card without changing its saved view.

<details>
<summary><strong>Build from source and report a problem</strong></summary>

Use macOS 14 or later with Xcode and a Swift 6 toolchain. The application has no third-party Swift package dependencies.

[MindDesk](Sources/MindDesk) contains the SwiftUI and AppKit interface, SwiftData models and local integrations. [MindDeskCore](Sources/MindDeskCore) holds search, layout and data validation. See [tests](Tests) and [packaging instructions](docs/user-manual.md#build-and-package).

```sh
git clone https://github.com/QiushanHuang/MindDesk.git
cd MindDesk
swift build
swift test
swift run MindDesk
```

For a reproducible report, include the app version, macOS version and the steps you took. Remove private file paths and project content from screenshots.

</details>

Maintained by [Qiushan](https://github.com/QiushanHuang) and [contributors](https://github.com/QiushanHuang/MindDesk/graphs/contributors) under the [MIT license](LICENSE).

<p align="center">
<a href="docs/screenshots/README.md"><img src="docs/brand/badges/screenshots.svg" alt="Browse app screenshots"></a>
<a href="docs/workspace-polish-2026-12-26.md"><img src="docs/brand/badges/measurements.svg" alt="Benchmarks and method (in Chinese)"></a>
<a href="CHANGELOG.md"><img src="docs/brand/badges/history.svg" alt="Changelog"></a>
<a href="https://github.com/QiushanHuang/MindDesk/issues"><img src="docs/brand/badges/issues.svg" alt="Report an issue"></a>
<a href="#english"><img src="docs/brand/badges/top.svg" alt="Back to top"></a>
</p>

---

<a id="中文" name="中文"></a>
<p align="center">
<a href="#english"><img src="docs/brand/badges/english.svg" alt="English"></a>
<a href="#中文"><img src="docs/brand/badges/chinese.svg" alt="简体中文"></a>
<a href="https://github.com/QiushanHuang/MindDesk/releases/tag/v3.5.0"><img src="docs/brand/badges/release.svg" alt="当前版本 v3.5.0"></a>
<a href="#安装与更新"><img src="docs/brand/badges/platform.svg" alt="安装要求为 macOS 14 及以上、Apple 芯片"></a>
<a href="LICENSE"><img src="docs/brand/badges/license.svg" alt="MIT 许可证"></a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/brand/workspace-tour-zh.png">
    <img width="100%" src="docs/brand/workspace-tour-zh.gif" alt="MindDesk 插画演示夜拍计划，将照片与笔记连起来，记下三脚架，勾选任务，再用快速打开找回项目。">
  </picture>
</p>

<h2 align="center">MindDesk · Mac 上的项目画布</h2>
<p align="center">把文件、笔记和下一步任务放在一起。下次打开项目，就知道从哪里接着做。</p>

<p align="center">
<a href="https://github.com/QiushanHuang/MindDesk/releases/download/v3.5.0/MindDesk-v3.5.0-macOS-arm64-adhoc.dmg"><img src="docs/brand/badges/dmg-zh.svg" alt="下载 MindDesk v3.5.0 安装包（DMG）"></a>
<a href="https://github.com/QiushanHuang/MindDesk/releases/download/v3.5.0/MindDesk-v3.5.0-macOS-arm64-adhoc.zip"><img src="docs/brand/badges/zip.svg" alt="下载 ZIP 压缩包"></a>
<a href="https://github.com/QiushanHuang/MindDesk/releases/download/v3.5.0/SHA256SUMS.txt"><img src="docs/brand/badges/sha256.svg" alt="下载 SHA-256 校验值"></a>
<a href="docs/releases/v3.5.0.md#中文更新说明"><img src="docs/brand/badges/notes-zh.svg" alt="更新说明"></a>
<a href="docs/user-manual.md#中文操作指南"><img src="docs/brand/badges/guide-zh.svg" alt="使用指南"></a>
<a href="docs/brand/workspace-tour-zh.png"><img src="docs/brand/badges/still-zh.svg" alt="静态横幅"></a>
</p>

**v3.5.0 更新** · 从概览直达某条任务，用 ⌘K 边输入边查找，运行命令前核对工作目录和完整输入。

### 安装与更新

**DMG** 和 **ZIP** 内的应用相同，适用于安装 **macOS 14 或更高版本的 Apple 芯片 Mac**。软件界面为英文。本版采用 **ad-hoc 本地签名，未经 Apple 公证**。

1. 如果是升级，请先退出 MindDesk，备份整个 `~/Library/Application Support/studio.qiushan.minddesk/` 文件夹。原始文件需要另行备份。
2. 下载 DMG，在下载目录运行 `shasum -a 256 MindDesk-v3.5.0-macOS-arm64-adhoc.dmg`，与 **SHA-256** 文件中同名条目的值核对。若不一致，请停止安装。
3. 打开 DMG 或解压 ZIP，将 **MindDesk.app** 拖入“应用程序”。若系统阻止打开，请先确认来源并阅读警告，再决定是否在“系统设置 → 隐私与安全性”中允许打开。可参阅 [Apple 的安全说明](https://support.apple.com/zh-cn/102445)。

### 试做一个夜拍计划

假设你要去山脊拍月亮。勘景照片留在 Finder 的原目录，拍摄时间、要带的器材和星图都可以围绕这张照片组织起来。

1. **创建工作区。** 按 <kbd>⌘N</kbd>，输入“夜拍计划”，点 **Create**。在 **Resources** 添加勘景照片和星图，原文件留在原处。
2. **把思路连起来。** 在 **Canvas** 放入这两份资料。按 <kbd>⇧⌘N</kbd> 写下“21:15 月升”，按 <kbd>⌘Return</kbd> 保存。用 **Connect** 把笔记连到照片。
3. **留下下一步。** 在 **Tasks** 按 <kbd>⇧⌘T</kbd>，新建“带上三脚架”。在画布里展开 **Open Tasks** 就能勾选完成。
4. **第二天接着做。** 按 <kbd>⌘K</kbd> 搜“夜拍计划”，回车打开。在 **Overview** 中点一条待办，任务页会展开对应分组并高亮这一行。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/workspace-overview-dark.png">
    <img src="docs/screenshots/workspace-overview.png" width="760" alt="研究项目概览，显示画布缩略图、三项待办、一份需要重新关联的 PDF 和两个片段">
  </picture>
</p>

*上图用虚构的研究项目展示实际界面。点 **Review** 可以重新关联失效的 PDF，也可以直接复制右侧的常用片段。*

| 想做什么 | 怎么操作 |
| --- | --- |
| 切换工作区页面 | <kbd>⌥⌘1</kbd> 到 <kbd>⌥⌘5</kbd> 依次打开概览、任务、画布、资源、片段。 |
| 找到某个条目 | <kbd>⌘K</kbd> 查找工作区、资源、片段和网页卡片。可按类型筛选，↑ ↓ 选择，回车打开。搜索范围不含文件正文。 |
| 整理画布 | <kbd>⌘1</kbd> 选择，<kbd>⌘2</kbd> 连线，<kbd>⌘3</kbd> 框选。按住 Shift 单击可增减选区，拖动分组框可一起移动框内卡片。 |
| 调整视角 | <kbd>⌘+</kbd> 与 <kbd>⌘−</kbd> 缩放，<kbd>⌘0</kbd> 回到基准比例。**Fit Selection** 让选中的卡片刚好放进视野。 |

<details>
<summary><strong>查看画布和任务看板</strong></summary>

阅读笔记通过一条连线指向实验计划。每个分组框里的卡片可以一起移动。

![画布的两个分组框将阅读笔记连到下一步实验计划](docs/screenshots/canvas-compact.png)

任务可设置截止日、选择分组并关联资料。截止日按本地日历计算。误删分组后可撤销，后来改过的任务会保留新的状态。

![任务看板分列显示实验项目的待办和已完成事项](docs/screenshots/tasks.png)

</details>

### 文件、隐私与恢复

**日常项目管理可以离线完成。** MindDesk 用 SwiftData 在本机保存项目记录。移除资源引用不会删除 Finder 原件。导出的 Manifest 可能包含私人路径、笔记、片段和任务，但不包含文件正文、macOS 访问授权或 Workweft 配对画布及配对状态。完整恢复需要保留原始数据目录。

- **命令片段**使用你的 Mac 账户权限。先核对命令和目录。**Open Terminal** 只预填输入，**Run** 会在确认后执行。
- **可选的整理助手**需要另行安装并登录 Codex CLI，使用时需要联网。选中未锁定的卡片，可以生成摘要、建议分组、提取任务或安排布局。先用 **Inspect request** 检查卡片文字、关系和指令。点 **Generate preview** 后，这些内容才会经 Codex 发给模型服务。修订时还可带上草稿和反馈。MindDesk 不会为此读取引用文件的正文。可修改或放弃预览，点 **Apply changes** 后才会写入项目。
- **可选的 Workweft 桥接**通过本地 JSON 交换画布。先对比 **Current** 和 **After Import**，解决冲突后再应用，并单独导出画布。匹配的链接可打开已配对的画布或卡片，保留原来保存的视角。

<details>
<summary><strong>从源码构建与反馈问题</strong></summary>

使用 macOS 14 或更高版本、Xcode 和 Swift 6 工具链。应用本身没有第三方 Swift 包依赖。

[MindDesk](Sources/MindDesk) 包含 SwiftUI 与 AppKit 界面、SwiftData 模型和本机集成。[MindDeskCore](Sources/MindDeskCore) 负责搜索、布局和数据校验。另见[测试](Tests)与[打包说明](docs/user-manual.md#build-and-package)。

```sh
git clone https://github.com/QiushanHuang/MindDesk.git
cd MindDesk
swift build
swift test
swift run MindDesk
```

反馈时请附上应用版本、系统版本和复现步骤。请先从截图中移除私人路径与项目内容。

</details>

由 [Qiushan](https://github.com/QiushanHuang) 和[贡献者](https://github.com/QiushanHuang/MindDesk/graphs/contributors)维护，采用 [MIT 许可证](LICENSE)。

<p align="center">
<a href="docs/screenshots/README.md#中文预览说明"><img src="docs/brand/badges/screenshots-zh.svg" alt="浏览界面截图"></a>
<a href="docs/workspace-polish-2026-12-26.md"><img src="docs/brand/badges/measurements-zh.svg" alt="性能实测与方法"></a>
<a href="CHANGELOG.md"><img src="docs/brand/badges/history-zh.svg" alt="更新记录"></a>
<a href="https://github.com/QiushanHuang/MindDesk/issues"><img src="docs/brand/badges/issues-zh.svg" alt="反馈问题"></a>
<a href="#中文"><img src="docs/brand/badges/top-zh.svg" alt="返回中文顶部"></a>
</p>
