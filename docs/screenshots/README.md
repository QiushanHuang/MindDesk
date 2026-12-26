# MindDesk v3.5.0 screenshots
<a name="english-previews"></a>

[![English](../brand/badges/english.svg)](#english-previews) [![简体中文](../brand/badges/chinese.svg)](#中文预览说明) [![User guide](../brand/badges/guide.svg)](../user-manual.md)

These previews render MindDesk’s native SwiftUI views with a fictional research project in memory. Open an image for the full resolution. The [illustrated tour](../brand/README.md) uses a separate night photography example.

| [Home](home.png) | [Overview](workspace-overview.png) |
| --- | --- |
| ![Pinned resources and recent work](home.png) | ![Canvas map, next tasks and a missing file](workspace-overview.png) |
| [Canvas](canvas-compact.png) | [Quick Open](quick-open-dark.png) |
| ![Two connected groups of notes](canvas-compact.png) | ![A project, files, snippets and a web card in dark appearance](quick-open-dark.png) |

| Workflow | More views |
| --- | --- |
| Resume a project | [Dark overview](workspace-overview-dark.png) · [Full canvas](canvas.png) · [Quick note](quick-note.png) |
| Plan the next step | [Task board](tasks.png) · [Highlighted task in its group](tasks-target.png) |
| Open local resources | [Narrow list](resources-650.png) · [Command card](command-list-narrow.png) · [Terminal input review](command-review.png) |
| Review a request | [Organizer](organizer.png) · [Dark appearance](organizer-dark.png) · [Workflow editor](workflows.png) |
| Exchange a Workweft canvas | [Paired canvas](workweft-bridge.png) · [Compare the layout](bridge-layout.png) |

<details>
<summary>Render these views locally</summary>

Run from the repository root on macOS. The renderers use an isolated settings domain and an in-memory SwiftData store. They do not open the personal app database or make model requests.

```sh
out=$(mktemp -d)
MINDDESK_DOCUMENTATION_PREVIEWS="$out" MINDDESK_POLISH_PREVIEWS=1 MINDDESK_CANVAS_ZOOM_PREVIEWS=1 swift test --filter DocumentationPreviewTests
MINDDESK_BRIDGE_UI_PREVIEWS="$out" swift test --filter WorkweftBridgeUITests
echo "$out"
```

The wider bridge sheet is generated as `workweft-bridge-sheet.png`. It is named `workweft-bridge.png` here to preserve existing links. The renderer also produces extra sizes and states for inspection. Window behavior is tested separately.

</details>

## 中文预览说明

[![English](../brand/badges/english.svg)](#english-previews) [![使用指南](../brand/badges/guide-zh.svg)](../user-manual.md#中文操作指南) [![返回中文首页](../brand/badges/top-zh.svg)](../../README.md#中文)

这些预览由应用的 SwiftUI 组件渲染，使用内存中的虚构研究项目。点图可看原尺寸。首页动画另用夜拍计划演示操作。

| [首页](home.png) | [概览](workspace-overview.png) |
| --- | --- |
| ![固定资源和最近项目](home.png) | ![画布、待办和失效资源](workspace-overview.png) |
| [窄窗画布](canvas-compact.png) | [深色快速打开](quick-open-dark.png) |
| ![用连线连接两组笔记](canvas-compact.png) | ![快速打开按类型查找项目、资源、片段和网页卡片](quick-open-dark.png) |

| 想看什么 | 其他界面 |
| --- | --- |
| 回到项目 | [深色概览](workspace-overview-dark.png) · [完整画布](canvas.png) · [快速笔记](quick-note.png) |
| 安排下一步 | [任务看板](tasks.png) · [定位到组内任务](tasks-target.png) |
| 使用本地资源 | [窄资源列表](resources-650.png) · [命令卡片](command-list-narrow.png) · [终端输入确认](command-review.png) |
| 检查整理请求 | [整理助手](organizer.png) · [深色外观](organizer-dark.png) · [工作流编辑](workflows.png) |
| 交换 Workweft 画布 | [配对画布](workweft-bridge.png) · [对照布局](bridge-layout.png) |

上方折叠区提供本地渲染命令。渲染使用独立设置域，不打开个人数据库，也不调用模型服务。
