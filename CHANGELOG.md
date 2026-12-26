# Changelog

## 2026-12-26 · v3.5.0 · Resume work from Overview

- Jump from Overview to a task in its group, a missing resource or a recent snippet. Add workspace shortcuts and preserve recency during manual sorting.
- Reuse Quick Open results during typing. Keep input method selection, task due days and group deletion undo consistent.
- Reduce repeated layout work during canvas panning. Pause link motion in inactive windows. Prompt before discarding a note.
- Review both command submission and Terminal prefill. Check the working folder before running multiline input.
- Keep a failed Finder metadata write from replacing the saved path, authorization or search text. Check paired notes against the entire graph before updating the visible card.
- Preserve organizer drafts on retry, recheck linked content, and stop idle process polling. Compare Workweft layouts and navigate to an exact paired card without saving an incidental viewport change.
- Rebuild the English and Chinese README with local badges, two localized GIFs, reduced-motion stills and native previews. Refresh the guide and installation steps.

### 中文

- 概览可直达组内任务、失效资源和最近片段。新增工作区页面快捷键，手动排序保留最近使用记录。
- 快速打开复用连续输入的结果，兼容输入法选词。修正截止日计算和删除分组后的撤销逻辑。
- 减少画布平移时的重复布局，窗口失焦或被遮挡时暂停连线动画。放弃非空笔记前增加确认。
- 命令执行和终端预填均可检查准确输入，多行命令执行前确认工作目录有效。
- Finder 访问记录或重新授权保存失败时，恢复路径、书签与搜索内容。配对笔记先按完整画布校验，超限时保持原卡片不变。
- 整理助手重试保留草稿、复查关联内容、取消空闲轮询。Workweft 可对照导入前后布局，精确定位配对卡片并保留原视角。
- 重构先英文后中文的 README，加入本地徽标、双语循环横幅、静态图和原生界面截图，同步更新手册与安装说明。

[Release notes / 更新说明](docs/releases/v3.5.0.md) · [Performance measurements / 性能实测](docs/workspace-polish-2026-12-26.md)

## 2026-10-28 - v3.4.0: a clearer workspace and Workweft bridge

- Simplify Home, workspace navigation, resources, snippets, tasks, quick notes, settings and canvas controls while keeping accessible names and impact confirmations.
- Create tasks on Save rather than before the editor opens; reconnect an unavailable resource directly from its preview.
- Add an optional local JSON bridge for Workweft canvas review, conflict resolution, import, export and limited in-window undo. Linked Workweft text is read-only.
- Prevent a Manifest from silently discarding bridge pairing. Workspace exports require explicit confirmation to exclude paired canvases; preserve their graph through bridge export and pairing state through a raw database backup.
- Refresh bilingual guides, release notes and synthetic component previews. The store adds an optional bridge field; preserve a raw backup before upgrading.
- Add the macOS Automation usage description to the release bundle for user-initiated Terminal and Finder alias actions.

### 中文

- 精简首页、工作区导航、资源、片段、任务、快速笔记、设置和画布控件，保留可访问名称与操作影响确认。
- 新任务在保存时创建；失效资源可从预览页重新关联。
- 增加可选 Workweft 本地 JSON 画布桥接，支持预览、冲突选择、导入、导出及受限的窗口内撤销；关联文字只读。
- 避免 Manifest 静默丢失桥接配对：导出工作区时需明确确认排除配对画布；画布图通过桥接导出，配对状态需原始数据库备份。
- 更新中英指南、版本说明及合成界面预览。数据库增加可选桥接字段，升级前请保留原始备份。
- 发布包补充终端和 Finder 别名操作所需的 macOS 自动化权限用途说明。

[Release notes / 版本说明](docs/releases/v3.4.0.md)

## 2026-10-02 - v3.3.1: existing workflow polish

This patch improves existing layouts, interactions and rendering without adding features. [Release notes](docs/releases/v3.3.1.md).

- Adapt task panels to the available width and height, keep titles and details readable, and make divider drags respond immediately when reversing at a limit or resizing the window.
- Stack resource metadata in narrow lists and wrap snippet actions when needed, keeping all existing actions and workspace links available. Refine Home card spacing and alignment.
- Give the quick-note editor a clear boundary and flexible height for writing and error messages.
- Restart feedback timing on repeated actions and cancel pending feedback when a card disappears. Older callbacks cannot clear a newer message.
- Filter resources before sorting; scope snippet searches before reading text and constructing sort records. Reuse list projections and retain recently used canvas geometry when its cache fills. Search results and ordering keep their existing semantics.
- Keep canvas cards and frames in consistent coordinates when zoom and pan gestures finish, fit the tool rail to its width, and keep permitted connection animations visible at low zoom without phase jumps.
- Respect macOS Reduce Motion for panel, snippet-expansion and feedback animations; label icon controls for accessibility.

