# MindDesk 工作区体验与性能复测

2026-12-26 · Apple 芯片 · macOS 27.0.1 · Swift 6.4.4 · v3.5.0 发布前测量

这里记录工作区优化阶段的同机对照。首轮测试后补充了配对链接的临时视角和弹窗保护。下方单列了安装包候选版的隐藏窗口对照。发行版的功能与验证范围见 [v3.5.0 更新说明](releases/v3.5.0.md#中文更新说明)。

最明显的变化出现在回到项目、连续搜索和移动大画布时。打开概览可以直接找到下一项任务。画布被搜索窗口挡住时，连线暂停刷新。原生应用保留英文界面、现有 SwiftData 存储格式和本地文件引用方式。

[首页](screenshots/home.png) · [工作区概览](screenshots/workspace-overview.png) · [深色快速打开](screenshots/quick-open-dark.png) · [任务定位](screenshots/tasks-target.png) · [窄窗画布](screenshots/canvas-compact.png) · [命令确认](screenshots/command-review.png) · [配对预览](screenshots/bridge-layout.png) · [中英文操作指南](user-manual.md)

![工作区概览显示画布缩略图、三个待办、需要重新关联的资源和最近片段](screenshots/workspace-overview.png)

## 使用变化

| 操作 | 当前行为 |
| --- | --- |
| 开始项目 | 按 ⌘N，填写标题和说明，再点 Create。取消不会留下空工作区。只调整侧栏排序不会改写项目最近使用时间。 |
| 回到项目 | 按 ⌥⌘1 至 ⌥⌘5 切换概览、任务、画布、资源和片段。宽度不足时分页控件变为菜单。画布保留 ⌘1、⌘2、⌘3 操作工具。 |
| 查找和定位 | ⌘K 打开本窗口的目录。可按类型筛选、清空搜索、按上下键选择并回车打开。输入法有待确认的候选词时保留系统按键处理。 |
| 管理任务 | 概览的任务行会打开对应分组并高亮目标。⇧⌘T 新建任务。未分组任务仍然可见，拖动和菜单均可移组。截止日结束前不会报逾期，即将到期包含今天和明天。 |
| 整理资料 | 资源可以从列表、首页或预览重新关联。按工作区筛选会考虑画布卡片、任务和命令的工作目录。相同路径在不同工作区的私有记录保留各自的名称与备注。 |
| 编排画布 | 按住 Shift 单击增减选区，⇧⌘N 记笔记，⌘Return 保存。⌘+ 和 ⌘− 调整缩放，⌘0 返回设置中的基准。新画布从 100% 开始，已有视角不变。锁定卡片可以查看和复制。 |
| 处理长内容 | 检查器可以滚动和关闭。片段可直接复制或编辑。非空笔记取消前会确认，保存失败可继续编辑。底部状态可展开查看并复制。 |
| 运行命令 | Run 和 Open Terminal 都先显示目录与命令，可展开查看终端实际输入。确认时再检查内容和目录。前者执行，后者预填。普通保存不会运行命令。 |
| 整理助手 | 在同一弹窗内检查输入、编辑工作流和审阅结果。取消生成或失败保留草稿。重新生成成功后可退回上一版。应用提取任务后保持任务面板的开合状态，下次展开定位首项。 |
| 交换与恢复 | Workweft 的 Current 和 After Import 均为只读预览。导出写文件失败不会消耗导入撤销。普通 Manifest 保留配对排除提示。主画布临时读取失败时可手动重试，重复画布仍禁止自动选取。 |

## 同机对照

对照是任务开始时的工作区副本，基于 fc4932f 并保留当时已有的 Workweft 精确导航与打包修改。各样本使用虚构资料。时间均为中位数。耗时衡量一次指定操作实际经过的时间，CPU 时间衡量进程在各线程消耗的计算时间。两类数字不可相加。

| 固定负载 | 改动前 | 改动后 | 变化 |
| --- | ---: | ---: | ---: |
| 4,096 条资源，256 条固定，生成首页和侧栏所需列表 | 337.58 ms | 1.79 ms | −99.5% |
| 8,192 条目录记录，连续输入 8 个查询，共计 | 86.52 ms | 15.76 ms | −81.8% |
| 12,000 张卡、11,999 条连线，生成计数概览 | 62.01 ms | 22.87 ms | −63.1% |
| 4,096 条资源排序，时间不同 | 91.26 ms | 5.61 ms | −93.9% |
| 同一排序，所有时间相同，触发名称比较 | 106.97 ms | 14.37 ms | −86.6% |
| 1,000 张卡、975 条线，24 次平移布局 CPU 时间 | 698.75 ms | 108.40 ms | −84.5% |
| 同一平移，另强制每步绘制位图的 CPU 时间 | 12,177.57 ms | 11,854.88 ms | −2.7% |
| 上述画布测试进程峰值常驻内存 | 222.13 MiB | 196.50 MiB | −11.5% |
| 4,096 次连线几何缓存插入 CPU 时间 | 71.00 ms | 1.46 ms | −97.9% |
| 一个源节点连到 1,024 个分支，自动布局 CPU 时间 | 39.99 ms | 0.70 ms | −98.2% |
| 2,000 张笔记选择 64 张，冻结整理输入 | 25.30 ms | 8.16 ms | −67.8% |
| 同一选区构建 50 次请求并校验内容与 JSON 大小 | 18.69 ms | 8.30 ms | −55.6% |
| 等待 2 秒本地模拟进程时，测试进程 CPU 时间 | 11.85 ms | 3.07 ms | −74.1% |

前三项在每个版本的 3 个独立 Release 进程中各预热一次、测量 7 次，取 21 个样本的中位数。搜索计时从不可变目录记录开始，包含查询匹配和排名，未计入首次读取数据库和显示弹窗。12,000 张卡片专门测试超出详细概览预算的本地画布，不表示可以导入同样大小的 Manifest。资源排序采用同一进程交替对照 7 轮，逐次比较完整 ID 排序。

画布使用 1,100 × 740 点的离屏 NSHostingView，每个版本 3 个独立进程，每个进程 3 轮，关闭连线流动。每轮横移 24 次，每次 4 点，并验证文本位置实际变化 96 点。峰值常驻内存是 3 个进程各自峰值的中位数。强制捕获位图时改善小，说明这一操作仍受栅格绘制影响。不能据此推导实际屏幕 FPS。自动布局另用固定种子比较 7,500 次布局，结果逐项一致。整理测试各 5 轮，未计入真实发送前的数据库复核和模型服务时间。

## 后台占用

同一初始资料库复制到各自的临时数据目录。库中有 10 个工作区、8,054 张卡片、7,836 条连线和 1,024 条资源。打开同一个 9 张卡、6 条蓝色动画连线的工作区，第二次呼出 ⌘K，确认两边都有 20 条结果，再让搜索窗口保持约 15 秒。使用第二次打开是因为原版第一次打开有时显示空目录。两轮均重新启动进程，采样期间无输入。

| 搜索弹窗保持打开 | 原版第一轮 | 开发版第一轮 | 原版复测 | 开发版复测 |
| --- | ---: | ---: | ---: | ---: |
| CPU 时间 | 3,896 ms | 12 ms | 3,881 ms | 10 ms |
| 相当于一个 CPU 核心 | 25.88% | 0.08% | 25.77% | 0.07% |
| 进程常驻内存中位数 | 299.70 MiB | 213.66 MiB | 307.93 MiB | 210.41 MiB |
| 中断唤醒次数 | 2,870 | 9 | 2,838 | 12 |
| 写盘字节 | 0 | 0 | 0 | 0 |

通过 macOS 的 proc_pid_rusage 获取对应测试进程的用户态和内核态时间，按本机时间基准换算，并以进程 CPU 时钟校准。内存按秒采样。第一轮两者均使用默认 Swift Build 引擎。第二轮原版沿用相同构建，开发版使用项目指定的原生 Release 构建引擎，另改应用标识、移除 URL 注册、指定临时库并重新本地签名以隔离个人数据。两轮方向一致，但样本少，系统负载和构建引擎存在差异。

这项观察只覆盖**画布退到搜索弹窗之后**的场景。单独的窗口通知测试覆盖失焦、遮挡、最小化、恢复和移除监听。无法独立确认其他采样期间的系统焦点和最小化状态，因此不将它们列为前台或最小化实测。未测整机瓦数、续航、真实显示器帧率或个人大型项目的峰值内存。

### 补测应用隐藏时的占用

另用 v3.4.0 和 [v3.5.0 候选提交 ac3823b](https://github.com/QiushanHuang/MindDesk/commit/ac3823ba4057c63943bdefea6aff46f8075d9f7e) 的 ZIP 做对照。当时尚未加入 Finder 写入失败和配对笔记超限的兼容修复。两份测试副本都更改了应用标识、移除了 URL 注册、指定了隔离目录并重新签名。它们打开同一个含 10 个工作区的测试库，未进入项目或呼出搜索。每次退出后核对数据库完整性和 9 张业务表的内容。

第一次试验在第 5 次启动时发现应用激活，未进入该次采样。前 4 次的常驻内存方向一致，CPU 时间波动明显。正式复测改为先等待启动完成，再连续确认隐藏且未激活 5 秒。按旧、新、新、旧的顺序重复两组。每次采样约 15 秒，每秒记录一次进程数据，约每 0.2 秒检查一次隐藏及激活状态。下表为各版 4 次的中位数和最小到最大值。内存先取每次的时间中位数，其他行是采样窗口内的增量。

| 隐藏状态 | v3.4.0 | v3.5.0 候选 |
| --- | ---: | ---: |
| 常驻内存 MiB | 218.58（216.52–219.23） | 164.74（164.09–167.53） |
| 物理内存占用 MiB | 117.25（116.20–118.50） | 98.65（98.10–101.63） |
| CPU 时间 ms | 6.52（5.49–9.66） | 7.24（5.81–9.47） |
| 中断唤醒次数 | 8.5（7–9） | 10.5（9–12） |
| 系统归于该进程的 CPU 能量 mJ | 1.54（1.06–4.06） | 1.19（0.69–1.57） |
| 写盘字节 | 0 | 0 |

这个场景下，两种内存指标均较低。CPU 时间和唤醒次数的中位数略高。能量读数范围重叠，样本不足以断言更省电。能量取自 `proc_pid_rusage` 的 `RUSAGE_INFO_V6.ri_energy_nj` 差值。可核对 Apple XNU 的[进程统计字段](https://github.com/apple-oss-distributions/xnu/blob/main/osfmk/kern/bsd_kern.c)和 [CPU 能量计数说明](https://github.com/apple-oss-distributions/xnu/blob/main/osfmk/kern/recount.h)。这项读数不能表示屏幕、外设或整机耗电。

## 参考产品如何解决相同问题

### 回到项目时先找什么

[Notion 的侧栏](https://www.notion.com/help/navigate-with-the-sidebar)将最近访问和收藏分开。[Things 的 Quick Find](https://culturedcode.com/things/support/articles/2803584/)既可查找，也可跳转到目标。[Linear 的搜索](https://linear.app/docs/search)区分全局查找和当前视图过滤。三者解决的是不同意图。用户可能只记得上次打开过某个项目，也可能知道要找的条目或只想收窄当前列表。

MindDesk 因此保留三条路径。首页按最近活动组织，固定项按用户指定的顺序组织，⌘K 用于有目标的跳转。列表里的搜索只影响自己的列表。工作区快捷键绑定到[当前窗口场景](https://developer.apple.com/documentation/swiftui/view/focusedscenevalue(_:_:))，避免点击空白后菜单失效。编辑弹窗存在时父窗口命令暂停。没有增加持久化搜索历史。

### 连续打字为何会卡

[VS Code 的 Quick Access](https://github.com/microsoft/vscode/blob/main/src/vs/workbench/contrib/search/browser/anythingQuickAccess.ts)维护本次选择器的评分缓存。[评分实现](https://github.com/microsoft/vscode/blob/main/src/vs/base/common/fuzzyScorer.ts)将查询、显示字段和匹配方式纳入缓存判断。可借鉴的部分是把重复工作限定在一次搜索会话内。

MindDesk 继续使用原来的按词匹配与稳定排名。每次打开时冻结元数据，后台只保留上轮所有命中位置。追加字符可以进一步筛选，退格、改词或扩大类型范围会重新搜索。只保留前 20 条会漏掉下一次可能升到首位的条目，因此候选集合和显示上限分开。旧查询不能覆盖新结果。按键可排队，回车只打开与当前输入对应的行。关闭弹窗释放本轮目录。见 [搜索实现](../Sources/MindDeskCore/WorkbenchOrdering.swift) 和 [独立全量排序对照](../Tests/MindDeskCoreTests/QuickOpenSessionTests.swift)。

### 为什么平移不应重建整张图

[tldraw 的性能说明](https://tldraw.dev/sdk-features/performance)把存储与可见区域分开，并保留正在编辑和选中的图形。[Apple 的 SwiftUI 性能课程](https://developer.apple.com/videos/play/wwdc2023/10160/)强调减少视图依赖、避免在每次更新时筛选排序，并使用稳定标识。

MindDesk 在模型变化时计算矩形、连线索引和排序。平移时根据预先算好的矩形检查可见性，保留选中、拖动与编辑项。节点可见性仍会遍历矩形。连线先做视口筛选，再按实际绘制范围裁剪画布，空线层无需创建纹理。最近使用的路径会留在有上限的缓存中。参考 [缓存](../Sources/MindDesk/Canvas/CanvasWorldDerivedCache.swift)、[布局引擎](../Sources/MindDeskCore/CanvasLayoutEngine.swift) 和 [实测用例](../Tests/MindDeskTests/CanvasPerformanceProbeTests.swift)。

概览只在显示时计算。仅有一个普通画布、1 至 180 张卡且不超过 300 条线时显示无文字布局缩略图。超过缩略图限制仍可看摘要，触发原有大数据预算后只显示计数和已知问题。删除与完整导出使用完整引用集，避免把屏幕上没显示的记录误当成不存在。

### 如何让后台安静

[Apple 的窗口可见性指南](https://developer.apple.com/library/archive/documentation/Performance/Conceptual/power_efficiency_guidelines_osx/WorkWhenVisible.html)建议按窗口遮挡状态暂停无需继续的工作。[定时器指南](https://developer.apple.com/library/archive/documentation/Performance/Conceptual/power_efficiency_guidelines_osx/Timers.html)说明了周期唤醒的代价及事件通知的替代方式。

MindDesk 仅在画布有适合播放的可见连线、窗口获得焦点且系统状态允许时驱动动画。低电量、减少动态效果、高热负载和重交互会限制它，静态连线仍保留。整理助手用进程退出、管道和文件变更事件替代 20 毫秒轮询。取消时只处理能够核验归属的本次启动进程和后代，最多核对 128 个后代，无法确认归属或已经提前脱离的进程会保留。见 [进程管理](../Sources/MindDesk/Organization/CodexOrganizationService.swift) 和 [窗口恢复测试](../Tests/MindDeskTests/WindowPlaybackTests.swift)。

### 怎样减少错操作与返工

[Things 的移组操作](https://culturedcode.com/things/support/articles/9651894/)让用户可以直接选目的地。[Apple 提醒事项](https://support.apple.com/guide/reminders/view-reminders-in-lists-or-columns-remn1d887139/mac)允许用列表或列看同一批任务。MindDesk 的窄面板把分组改成菜单，宽面板保留分组列。拖动和菜单共用状态转换。撤销分组删除时批量恢复原有成员，后来移动或编辑的任务保留现状。任务日期按本地日历计算，覆盖夏令时长短日。

[Apple 写作工具](https://support.apple.com/guide/mac-help/writing-tools-write-improve-summarize-mchldcd6c260/mac)提供还原入口，[Notion AI](https://www.notion.com/en-gb/help/notion-ai-faqs)支持接受、放弃与重试。MindDesk 只在新结果成功后替换预览，保留一个上版草稿，重新生成与携带反馈修订分开。发送和应用前复核有效范围内的卡片、最新资源备注与连线。检测到后续修改时，撤销不会删除新内容。大组按实际渲染尺寸预检，无法容纳所有成员时整次操作会在写入前停止。

[zsh 的命令列表语义](https://zsh.sourceforge.io/Doc/Release/Shell-Grammar.html)解释了为何只在首行前加目录判断不足以保护后续语句。现在整段复杂输入作为单一受控参数，在切换目录成功后交给当前 shell 解释。命令仍以用户本人的权限执行，确认前需核对内容和目录。在系统 zsh 和 bash 中用无副作用的 pwd 与 printf 验证了缺失目录、引号、多行和注释。

## 本轮验证及复测

本次测量时 Debug 与 Release 各包含 888 项。Debug 通过 879 项、跳过 9 项。Release 开启了全部本地渲染与性能样例，通过 885 项、跳过 3 项，两个配置都没有失败。三项未执行的检查分别是两次需真实 Codex 账户的在线调用、一次需要实际 Workweft 包的跨应用往返。两套预览各生成 56 张图片。7 组构建与发行脚本自检均通过。

下列命令可在项目根目录复测。默认不启用真实账号和外部工程测试，请勿设置对应的可选环境变量。

```sh
swift test -j 5
swift test -j 5 -c release
MINDDESK_BENCHMARKS=1 swift test -c release --filter 'WorkspacePerformanceTests|testResourceOrderingPerformance'
MINDDESK_CANVAS_PROFILE=1 swift test -c release --filter CanvasPerformanceProbeTests
MINDDESK_ORGANIZER_BENCHMARK=1 swift test -c release --filter 'testLargeCanvasRequestProjection|testQuietFixtureWaitCost'
MINDDESK_PREPARE_PROFILING_STORE=1 swift test --filter NativeProfileFixtureTests
```

最后一项会生成一个全新的临时 Application Support 目录，并输出它的路径。每轮应使用其独立副本，通过 MINDDESK_APPLICATION_SUPPORT_DIR 指向测试位置。用[预览说明](screenshots/README.md)中的命令可重新渲染各页面。

- 实际 macOS 窗口检查涵盖首次搜索、五个工作区页面、在搜索中选择第二项、笔记和设置窗口的快捷键隔离、中文笔记、任务创建与定位、大工作区统计。以合成 JSON 验证了 Workweft 初次导入、更新前后只读对照、取消更新和撤销导入。普通画布的 2,000 张卡和 1,950 条连线保持不变。
- 未调用真实 Codex 模型或真实 Workweft 工程。未用个人文件、真实 Terminal 窗口或 Finder 自动化权限走完整流程。测试未覆盖不同机器的全屏触控板手感。系统联系人服务在两版测试进程都出现过 XPC 告警，未造成用例失败。
- 项目清单、脚本自检、Release 源码与二进制边界检查、应用包结构及本地签名均有独立检查。测量用的开发构建沿用 3.4.0 版本号，仅在本地签名和运行。Swift 6.4.4 提示项目使用的 native 构建引擎将弃用。本次保留项目原有校验要求，默认 Swift Build 测试和 native 构建均通过。
