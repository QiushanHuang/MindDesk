# MindDesk user guide
<a id="english-guide"></a>

[English](#english-guide) · [简体中文](#中文操作指南) · [Download v3.5.0](https://github.com/QiushanHuang/MindDesk/releases/tag/v3.5.0)

This guide covers [MindDesk v3.5.0](https://github.com/QiushanHuang/MindDesk/blob/v3.5.0/docs/releases/v3.5.0.md). The app interface is in English. For a visual walkthrough, see the [screenshots](https://github.com/QiushanHuang/MindDesk/tree/v3.5.0/docs/screenshots).

## Install and update

The DMG and ZIP are for Apple silicon Macs running macOS 14 or later. The app is ad-hoc signed and has no Apple notarization. Download one package and `SHA256SUMS.txt` from the v3.5.0 release. In the download folder, run `shasum -a 256 MindDesk-v3.5.0-macOS-arm64-adhoc.dmg` (replace `.dmg` with `.zip` for the archive). Check the matching filename and digest. Stop if they differ.

Quit any older copy. Back up the whole `~/Library/Application Support/studio.qiushan.minddesk/` directory with the app closed, and keep your original files separately. Open the DMG or extract the ZIP and move MindDesk.app into Applications. If macOS cannot verify the developer, follow [Apple’s guidance](https://support.apple.com/en-us/102445) before deciding whether to open it. Do not override a malware or damage warning.

## Make your first project

1. Click the sidebar **+** or press **⌘N**. Enter a name and choose **Create**. Cancel leaves no empty workspace.
2. Open Resources. Add a file or folder you already use. MindDesk keeps a reference to the original.
3. Open Canvas. Add a resource, note, web card, snippet or workspace reference. **Open Tasks** displays a task panel alongside the cards.
4. Place related cards together. Use a frame to label a topic and connections to explain relationships.
5. Open Tasks and record the next action. Add a due date or related resource when useful.

Home lists recent projects, pinned resources and recent snippets. Use **⌥⌘1** through **⌥⌘5** for Overview, Tasks, Canvas, Resources and Snippets in that order. These shortcuts are separate from the canvas tools.

Overview shows a small map when a single ordinary canvas fits the preview limits. Click a task to reveal its group and scroll to the highlighted row. Choose **Review** to check a resource that needs attention. A snippet opens in the inspector, where you can copy or edit it.

## Work on the canvas

- Click a card to select it. Shift-click toggles additional cards. Drag a card to move it or use its corner to resize. Locked cards remain readable. Use **⌘1**, **⌘2** and **⌘3** for Select, Connect and Box Select.
- Pan from empty space. Use **⌘+**, **⌘−** or **⌘0** to zoom in, zoom out or reset to your baseline. **Fit All** and **Fit Selection** frame the whole project or selected cards.
- Add frames to group material. Dragging a frame carries its nested frames and cards.
- Use alignment controls for selected cards. Auto Arrange lays out whole groups while retaining their internal positions. A group containing a locked item stays in place.
- Create connections between cards, edit their labels and direction, and adjust their route controls.
- Use Undo for supported edits, including automatic arrangement and applying an organizer result.

A manually bent connection may need a route adjustment after the organizer moves its cards into new groups.

## Capture a quick note

Press **⇧⌘N** on the canvas, enter text, then choose **Save to canvas** or press **⌘Return**. Leave the title blank to use the first line. Cancelling a nonempty draft asks before discarding it.

Quick note uses a bordered editor and flexible sheet height, leaving room for error messages without squeezing the writing area.

## Generate an organizing preview

Install the [Codex CLI](https://developers.openai.com/codex/cli) and sign in using your own account. The current integration looks in ~/.npm-global/bin, /opt/homebrew/bin and /usr/local/bin. For npm installations, Node must also be available; standard Homebrew and /usr/local installations are supported.

1. Select one or more unlocked, non-frame cards.
2. Click **Organize selected** and expand the card count to inspect the targets, references and links.
3. Choose Summarize, Suggest groups, Extract tasks or Arrange canvas. Choose Selection + groups or Selection + neighbors and add optional instructions.
4. Use Inspect request to see the editable targets, reference-only cards, relationships and instructions. Save workflow… stores a reusable local preset; Manage… supports draft editing with Save/Cancel.
5. Click **Generate preview**. Cancelling or failing to generate a replacement keeps your edited draft. **Previous preview** restores one prior result while the sheet is open.
6. Edit the summary, group names or task details. Enter feedback and choose Revise preview if needed; Inspect request includes the edited previous draft and feedback. Apply only after reviewing the result.

A summary creates a new note. Group suggestions move selected cards into new named frames beside existing content; cards omitted from the suggestion stay in place. Task extraction creates workspace tasks with references to their source cards. Existing file contents and original card text stay unchanged.

The included card titles, notes, relationships, instructions and optional previous preview are sent through Codex to its model service. Reference-only cards cannot be modified; file contents are not read. This requires network access and uses your Codex account's model availability and usage allowance. No proposal is applied until you confirm it. If source cards, reference context or included relationships change while a preview is open, create a fresh preview. If you change the action, scope or instructions, the old preview cannot be applied to the new settings. **Generate again** sends the base request. **Revise preview** includes your edited draft and feedback.

## Tasks, resources and snippets

Use task groups to separate areas of work, set due dates and move tasks between open and completed states. Link a resource when the task needs a document or folder. A new task is created when you save; Cancel leaves no task.

Press **⇧⌘T** on the task board to create a task. Today’s tasks become overdue at the next local midnight. The due-soon badge covers today and tomorrow. Drag tasks or choose **Move to Group**. Deleting a group moves its tasks to the fallback group. **⌘Z** restores eligible tasks and leaves later edits intact.

The task layout adapts to panel size. Narrow, taller panels can stack open and completed tasks, while short panels keep them side by side. Drag the divider to adjust their widths; reversing at a limit responds immediately. Task titles and details appear on separate lines.

Global Library holds reusable resource references. A resource can appear in several workspaces. Open it in its usual app, reveal it in Finder, or copy its path. Removing the reference does not delete the file. If a source is moved or access expires, reconnect it or grant access again.

Use **Resources used by** to find references from workspace libraries, canvas cards, linked tasks and command folders. Narrow resource lists put paths, status and workspace links below the name. The same actions remain available, and workspace links still open the corresponding project.

If Finder opens a resource but MindDesk cannot save its metadata, the file has already opened. MindDesk keeps the previously saved path and access information. Finish any pending edits, check storage access and retry. A failed reconnect also leaves the previous reference intact.

Snippets store prompts, commands and reusable text. Create, search, edit or copy a snippet, or place it on the canvas. Saving a command does not execute it.

Use **Prompt** for reusable text and **Command** for shell input. Both **Run** and **Open Terminal** show the folder, command and exact Terminal input for review. Run submits the command. Open Terminal only prefills it. The directory guard covers all lines in zsh and bash. If a working folder is missing, explicitly reconnect or replace it before continuing.

## Exchange a Workweft canvas

Select a workspace and choose **Workbench → Workweft Canvas Bridge…**. Choose or paste a local bridge JSON package, inspect the proposed cards and links, resolve every conflict, and apply only when ready. Linked Workweft titles and descriptions are read-only; positions, groups and local notes can be edited in the paired canvas. Export JSON to return the graph to Workweft.

Compare **Current** and **After Import** without changing the viewport. Oversized edits remain in the editor until corrected or cancelled. Undo Last Import is available only in the bridge window and only while the imported canvas is unchanged. The bridge is an explicit file exchange; it does not synchronize the resource, snippet or task libraries.

The packaged app can open a `minddesk://workweft` link to an existing pairing. The pair, project and workspace must identify one canvas. A requested card must also match. A missing or ambiguous target leaves the current canvas alone. Finding a card temporarily centers it while preserving the saved viewport. Your next manual pan, zoom or fit saves a new view. Finish any active review or transfer before reopening a link.

## Find something quickly

Press **⌘K** and type part of a title, path, URL or related text. Navigate with ↑ and ↓, press Return to open, or Esc to close. Use the type filters to limit results to workspaces, resources, snippets or web cards. Press **⌘,** to open Settings.

Resource and snippet list searches retain their existing fields and ordering. List searches filter matches before sorting and skip snippet text outside the selected workspace scope. Panel, snippet-expansion and feedback animations follow macOS Reduce Motion in System Settings → Accessibility → Display.

## Export, transfer and backup

Use Manifest JSON export/import to move MindDesk records. An export may contain titles, paths, notes, snippets, tasks and canvas text. Inspect it before sharing. The Global Library Only option leaves out workspace-owned records.

A Manifest transfers app records, not original file contents or macOS access permissions. Workweft paired canvases and their pairing state cannot be included. The app warns before exporting a workspace map without them. Export their graphs through the bridge and retain a raw database backup to preserve pairing. On another Mac, copy source files separately and reconnect them as needed. A raw database backup is for recovery, not Manifest import.

The default store is ~/Library/Application Support/studio.qiushan.minddesk/Stores/MindDesk.store. Keep ordinary system backups. Reset All Settings resets preferences without removing your workspaces or project records.

## Troubleshooting

| Symptom | What to do |
| --- | --- |
| Preview reports status 127 | Check that Codex CLI and its runtime are installed in the supported locations above. Quit and reopen MindDesk after changing the installation. |
| Preview fails for another reason | Check Codex sign-in, network and account access. Retry with fewer cards if it times out. The failed preview does not change cards. |
| A file no longer opens | Check that the file still exists, reconnect the reference and grant macOS file access if requested. |
| Canvas is preparing or unavailable | Wait for preparation; use Try Again if offered. Other workspace pages remain available. |
| An import is rejected | Use a supported MindDesk Manifest JSON file, not a raw database backup. Follow the displayed format or size error. |
| The data store cannot open | Keep the existing store and backups; use the recovery information shown by the app when reporting the problem. |

Report issues at https://github.com/QiushanHuang/MindDesk/issues with your app version, macOS version and reproduction steps. Remove sensitive project details from screenshots.

## Build and package

With Xcode 16 or a compatible Swift 6 toolchain on macOS:

```sh
swift build
swift test
swift run MindDesk
```

For a release, commit the intended source and documentation first, then run:

```sh
RELEASE_PLATFORM_SUFFIX=macOS-arm64 ./script/package_release.sh --mode adhoc --allow-adhoc
```

Use the suffix matching the machine architecture; this command does not cross-compile. The script creates a DMG, ZIP, installation instructions and integrity/provenance files under dist/release. Apple notarization is a separate optional release mode and requires your own signing credentials.

---

## 中文操作指南

[English](#english-guide) · [返回项目首页](https://github.com/QiushanHuang/MindDesk#中文) · [下载 v3.5.0](https://github.com/QiushanHuang/MindDesk/releases/tag/v3.5.0)

本指南适用于 [MindDesk v3.5.0](https://github.com/QiushanHuang/MindDesk/blob/v3.5.0/docs/releases/v3.5.0.md#中文更新说明)。软件界面为英文，操作时可对照[界面截图](https://github.com/QiushanHuang/MindDesk/tree/v3.5.0/docs/screenshots#中文预览说明)。

### 安装与更新

DMG 和 ZIP 适用于 macOS 14 或更高版本的 Apple 芯片 Mac。应用采用 ad-hoc 签名，未经 Apple 公证。在 v3.5.0 发布页下载其中一个安装包和 `SHA256SUMS.txt`。在下载目录运行 `shasum -a 256 MindDesk-v3.5.0-macOS-arm64-adhoc.dmg`，如下载 ZIP 则将扩展名改为 `.zip`。与校验文件中的同名条目核对，若不一致请停止安装。

退出旧版，备份整个 `~/Library/Application Support/studio.qiushan.minddesk/` 文件夹，另行保存原文件。打开 DMG 或解压 ZIP，将 MindDesk.app 拖入“应用程序”。如果系统无法验证开发者，请先阅读 [Apple 的安全说明](https://support.apple.com/zh-cn/102445)，再决定是否打开。若系统提示恶意软件或文件已损坏，请停止安装。

### 建立第一个项目

1. 点击侧栏 **+** 或按 **⌘N**。填好名称后点击 **Create**。取消不会留下空工作区。
2. 打开 Resources，加入已有文件或文件夹。原文件保留在原位置。
3. 在 Canvas 加入资源、笔记、网页、片段或工作区引用。点击 **Open Tasks** 打开旁边的任务面板。
4. 把相关卡片放在一起，用分组框标注主题，用连线表示关系。
5. 在 Tasks 写下下一步，需要时设置截止日期、关联资源。

Home 集中显示最近工作区、固定资源和最近片段。按 **⌥⌘1** 到 **⌥⌘5**，依次切到 Overview、Tasks、Canvas、Resources 和 Snippets。

在 Overview 点击任务，能切到相应分组并滚动到高亮行。点击问题资源旁的 **Review** 检查和重新关联文件。点击片段可在检查器里复制或编辑。普通画布满足预览条件时，概览还会显示布局缩略图。

### 操作画布

- 单击选择卡片，按住 Shift 单击增减选中项。拖动卡片或角上的手柄来移动和调整大小。锁定卡片仍可查看。按 **⌘1、⌘2、⌘3** 分别切换选择、连线和框选。
- 从空白处平移画布。按 **⌘+、⌘−、⌘0** 放大、缩小或恢复基准缩放。用 **Fit All** 查看全图，用 **Fit Selection** 聚焦选中卡片。
- 用框整理一组内容。拖动外层框时，嵌套框和关联卡片随之移动。
- 对齐控件用于整理选中卡片；Auto Arrange 会按整组排列，保留组内相对位置。包含锁定卡片的整组会留在原位。
- 可创建连线、修改标签与方向，并调整路径控制点。
- 支持的编辑可用 Undo 撤销，包括自动排列和应用整理助手结果。

整理助手将卡片移入新分组后，手动弯曲过的连线可能需要重新调整路径。

### 快速记一条笔记

在画布上按 **⇧⌘N**，写入或粘贴内容，再点击 **Save to canvas** 或按 **⌘Return**。标题可以不填，应用会采用第一行。取消有内容的草稿时，会先确认是否放弃。

编辑区带有清晰边界，并采用弹性窗口高度，为错误信息留出空间，避免挤压正文输入区。

### 使用整理助手

先安装并登录 [Codex CLI](https://developers.openai.com/codex/cli)，使用自己的账号。当前集成会在 ~/.npm-global/bin、/opt/homebrew/bin 和 /usr/local/bin 查找 Codex；通过 npm 安装时还需要 Node，支持常见 Homebrew 和 /usr/local 安装位置。

1. 选择一张或多张未锁定的普通卡片，不要只选分组框。
2. 点击 **Organize selected**，展开卡片计数行，核对可修改卡片、只读参考和连线。
3. 选择 Summarize（摘要）、Suggest groups（分组建议）、Extract tasks（提取任务）或 Arrange canvas（整理画布）。
4. 选择上下文范围并填写自定义指令；Inspect request 可查看完整输入。Save workflow… 保存工作流，Manage… 支持编辑草稿并通过 Save/Cancel 保存或取消。
5. 点击 **Generate preview**。取消生成或重试失败都会保留正在编辑的草稿。新预览成功后，在同一窗口用 **Previous preview** 可恢复上一版。
6. 查看并修改预览。需要重新生成时，填写反馈并点击 Revise preview；Inspect request 会包含旧草稿和反馈。确认结果后再应用。

摘要会生成新笔记；分组建议会在现有内容旁建立命名框并移动相关卡片，未获分组建议的卡片不动；提取任务会创建工作区任务并保留来源卡片引用。原文件内容和原始卡片文字不变。

点击生成时，明确包含的卡片文字、关系、指令及可选旧预览会通过 Codex 发往模型服务。只读参考不能被修改，原文件内容不会被读取。确认应用前不会改变画布；来源、参考内容或相关连线变化后需要重新生成。修改操作、范围或指令后，旧预览不能直接套用到新设置。**Generate again** 只发送基础请求，**Revise preview** 才附上草稿与反馈。

### 任务、资源与片段

在任务面板按 **⇧⌘T** 新建任务。保存后才写入，取消不会留下空任务。截止日结束后才算逾期，“即将到期”涵盖今天与明天。拖动任务或用 **Move to Group** 移组。删除分组时，任务移至默认组。**⌘Z** 可恢复原分组，后续有改动的任务会保留现状。

任务布局随面板大小调整：较窄且足够高时，未完成与已完成任务可上下排列；较矮时保持并排。拖动分隔线调整两侧宽度，到达边界后反向移动会立即响应。任务标题与说明分行显示。

Global Library 保存可复用的资源引用，同一资源可用于多个工作区。可打开原文件、在 Finder 中显示或复制路径。移除引用不会删除原文件。若文件移位或授权失效，请重新关联或授权。

通过 **Resources used by** 可查工作区登记、画布引用、任务关联和命令工作目录。窄列表将路径、状态和工作区链接放到名称下方，点击工作区链接可打开对应项目。

若 Finder 已打开资源，但 MindDesk 提示访问记录保存失败，打开操作仍然有效，原路径和访问授权会保留。请完成待保存的编辑，检查存储权限后再试。重新关联保存失败时也会保留原引用。

Snippets 保存提示词、命令和常用文字，可创建、查找、编辑、复制或放到画布上。保存命令不会执行它。

常用文字可存为 **Prompt**。**Run** 和 **Open Terminal** 都会让你核对工作目录和命令，可展开查看终端将收到的准确输入。前者确认后执行，后者只预填。在 zsh 和 bash 中，切换目录失败会阻止后续整段命令。工作目录失效时请重新关联或明确选择新目录。

### 交换 Workweft 画布

选中工作区，打开 **Workbench → Workweft Canvas Bridge…**，选择或粘贴本地桥接 JSON。先检查卡片、连线并逐项解决冲突，再选择是否应用。Workweft 关联标题和说明在 MindDesk 中只读；可以调整配对画布中的位置、分组和本地笔记，再导出 JSON 交回 Workweft。

在预览中切换 **Current** 和 **After Import** 可只读对照布局。超限文字留在编辑器中供修正或取消。Undo Last Import 仅在桥接窗口保持打开且导入画布未再次改变时可用。桥接是显式文件交换，不会同步资源、片段或任务库。

安装版支持用 `minddesk://workweft` 链接打开已有配对。配对、项目和工作区标识必须唯一指向一张画布。若指定卡片，也必须能精确找到该卡片。缺失或存在歧义时不会改开其他画布。定位卡片只临时居中，保留已存视角。用户主动平移、缩放或执行 Fit 后会保存新视角。若正在审阅或传输，请先完成当前操作再重新打开链接。

### 查找与设置

按 **⌘K** 输入标题、路径、网址或关联文字，通过类型筛选查找工作区、资源、片段和网页卡片。上下键选择，回车打开，Esc 关闭。按 ⌘ , 打开设置，调整外观、画布交互和任务默认选项。

资源和片段列表保持原有搜索字段与排序。搜索会先匹配再排序，并跳过所选工作区范围外的片段正文。面板、片段展开和操作反馈动画遵循“系统设置 → 辅助功能 → 显示”中的“减少动态效果”。

### 导出、迁移与备份

使用 Manifest JSON 导出和导入应用记录。导出内容可能包含标题、路径、笔记、片段、任务和画布文字，分享前请检查。Global Library Only 只导出全局资料库，不包含工作区记录。

Manifest 不包含原文件、macOS 文件访问授权或 Workweft 配对画布及配对状态。导出不含配对画布的工作区记录前，应用会明确提示。请通过桥接功能单独导出画布，并保留原始数据库备份以保存配对状态。更换 Mac 时还需单独复制原文件并重新授权；原始数据库备份用于恢复，不能作为 Manifest 导入。

默认数据库在 ~/Library/Application Support/studio.qiushan.minddesk/Stores/MindDesk.store。请保留日常系统备份；Reset All Settings 仅重置设置，不删除项目记录。

### 常见问题

| 问题 | 处理方式 |
| --- | --- |
| 预览报 127 | 确认 Codex CLI 及运行环境在上文列出的位置。调整后请完全退出并重新打开 MindDesk。 |
| 预览报其他错误 | 检查 Codex 登录、网络和账号权限；超时时可减少选中卡片后重试。失败的预览不会修改卡片。 |
| 文件打不开 | 确认原文件仍存在，重新关联引用，并按提示授权访问。 |
| 画布准备中或不可用 | 等待准备；出现 Try Again 时可重试，其他工作区页面仍可使用。 |
| 无法导入 | 使用受支持的 MindDesk Manifest JSON，而不是原始数据库备份，按提示检查格式和大小。 |
| 数据库无法打开 | 保留当前数据库和备份，将恢复页面信息附在问题反馈中。 |

请在 [Issues](https://github.com/QiushanHuang/MindDesk/issues) 提供版本、系统和复现步骤，截图前移除敏感项目内容。

源码构建和打包命令见本页 [Build and package](#build-and-package)。界面按钮名保留英文，便于按指南找到对应操作；中英切换用于文档阅读。