Regression checks cover feedback lifetime, divider boundaries, cache retention and search equivalence with 2,048 resources and 1,024 snippets. Native component previews use synthetic data. FPS, CPU and power improvements have not been measured.

### 2026-10-02 - 既有操作优化

本补丁优化既有布局、交互和渲染，不增加功能。[版本说明](docs/releases/v3.3.1.md#中文更新说明)。

- 任务面板适应可用宽高，分行显示标题与说明；分隔线拖到边界后反向移动、调整窗口大小时及时响应。
- 窄资源列表分层显示信息，片段操作按需换行，保留全部原有操作和工作区链接；调整首页卡片间距与对齐。
- 快速笔记采用清晰的编辑区边界与弹性高度，为正文和错误信息留出空间。
- 连续操作重新开始反馈计时，卡片消失时取消待执行提示；旧回调不会清除较新的消息。
- 资源先搜索再排序；片段先限定工作区，再读取文字和生成排序记录。复用列表计算结果，画布几何缓存满额时保留最近使用项。搜索结果与排序语义保持不变。
- 缩放和平移结束后，画布卡片与分组框保持一致的坐标；工具栏适应实际宽度，允许播放的连线动画在低缩放下继续显示，避免相位跳变。
- 面板、片段展开和操作反馈动画遵循 macOS“减少动态效果”；为图标控件补充可访问名称。

回归检查覆盖反馈生命周期、分隔线边界、缓存保留及搜索等价性，搜索样例包含 2,048 条资源与 1,024 条片段。原生组件预览使用合成数据。尚未测量 FPS、CPU 或功耗的改善幅度。

## 2026-09-26 — v3.3.0: context you can inspect

- Add explicit selection/group and selection/neighbor context scopes, with read-only reference cards and directed/labeled links.
- Add custom instructions and locally saved workflows with staged editing, duplication, deletion, Save and Cancel.
- Show the exact draft, in-flight or revision request, including user-edited previous output and feedback.
- Bind proposals to source snapshots and recheck references/relationships before applying. Context-only IDs remain invalid modification targets.
- Preserve the 3.2 canvas, quick note, resource and task features and existing apply/undo workflow.
- Refresh bilingual README, operation guide, release notes and native component previews.


> Historical capability notice: older entries below preserve release-line history and may describe retired review, package, proposal, or embedded helper surfaces. Those entries are no longer current product instructions or availability claims.

## 2026-09-20 - v3.2.0 organizing assistant and Canvas recovery

- Added preview-first summaries, grouping, task extraction and arrangement using the signed-in local Codex CLI.
- Added quick-note capture with optional titles and type filters in Quick Open.
- Restored the established Canvas rendering path and subtle grid; fixed nested frame dragging and group-preserving Auto Arrange with undo.
- Fixed desktop organizer startup failing with status 127 when Node was absent from the app search path.
- Added a connected-card logo and app icon, bilingual product introduction, same-page README language badges and a practical operation guide.
- 新增先预览后应用的整理助手、快速笔记和搜索类型筛选；恢复画布样式，修复框与卡片分离及预览启动失败；更新 Logo 与中英指南。
- Full details: [English / 中文](docs/releases/v3.2.0.md).

## 2026-08-11 - v3.1.1 smoother Canvas update

### Improved
- Zooming, background panning, moving cards, resizing cards, box selection, and editing connections now stay responsive during continuous gestures.
- Connection glow and full card detail remain visible while moving around the Canvas. The update improves responsiveness without replacing the Canvas with a lower-quality preview.
- Small Canvases benefit as well as large ones. Repeated work that used to happen on every pointer or trackpad event is now reused or scheduled with the display.

### Fixed
- Fixed short pauses caused by rebuilding stable cards and connections during every pan, zoom, or drag update.
- Fixed connection hit areas and control points becoming inconsistent while the Canvas was temporarily zoomed or moved.
- Fixed extreme zoom changes creating oversized drawing surfaces or making connection lines, arrows, and resize handles jump in size when the gesture ended.
- Fixed delayed scroll-zoom work from an older gesture interfering with a newer gesture.

### Quality and release
- The final gesture position and zoom are still saved exactly when interaction ends.
- Canvas behavior passed 335 focused tests. The full app passed 696 Debug tests and 696 Release tests with no failures, followed by a successful Release build.
- The v3.1.1 GitHub package is ad-hoc signed and is not Apple-notarized.

## 2026-08-11 - v3.1.0 private manual Canvas release

### New and improved
- MindDesk now presents one clear product: a private, manual visual project map. The retired Canvas Review, Agent Review, Proposal Review, embedded terminal, and Canvas Codex entry points are no longer part of the app.
- Opening a workspace now resolves its Primary Canvas within that window and workspace. If the Canvas is missing, MindDesk prepares it safely. If the data is ambiguous or unavailable, the Canvas stops and explains what happened instead of guessing.
- Switching workspaces cancels outdated Canvas work. A slow result from the previous workspace can no longer replace the state of the workspace currently on screen.
- Quick Open now checks that a requested card still belongs to the expected workspace and Canvas before selecting it.
- Overview, Tasks, Resources, and Snippets stay usable while Canvas is preparing or unavailable.
- The Canvas unavailable view now has one controlled Try Again action rather than an automatic retry loop.
- Canvas connection animation remains visible during pan and zoom, while drag, resize, and connection editing avoid unnecessary animation work.
- Reset All Settings removes obsolete Agent, Codex, and Proposal Review preferences without deleting workspaces, tasks, resources, Canvas data, backups, or recovery data.

### Fixed
- Fixed stale Canvas results surviving a workspace or window change.
- Fixed repeated focus, binding, and retry actions doing duplicate work or rotating state unnecessarily.
- Fixed missing-Canvas preparation sharing state with unrelated unsaved scene work.
- Fixed old, replayed, moved, or deleted Quick Open targets being able to select the wrong card.
- Fixed cards that were still rendering being reported as deleted too early.
- Fixed ambiguous Primary Canvas data being treated as if one record were safe to use.
- Fixed retired review-package imports reaching old review behavior; they are now rejected without changing app data.
- Fixed imported error details exposing local paths, URLs, or command fragments in user-facing status text.
- Fixed Help reopening pages for features that no longer exist.
- Fixed release packaging gaps that could leave a ZIP, DMG, app bundle, or proof file without an exact source and checksum relationship.

### Privacy and release
- MindDesk does not start an AI review helper, create an AI context package, or send Canvas content to a model through the retired review feature.
- Historical `.mip.json`, Proposal Envelope, and Validation Report files are recognized and rejected safely rather than imported as ordinary Manifest data.
- Real Finder files remain in place. Removing MindDesk metadata does not delete, move, or rename those files.
- Debug and Release each passed 666 tests with no failures. Independent Release builds, ZIP extraction, read-only DMG mounting, bundle checks, and artifact checks also passed.
- The v3.1.0 GitHub package is ad-hoc signed and is not Apple-notarized.

## 2026-06-27 - v3.0.0 foundation documentation and ad-hoc packaging

### Added
- Added v3.0.0 release metadata and release notes for the Agent Review, `.mip.json`, Proposal Review, validation, Help, Canvas performance, and release guardrail foundation work.
- Added `docs/user-manual.md` as the user-facing manual for installation, navigation, resources, snippets, Canvas, tasks, Quick Open, import/export, Agent Review, Proposal Review, Settings, Help, and troubleshooting.
- Documented that the current v3.0.0 artifact evidence is ad-hoc package validation only, not Developer ID notarization, stapling, Gatekeeper assessment, CI success, or GitHub Release publication.
- Added a Canvas Codex panel that builds bounded read-only Canvas context and starts an embedded PTY terminal without opening Terminal.app.

### Changed
- Refined README into a shorter bilingual project homepage and moved detailed user workflows and agent safety details into the user manual.
- Clarified release artifact naming across local notarized, local ad-hoc, and GitHub Release workflow outputs.
- Integrated v2.4.0 sibling release product behavior into the v3.0.0 branch: Overview-first workspace entry, dedicated Tasks tab, lazy Canvas creation, and exact resource-removal cleanup messaging.
- Kept Canvas edge glow animation active during viewport pan and zoom while preserving geometry-edit safeguards.
- Added editable Canvas Codex prompt groups and presets, with resettable local preferences for common organization, review, summary, and proposal workflows.
- Hardened the Canvas Codex launch path with an empty temporary session root, short helper scripts for Open Codex and Codex + Prompt, a clean embedded shell prompt, a `service_tier="fast"` CLI override, bounded terminal output retention, and stable prompt-template storage.
- Removed the fixed Canvas Codex startup model so the embedded Codex terminal can use the user's active Codex account and model selection.
- Reworked the Canvas Codex sidebar controls around an embedded SwiftTerm-backed terminal, editable command field, and `Run` / `+ Prompt Run` actions so users can type directly or send prepared commands without Terminal.app.
- Replaced the Canvas Codex text-log renderer with a real PTY terminal view so Codex TUI redraws, cursor movement, selection, and direct keyboard input behave like a terminal.
- Added a Canvas Codex proposal loop: MindDesk writes a bound Agent Review source package and proposal template into the temporary session, captures Codex terminal output, previews the latest `minddesk.proposal.envelope`, lets users ask Codex for revisions, discard the draft, or open it in Proposal Review.
- Strengthened `+ Prompt Run` proposal instructions so Canvas organization, path, and environment requests ask Codex for a complete previewable `minddesk.proposal.envelope` with `applyMindDeskChange.payload.proposedText` instead of prose-only replies.

### Release-line Note
- `v2.4.0` is a sibling release on `origin/codex/v2-4-c-lite`, not an ancestor of the current `codex/v3-foundation-p0` branch.
- The v2.4.0 product behavior has been manually integrated into the current v3.0.0 branch for release-line continuity.

### Verification
- Local v3.0.0 ad-hoc artifacts were generated and verified with `script/verify_release_artifacts.sh`.
- Release-critical worktree guard passed after committing the v3 foundation work.

## 2026-06-24 - v2.4.0 sibling release record

### Added
- Preserved the v2.4.0 sibling release note in `docs/releases/v2.4.0.md` for release-line traceability.

### Release-line Note
- v2.4.0 contains product behavior from the sibling `origin/codex/v2-4-c-lite` branch: Overview-first workspace entry, a dedicated Tasks tab, lazy Canvas creation, and exact resource-removal metadata cleanup messaging.
- These behaviors were later manually integrated into the v3.0.0 foundation branch during release readiness closeout.

## 2026-06-11 - Workspace Resume Brief minor release

### Added
- Added Workspace Resume Brief v0 for compact project re-entry below the workspace header.
- Added Home Recent Workspace status badges for tasks and resource issues.
- Added a pure core re-entry policy and app mapper for summarizing tasks, resource issues, canvas counts, dangling references, and recent snippets without SwiftData schema changes.
- Added release notes for v2.3.0 and updated README release metadata.

### Fixed
- Stabilized resume next-task ordering so equal-priority tasks are not reshuffled by edit timestamps.
- Counted dangling snippet canvas node references, including missing, private, and unknown-scope snippets.

### Verification
- Local rebuild and release validation completed with Swift tests, Swift build, bundle verification, release metadata checks, and an ad-hoc release package smoke build.

## 2026-06-07 - Code review remediation

### Fixed
- Mapped imported Finder aliases by `sourceObjectType`, so snippet aliases no longer bind to resource IDs when exported IDs overlap.
- Centralized resource rename field normalization and preserved an intentionally cleared custom name.
- Updated resource preview renames to refresh `updatedAt`, keeping resource ordering and search metadata consistent.
- Consolidated canvas move undo into one undo operation and one SwiftData save.
- Moved manifest file reading and JSON decoding off the main actor before importing records.
- Classified resource access failures as stale authorization, missing volume, or unavailable instead of always using unavailable.
- Preserved file-provider order during multi-item drops.
- Aligned fallback release-note headings with release metadata validation.

### Verification
- Added regression coverage for alias import source mapping and resource rename normalization.

## 2026-05-31 - PR review findings remediation

### Fixed
- Stabilized TODO default-group behavior in `WorkspaceTodoBoardView`:
  - default-group logic no longer relies on editable title text
  - blocked default-group rename and empty group names
  - added default-group state reconciliation when group set changes
- Prevented UI state drift on persistence failures:
  - `addGroup` now enters selection/editing only after save succeeds
  - `addTodo` now enters editing only after save succeeds
- Normalized workspace rename persistence in `ContentView`:
  - workspace title is trimmed before save
  - empty/whitespace title still falls back to `Untitled Workspace`
- Hardened workspace-scoped imports in `SystemServices`:
  - added validation requiring non-empty `workspaceId` when `scope == .workspace`
  - introduced `WorkbenchError.missingWorkspaceIdForWorkspaceScope`
- Improved seed-data error handling in `WorkbenchModels`:
  - `SeedData.seedIfNeeded` now throws on save failure instead of silently swallowing errors
  - startup caller now surfaces seed errors to status output

### Verification
- Local rebuild completed successfully via `swift build`.
