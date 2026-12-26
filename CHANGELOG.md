# Changelog

## 2.4.0 — 2026-12-26

[更新说明](docs/releases/v2.4.0.md) · [English notes](docs/releases/v2.4.0.md#english) · [验证范围](docs/releases/release-validation.md)

- **界面语言**　在「设置 → 通用 → 语言」或菜单栏波形的「语言」菜单中切换简体中文和英文，无需重启。初次安装默认跟随系统。
- **桌面与提醒**　工作台、设置、便签、侧边栏、小组件和新发出的任务与额度提醒采用所选语言。小组件刷新由 macOS 调度，已送达的通知保留原文。
- **灯效工作室**　48 个预设、10 组色板、5 种亮度布局和 8 个键区都有中英文名称。两种界面都能用中英文查找预设。
- **Language**　Switch between English and Simplified Chinese without restarting Pulse. Open **Settings → General → Language** or **Language** in the waveform menu. New installations follow the system.
- **Desktop and alerts**　The workbench, settings, sticky cards, sidebar, widgets and new task and quota alerts use your selection. macOS schedules widget refreshes. Delivered notifications retain their original text.
- **Lighting Studio**　Browse 48 presets, 10 palettes, five brightness layouts and eight keyboard zones in either language. Preset search accepts both English and Chinese.

## 2.3.0 — 2026-12-26

[更新说明](docs/releases/v2.3.0.md) · [English notes](docs/releases/v2.3.0.md#english) · [验证范围](docs/releases/release-validation.md)

- **多屏与全屏**　菜单栏根据点击位置打开便签和侧边栏。已有侧边栏可移到目标屏幕，保留长期显示偏好。从圆环进入工作台后，关闭普通或全屏工作台都会保留原圆环及已开启的侧边栏。主动关闭和停靠仍然有效。
- **工作台**　支持三种布局、状态筛选、排序和逐屏浏览。列表随窗口高度显示完整行，保留自设上限。等待授权和回答的任务优先，账号用量缺失时显示状态。
- **额度与桌面**　工作台、侧边栏、便签与圆环可分别选择自动、整数、一位或两位小数。新增横条便签、菜单栏文字、八组配色和可保存的外观组合。提醒移到设置的「提醒与通知」，可选开启 Antigravity 额度。
- **键盘**　匹配的全尺寸 G913 支持免 G HUB 的 LIGHTSPEED 临时灯控、两秒试灯和归还检查。切换方式会关闭联动并保留各自的设备选择和灯效。
- **分发**　打包校验主程序和小组件的版本与构建号，排除个人安装附带的额外助手。README 新增四幕循环动画与静态图。
- **Displays and full screen**　Open a sticky or move the sidebar using the waveform menu on the target display. The workbench preserves the original card and sidebar on close, including in full screen. Deliberately closed or docked cards stay hidden.
- **Workbench and quota**　Filter, sort and page through complete session rows. Compare local usage and choose decimal places independently for three surfaces. Missing account data gets an explicit status.
- **Desktop**　Three layouts, eight palettes, saved looks, a horizontal strip and optional menu text. Alerts move to Settings. Antigravity quota is opt-in. The app coalesces file events and pauses hidden history queries.
- **Keyboard**　A matching full-size G913 supports temporary LIGHTSPEED RGB control with G HUB closed. A two-second test checks release. Changing providers turns off linking and keeps separate device choices.
- **Distribution**　Verify both bundle identities and build numbers. Exclude local-only helpers from public packages. Add an animated README tour with a static alternative.

## 2.2.1 — 2026-10-28

- Split the task comparison view into smaller components so Xcode 26.3 can compile
  the app. CI selects a supported Xcode/SDK, and native window tests wait for the
  main queue instead of assuming callbacks finish within 20 milliseconds.
- 修复 Xcode 26.3 构建任务对比界面时的类型检查超时；CI 指定匹配的工具链，
  原生窗口测试等待主队列完成，避免依赖固定的 20 毫秒时序。

The app features and ad-hoc, unnotarized distribution remain the same as 2.2.0.
应用功能及公开包的 ad-hoc 签名、未公证状态与 2.2.0 相同。

## 2.2.0 — 2026-10-28

### Interface and reminders / 界面与提醒

- Put current quota and task actions first, simplify settings and move optional context
  into accessible information controls. The task list opens by default; destructive
  resets and replacement of customized lighting retain explicit confirmation.
- Keep the selected lighting preset visible after resizing. A selected preset no longer
  resets its own customizations when clicked again. Color codes have an Apply action
  and an inline format error.
- Add task cards, macOS notifications and per-event sounds. Permission and question
  hooks are an opt-in connection that requires review and trust in Codex. Optional
  Bark or SMTP notifications report confirmed quota resets; credentials use Keychain.
- 重排额度、任务和设置界面，默认显示任务列表；精简常驻说明，保留可访问的信息入口。
  重置和覆盖自定义灯效前显示确认，颜色输入增加应用按钮和格式提示。
- 调整窗口大小后保持所选灯效可见；再次点击当前预设不会重置自定义参数。
- 增加任务卡片、系统通知和分类提示音；权限／问题 Hooks 需主动连接并在 Codex
  中审阅、信任。可选 Bark 或 SMTP 额度重置通知，凭据保存在钥匙串。

The public download is ad-hoc signed and not Apple-notarized. Local source builds
can keep a pinned development certificate; switching between signatures may require
Input Monitoring authorization again. 公开下载包采用 ad-hoc 签名且未公证；
本机源码构建可固定开发证书，签名身份切换可能需要重新授权输入监控。

### Persistent local signing identity (2026-10-24)

- Pin an available local Apple certificate for builds and packaging. Preserve widget
  entitlements and reject incompatible signed updates or silent ad-hoc fallback.
  The initial migration from ad-hoc signing may require one final privacy authorization.
- 固定本机签名证书，构建、安装和打包检查身份兼容性，避免普通更新反复要求输入监控授权。
  证书不可用时停止，不静默改回临时签名；首次迁移可能需要最后授权一次。

### Time-range usage history (2026-10-23)

- Persist Credit balances and timestamped local task counters. Explore custom time
  ranges with zoom, drag selection, quota/Credit/Token charts, task filters and
  per-task average Token speed. Keep balance drops separate from refills and
  preserve missing observations. See [usage history](docs/usage-history.md).
- 新增 Credit 历史、任务 Token 增量与平均速度；支持自定义起止时间、缩放、拖选时段、
  指标切换与任务筛选。余额下降与补充独立统计，保留未知数据及原有历史。

### Event sounds (2026-10-23)

- Choose from 14 macOS sounds or Silent independently for completion, questions,
  approvals, failures, interruptions and confirmed quota resets. Preview each choice,
  keep selections across restarts and prioritize actionable events in a burst.
- 为完成、问答、审批、失败、中断及已确认额度重置分别选择 14 种音效或静音，
  支持逐项试听与保存；同批事件优先播放需要处理的提醒，保留声音总开关。

### Usage analytics and customizable desktop panels (2026-09-30)

#### English

- **Task usage and comparisons:** Show cumulative task tokens with input, output
  and cached-input details when available. Sort tasks by token usage in either
  direction, or compare them in an interactive bar chart with shared filters.
- **Daily and weekly usage:** Add Today/This Week totals, 14 daily observations and
  eight weekly summaries from account usage history. Weeks start on Monday;
  missing dates remain unknown and incomplete weeks show their coverage.
- **Credit and reset vouchers:** Display Credit balance, available reset count and
  voucher expiry separately. Ring centers can show balance, remaining percentage
  or reset count. The inner ring is a balance marker, not a credit percentage.
- **Explicit quota reset:** Add manual refresh and a confirmed reset action that
  rechecks the account and available vouchers. Uncertain results reuse the same
  request ID. Background monitoring never redeems vouchers automatically.
- **Glass and placement:** Add Clear, Soft, Contrast and Custom presets, saved
  transparency, independent ring colors, live appearance previews, display/position
  presets and custom X/Y placement. Existing customization is preserved.
- **Drag and dock:** Move the sidebar across displays, dock at either edge, detach
  into a sticky card in the screen interior and drag the card back to re-dock.
  Right-click and Control-click menus stay open reliably during interaction.
- **Simpler sticky cards:** Remove the system title bar and traffic-light buttons.
  Drag inside the card while keeping toolbar buttons and context menus usable.
- **Resizable sidebar details:** Drag an edge or corner, or enter width and height
  in Settings. Remember custom dimensions, keep panels within the selected display
  and offer Restore Adaptive Size. Fix footer overlap; display selection lives in
  the context menu and Settings, not the left-click detail panel.
- **Codex discovery:** Support the nested Codex/ChatGPT app CLI layout and rediscover
  the bundled executable after app updates, while respecting explicit overrides.

**Data limits:** Task totals are cumulative observations, not amounts to sum across
samples. Per-task Credit charges and total Credit capacity are not supplied by the
current service, so Pulse does not estimate them. Stale or missing balances remain
unknown; a confirmed zero remains zero. Reset success/error/retry paths are tested
with mocks; no real voucher was consumed during development verification.

#### 中文

- **任务用量与对比：**显示任务累计 Token，以及可获得的输入、输出和缓存输入明细。
  支持按用量升序／降序排列，也可切换交互式条形图；搜索和状态筛选同步生效。
- **每日／每周用量：**新增今日、本周统计、14 天日用量和 8 周汇总，读取账号用量历史。
  每周从周一开始；缺失日期保留未知，未完整覆盖的周期会标明覆盖情况。
- **Credit 与重置券：**分别显示 Credit 余额、可用重置次数和有效期。
  环内可切换余额、剩余百分比或重置次数；内环作为余额标识，不代表 Credit 剩余比例。
- **确认后重置：**新增手动刷新和额度重置操作，执行前确认并重新核对账号与重置券。
  结果不确定时沿用同一请求编号；后台监控不会自动兑换重置券。
- **玻璃外观与位置：**新增清透、柔雾、高对比和自定义预设，支持透明度、内外环独立
  配色、实时预览、显示器／位置预设和自定义横纵坐标；保留已有个性化设置。
- **自由拖动与停靠：**侧边入口可跨屏移动，在左右边缘停靠，拖入屏幕内部转成便签，
  便签拖回边缘可重新停靠。修复右键无反应及菜单操作期间意外收起的问题。
- **简洁便签：**移除系统标题栏和红黄绿按钮，支持框内拖动，保留操作按钮与右键菜单。
- **自定义展开面板：**拖动边缘／边角调整宽高，或在设置中输入尺寸；自动记住大小，
  限制在所在显示器内，并提供恢复自适应。修复底部控件重叠；显示器选择保留在右键
  菜单和设置中，单击展开的详情面板不再显示该栏。
- **Codex 兼容性：**支持 Codex／ChatGPT 新的内置 CLI 路径，应用更新后重新定位程序，
  同时保留显式指定的路径。

**数据说明：**任务 Token 是累计观测值，不能将多次采样相加。服务未提供任务 Credit
费用或 Credit 总量，因此不估算任务费用或余额比例。未知／过期数据不显示为零，
确认的零余额仍显示 0。重置成功、失败和重试路径使用模拟测试；开发验证未消耗真实重置券。

### Desktop surfaces (2026-09-26)

These desktop changes are included in the 2.2.0 download.

#### Added

- Three sticky sizes: a quota ring with a saved **40–160-point diameter**, a narrower
  **220-point Compact** card, and the existing Standard card.
- A native ring context menu with a size slider, presets, pinning, mode selection
  and window actions. Drag anywhere inside the visible circle, including its rim.
- Configurable ring clicks: **no expansion**, **Compact panel**, or **Standard panel**.
  Details open temporarily beside the ring without changing its size, position or
  saved mode. Click again, click outside, press Escape, use Close or drag the ring
  to dismiss. Drag release does not trigger a click.
- An optional translucent screen-edge sidebar, toggled with **⌘⇧B**. Choose the
  display, left/right edge, vertical position, auto-hide or always-visible behavior,
  waveform or remaining-quota badge, and glass or solid detail panel.
- Selectable sidebar sections: quota, reset time, consumption estimate, task counts,
  recent tasks and trend. Choose **1–8 tasks**; panels shorten when less is shown.
- A **便签与侧边栏** (Sticky & Sidebar) Settings page. Existing workbench, Standard
  sticky mode, widgets and keyboard controls remain available; the sidebar is off
  by default and ring clicks default to no expansion.

#### Fixed

- Real mouse dragging on the mini ring, including small rings and edge hits. Drawing
  and mouse handling share one native view; transparent corners are excluded.
- Startup with a saved enabled sidebar: restore its windows after the main scene
  and window actions are ready.
- Settings action alignment in the input-attention notice.
- Restore the Widget's original layout and fixed mint palette independently of app
  appearance. Refresh its registration after local installation to avoid stale
  extension timelines. `python3 scripts/install_macos.py --repair-widget` repairs
  registration without replacing the app or clearing other widgets.

#### 中文

以上桌面功能已包含在 2.2.0 下载包中。

- **三种便签尺寸：**迷你圆环支持保存 40–160 点直径，紧凑便签收窄至 220 点，标准便签保留。
- **圆环右键菜单：**直接调整大小滑块、预设尺寸、置顶、模式与窗口操作；圆环内部和边缘均可拖动。
- **单击临时展开：**可选不展开、紧凑浮层或标准浮层。圆环保持原来的大小、位置和模式；
  再次单击、点击外部、按 Esc、点击关闭或拖动圆环均可收起。拖动松手不会误触发单击。
- **可选侧边栏：**按 ⌘⇧B 开关半透明侧边圆钮，支持选择显示器、左右侧、垂直位置、
  自动隐藏或常驻、波形或剩余数字，以及毛玻璃或实色详情面板。
- **自选详情内容：**勾选额度、重置时间、消耗估计、任务统计、最近任务和趋势，
  任务数量可选 1–8 条；内容减少时面板自动缩短。
- **集中设置：**新增「便签与侧边栏」设置页，原工作台、标准便签、小组件和键盘功能保留。
  侧边栏默认关闭，圆环单击默认不展开。
- **交互与启动修复：**修复小圆环真实鼠标拖动无响应、边缘命中不准，以及启用侧边栏后重启可能崩溃。
- **既有界面修复：**调整输入提示栏中的设置按钮；小组件恢复原始布局和固定薄荷绿配色，
  本机安装后刷新扩展注册。可通过 `python3 scripts/install_macos.py --repair-widget` 单独修复注册。

## 2.1.3 — 2026-09-21

- Add a persistent **Show in Dock** switch in General settings. Hiding the Dock icon keeps the menu-bar entry and background monitoring available.
- Restore the selected dashboard or sticky view when reopening from the Dock; add native application-hide menu actions.
- Load the canonical waveform-and-quota app icon explicitly to avoid stale Dock artwork.
- Reuse the Widget card layout in sticky mode, with quota, consumption rate, reset time, trend and three recent tasks; retain pin and workbench controls.
- Match the workbench and sticky dark backgrounds to the visible gray-teal Widget surface.
- Fix the blue focus ring automatically appearing on **View Settings** when opening the dashboard. Deliberate keyboard navigation still shows native focus indicators.

Available as Apple Silicon DMG and ZIP downloads with bundled Python and Node.js. Ad-hoc signed; not Apple-notarized.

### 中文

- 通用设置新增可保存的「在 Dock 中显示」开关；隐藏图标后保留菜单栏入口与后台监控。
- 从 Dock 重新打开时恢复工作台或便签，并增加原生隐藏应用菜单入口。
- 显式加载统一的波形与额度半环图标，避免 Dock 沿用旧图案。
- 便签复用 Widget 的排版：额度圆环、消耗速度、重置时间、趋势与三条最近任务，保留置顶及返回工作台按钮。
- 主界面和便签的深色背景按 Widget 实际显示的灰青色亮面校准。
- 修复主窗口打开时「查看设置」自动出现蓝色焦点框；通过键盘主动导航时仍保留焦点提示。

提供内置 Python 和 Node.js 的 Apple Silicon DMG、ZIP 下载包。当前为 ad-hoc 签名，未经 Apple 公证。


## 2.1.2 — 2026-09-20

First public GitHub release of Codex Pulse.

- Native quota/task workbench, menu-bar indicator, sticky mode and WidgetKit extension.
- G913 full-size adapter, explicit device selection, task signals and 48-preset lighting studio.
- Original waveform-and-quota identity shared by the app icon and repository.
- English and Chinese README in one page, with language badge anchors.
- Apple Silicon app distribution with bundled Python 3.13.15 and Node.js 22.23.2.
- Runtime paths follow the app when moved; both Codex.app and ChatGPT.app installations are discovered.
- Installation, usage, troubleshooting, contribution and packaging guides; runtime license notices.

Ad-hoc signed; not Apple-notarized. Intel and clean-machine macOS 14 behavior are
not verified. The app interface remains primarily Chinese.

### 中文

首次公开发布：原生额度/任务工作台、菜单栏、便签与小组件，G913 完整布局联动和
48 预设灯效工作室；统一原创 Logo、同页双语 README 与完整操作文档。
Apple Silicon 下载包内置 Python/Node，移动应用后仍能定位解释器，并识别
Codex.app 与 ChatGPT.app。当前为 ad-hoc 签名、未公证版本；未验证 Intel 和
全新 macOS 14 机器，应用界面仍以中文为主。
