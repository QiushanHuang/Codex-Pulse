<a id="english"></a>

# User guide

[English](#english) · [简体中文](#中文) · [README](../README.md)

## Choose a language

Click the waveform in the menu bar and open **Language** (语言), or go to
**Settings → General → Language**. Choose **English**, **简体中文** or **Follow System**.
New installations follow the system. When Chinese is your first preferred language,
Pulse uses Simplified Chinese. Other system languages use English.

Switching takes effect without a restart. The workbench, settings, sticky cards,
sidebar and new task and quota alerts use your selection. macOS schedules widget
refreshes, so a widget may briefly show the previous language. Delivered notifications
keep their original text. Pulse preserves session titles, your custom text, third-party
messages and historical values. Diagnostic logs and CLI output may use another language.

## Everyday use

Launch Codex Pulse after signing in to Codex. In **Overview**, click **Needs attention**,
**Running** or **Turn ended** to filter sessions in place. Click again to clear the filter.
Use the **Status first** menu to sort by status, recent activity or cumulative Tokens.
Resize the window to see more rows. Scroll in the list or use the arrows beside the
visible range to move one screen at a time. Select a session to inspect it in **Tasks**.
On taller windows the right column can show the three highest session totals. Select
one to open its comparison. These are local session totals, separate from account usage.

Use **⌘F** to search the latest 30 local unarchived sessions by name or ID. Switch to
**Compare usage** to compare cumulative Token counts. Press **Esc** to clear the query while
keeping the status filter. Press **⌘O**, double-click a task, or use the arrow on its
Overview row to open it in Codex. An asynchronous question can count as both active
and needing attention. **⌘1–6** go to the six workbench pages in order. **⌃⌘S**
toggles text labels in the navigation column.

In **Quota & Usage**, select a quota window to inspect its trend and
reset time. Consumption estimates require at least five minutes of continuous observations.
The **Account Tokens** tab shows daily and weekly service totals. **History** lets you select a
time range for locally recorded Credit, quota and task Token history.

**Quota decimal places.** Go to **Quota & Usage → Quota Windows → Decimals**
to set **Workbench**, **Sidebar** and **Sticky & Ring** (sticky cards and
mini ring) independently. You can also right-click the sidebar or a sticky card and
choose **Quota decimals**. For the mini ring, choose **Ring content → Quota left** to center the number.
Automatic shows up to two fractional digits and omits trailing zeros. The other
choices round to a whole percentage, one digit or two. The current [Codex App Server
schema](https://github.com/openai/codex/blob/main/codex-rs/app-server-protocol/schema/json/v2/GetAccountRateLimitsResponse.json)
uses integer percentages. A reading of 76% displayed as 76.00% still has whole-percent
resolution. This setting leaves Credit balances, raw measurements, alert thresholds and lighting unchanged.

The waveform menu opens the workbench, sticky card and Settings. You can also quit Pulse there. Settings switches
between a plain waveform and a waveform with a lower quota arc. The arc represents
the lowest remaining main Codex quota; unavailable data has a dashed arc. Appearance
can follow the system or use light/dark mode independently of keyboard colors.
In **Settings → General**, choose whether to include a percentage or task counts next
to the icon. ▶ counts running sessions and ! counts sessions that need attention.
Task and quota notifications are under **Settings → Notifications**.

### Appearance and layout

Open **Appearance & Layout** in the workbench or Settings. Choose a recipe, or set the two
colors, navigation material, interaction feedback, overview layout and density
individually. The three view buttons on Overview also switch layouts. Under **Layout**,
**Fit the session list to the window** lets you browse up to 30 sessions. Turn it off to set a limit
of 3–12 sessions. Existing custom limits are preserved. Drag the
sample ring to check the material against different backgrounds. Double-click to
reset its preview position. Store up to eight named combinations locally. Replacing
one requires confirmation. Undo restores the appearance before the last applied
recipe. Display placement, data sources, keyboard preferences, notification settings,
low-power policy and system/light/dark mode stay independent.

Glass uses native materials on macOS 26 or later and a visual-effect fallback on
earlier systems. Reduce Transparency uses solid backgrounds. Reduce Motion takes
priority. Low Power Mode pauses extra effects by default.
The standalone **Codex Pulse Preview** uses synthetic sessions and temporary preferences.

### Working across displays

Click the waveform in the menu bar on the display you are using. **Open Sticky Card Here**
brings the sticky card to that display. Click **Open Sidebar Here** to open the sidebar
and its details. If it is already open elsewhere, choose **Move Sidebar Here**.
This moves the existing sidebar for the current session. It preserves the saved
display and follow-primary rule. To make a new location permanent, choose a
display in Settings or drag the handle to an edge.

Use **⌘⇧M** for sticky mode. Enable pinning to keep the card above ordinary windows.
To inspect a task from the mini ring, select a temporary panel under **On ring click**,
open it and click its expand button. Closing the workbench, including from native
full screen, leaves the original card and enabled sidebar available. Dismissing
the temporary panel leaves the ring in place. Docking or deliberately closing the
card keeps it hidden. Settings is independent. Quit Pulse to stop monitoring.

The sticky card's size menu and **Settings → Sticky & Sidebar** offer **Mini** (96 × 96),
**Strip** (326 × 72), **Compact** (220 × 180), and **Standard** (344 × 400) in points.
Mini is a resizable ring. Strip shows both Codex windows and task status. Compact adds
reset time and consumption rate. Standard keeps trends and recent tasks. Size and pin choices are saved.
Standard retains the original resizable window; the new sizes and sidebar are optional.
Drag the mini ring to move it. Right-click it for size, pin, workbench, Settings and
close actions. Unknown or stale quota appears as a dash instead of a current number.
The right-click menu includes a continuous **40–160-point size slider**, quick sizes,
and a reset to 96 points. The ring and number scale together and the selection is saved.
The same diameter control is available in Settings while Mini is selected.
**On ring click** selects no expansion, a compact information panel, or a standard
information panel. The ring stays in place and retains its size and mode. Click the
ring again, click outside, press Esc, or use the panel's close button to dismiss it.
Dragging the ring also dismisses the panel. The choice is saved in Settings or the
ring's right-click menu; manual sticky mode changes remain separate.
The full circular face and rim are draggable; transparent corners are excluded.

Enable the sidebar from the menu bar, workbench, or the same Settings page (**⌘⇧B**
toggles it). Choose the left/right edge, display, and auto-hide or always-visible mode.
Hover over the edge to reveal the vertical rail immediately, with today's Codex
token count and enabled quota sources. The callout points to the selected source
and shows its available quota and reset information. Codex also shows the current
account, recent sessions, and token totals. Click the handle or rail to open the overview, with Today, Month, and
Lifetime Codex token totals above the grouped quotas. Click again, click outside,
or press Esc to dismiss the overview. Drag the handle or rail into the desktop to
open the mini ring at the drop position, and drag it back to an edge to dock it.
The rail and preview follow the configured display and work with auto-hide. Rail dials
show the value in the center. The inner dots show the five-hour balance when supplied
and remain a static guide for sources with a weekly limit alone.

Choose an overview, vertical ring stack, horizontal ring row, or quota bars
under **Sticky & Sidebar → Sidebar → On click**. Rings show the weekly balance on the
outside and the five-hour balance on the inside when available. Hover over a readout to
see both values and any reset times. **Follow the main display** moves the handle and panel when
macOS changes the primary display. Choose glass or solid in **Desktop material**. Adjust the
glass preset, material, and transparency for the rail, preview, overview, and mini
ring under **Material & Ring**. Select **Mint ring** there or in the ring's context menu
for clear glass, a mint arc, subdued inner markings, and a numeric center.

Turn on **Settings → General → Show Antigravity quota** to add Gemini and Claude/GPT to the sidebar and quota
workbench. This setting is off by default. It reads the signed-in Google Antigravity CLI
(`agy` 1.1.11 or later) through `/usage` and refreshes every two minutes while monitoring.

In **Panel content**, independently choose quota, reset time, consumption estimates, task
counters, recent tasks and trends; select 1–8 recent tasks. The default shows quota,
reset time and three tasks. Hidden sections disappear and smaller selections shorten
the panel. Reset and consumption choices apply only when quota is shown.

Add a widget using macOS **Edit Widgets → Codex Pulse**. It reads the local snapshot;
macOS controls scheduling, so its timestamp matters. Open the app for fresh data.
To start at login, add `/Applications/Codex Pulse.app` to macOS Login Items.

## Device setup and effects

### LIGHTSPEED direct connection

A full-size **G913** with the matched LIGHTSPEED receiver (C547) and firmware can run with G HUB closed.
In **Devices** (⌘4), choose **LIGHTSPEED Direct**, quit G HUB and other RGB controllers,
press Shift on the keyboard and click **Scan for Devices**. Select the matching keyboard.
With linking off, **Test lights for 2s** requests mint F1–F10 and a purple numpad, then
returns RGB control to the keyboard. Check the physical colors yourself.
The app verifies acknowledgement and release, not the optical result.

Enable **Keyboard lighting** separately for live status. Pulse sends temporary colors.
Without an ambient preset, low light or a custom background, ordinary keys are
dark during direct control. The keyboard manages its own dimming, sleep and
hardware brightness. This mode does not rewrite onboard profiles or key assignments.
Switching providers turns linking off and preserves separate device choices and colors.

Only the full-size G913 with the matched receiver and firmware is supported here.
Direct mode does not cover Bluetooth, a direct USB cable, G915, TKL or the mouse.
If release cannot be confirmed, turn linking off, quit competing controllers,
power-cycle the original keyboard and rescan. Do not delete recovery records.

### G HUB connection

1. Start G HUB, connect a full-size G913 using LIGHTSPEED or USB and disable onboard mode.
2. In **Devices**, explicitly select the supported layout. Pulse controls only one selected
   device and does not automatically switch to another when it disconnects.
3. In **Lighting Rules**, enable linking. Use the one/two/three/four-task demos to inspect the
   keypad, or completion/reset/low-quota demos to inspect signals. Demos return to live
   state automatically; ending a demo early does not change quota or task history.
4. Choose task styles and a 2–30 second cycle. Adjust global and per-region brightness;
   their values multiply. Zero disables that region. F1–F10 are reserved for quota,
   the logo for the alert, and the keypad for task signals. F11/F12 belong to other keys.
5. Configure idle dimming (30 seconds–30 minutes), dimmed brightness and sleep
   (1–120 minutes, later than dimming). G HUB/keyboard applies these settings. The
   five-second full-white test is for visual comparison, not a photometric measurement.

**Lighting Studio** offers 48 presets, 10 palettes, five brightness layouts and eight zones:
G1–G5, letters, number row, modifiers, space, navigation, arrows and Esc/F11/F12.
Search by name, color or effect in English or Chinese, filter categories or page through presets. Paging alone
does not change the active effect. Select a preset to save/apply it.

Turn on **Base lighting** for the typing area, all configurable keys, or selected zones.
Choose a single color or a horizontal/vertical gradient and set the bottom-layer
brightness. Reactive pulses take priority over this layer. Quota keys, the numeric
keypad, and the logo keep their status effects. The keyboard's idle and sleep settings
still govern its output.

The **Design** preview works offline. Clicking its keycaps only changes the preview.
The **Sent frames** view shows the colors sent to the device. The display and keyboard may differ.
Ordinary typing can drive reactive effects after Input Monitoring authorization.
Physical G1–G5 independent keypress detection is not implemented; the existing macros
are preserved and ordinary keys can still drive effects in the G-key region.

## Input Monitoring

Quota, task monitoring and non-reactive lighting do not require key-event access.
Enable **React to key presses** only if you want typing-driven effects. In macOS
**Privacy & Security → Input Monitoring**, enable the installed Codex Pulse and quit/reopen
it. **Settings → Privacy & Diagnostics** shows permission checks, listener status and event counters.
A verified listener plus increasing counters confirms delivery to Pulse, not LED behavior.

Ad-hoc builds can change identity on update. If permission is enabled but the listener
still fails after reopening, remove the old Pulse entry and add the current app with
**+**, then enable and reopen it. Secure Input can temporarily prevent events.
Pulse neither modifies TCC databases nor resets system permissions automatically.

## CLI and recovery

Source checkout, with Python 3.9+ and Node 22+ available:

```sh
python3 scripts/pulse.py status
python3 scripts/pulse.py lights-on
python3 scripts/pulse.py lights-off
python3 scripts/pulse.py preview --scene running --tasks 4
python3 scripts/pulse.py preview --scene reset
python3 scripts/pulse.py restore
```

`status` prints task titles and status; redact this output before sharing it.
`lights-on/off` updates the running monitor's switch. `restore` disables linking and
recovers recorded temporary device control; it does not factory-reset the keyboard.
Quit the app before running `python3 scripts/pulse.py run`; a process lock prevents
multiple monitors for the same data directory. `once --data-dir /path/to/isolated-data`
is useful for isolated read-only sampling; it can still contact the account service.

For an installed release, use its bundled tools without installing Python or Node:

```sh
PULSE_RESOURCES="/Applications/Codex Pulse.app/Contents/Resources"
export PATH="$PULSE_RESOURCES/runtime/node/bin:$PATH"
"$PULSE_RESOURCES/runtime/python/bin/python3" -B \
  "$PULSE_RESOURCES/backend/scripts/pulse.py" status
# Replace status with restore for temporary lighting recovery.
```

For an unexpected force-quit, reopen Pulse to use its recorded recovery information,
or run `restore`. If another tool owns an unrecorded temporary preview, close that tool
first. Do not delete recovery files while lighting control is still active.

## Update and uninstall

Quit Pulse normally to release lighting, keep a copy of the previous app and back up
`~/Library/Application Support/CodexPulse/`, then replace the app in Applications.
Do not run the downloaded copy and installed copy simultaneously. Launch the new app,
check fresh timestamps and check Input Monitoring if reactive effects are enabled.
Source users can use `scripts/install_macos.py` after quitting; it creates an app backup
and verifies the launched build. This installer is separate from building.

To uninstall, disable linking, quit, remove any Login Item, then move the app to Trash.
Local settings/history are retained. Only remove the data folder after you no longer
need its history or device recovery information; removing it is irreversible without
a backup. If you enabled the legacy source login agent, first run
`python3 scripts/login_agent.py disable` from that checkout.

---

<a id="中文"></a>

## 中文

[English](#english) · [简体中文](#中文)

### 选择语言

点菜单栏波形，打开「语言」（Language），或进入「设置 → 通用 → 语言」。可选「跟随系统」「简体中文」和「English」。初次安装默认跟随系统，系统首选语言为中文时使用简体中文，其他情况使用英文。

切换后无需重启，工作台、设置、便签、侧边栏和新发出的任务与额度提醒会采用所选语言。小组件由 macOS 安排刷新，可能稍后才更新。已送达的通知保留原文。会话标题、自定义文字、第三方消息和历史数据保持原样。命令行输出与排查日志可能使用其他语言。

### 日常使用

登录 Codex 后启动 Pulse。在**总览**点**需要关注**、**运行中**或**轮次结束**，就能原地筛选会话。再点一次或点筛选旁的 × 可恢复全部会话。
点**状态优先**可改按最近活动或累计 Token 排序。拉高窗口能看到更多完整行。在列表内滚动，或点底部显示范围旁的上下箭头逐屏浏览。
点会话查看**任务**详情。右栏空间足够时会列出累计 Token 最高的三个会话，点任一项可进入对比。这里统计本机会话的累计值，与账号按天、按周统计的用量分开显示。

按 **⌘F** 可按名称或 ID 搜索本机最近 30 个未归档会话。切换到**用量对比**可比较累计 Token，也可以从详情回到 Codex。

在**额度与用量**中选择额度窗口可查看其趋势和重置时间。消耗估计至少需要五分钟连续采样。
**账号 Token** 可按天或周查看服务用量，**时段分析**可按时间范围查询本机记录的 Credit、额度和任务 Token 历史。

**额度小数位**　进入**额度与用量 → 额度窗口 → 小数位**，可分别设置**总览与详情**、**侧边栏**和**便签与圆环**。在侧边栏或便签上点右键，选择**额度小数位**，也能单独调整该处。需要把百分比放在迷你圆环中央时，右键选择**环内显示 → 剩余百分比**。

默认的**自动**最多保留两位小数，省略末尾的零。也可选**整数**、**1 位**或**2 位**。当前 [Codex 额度接口](https://github.com/openai/codex/blob/main/codex-rs/app-server-protocol/schema/json/v2/GetAccountRateLimitsResponse.json)的百分比为整数，76% 显示为 76.00% 时，末尾两位是补零。来源提供真实小数时，Pulse 会按选择显示。设置只影响百分比文字，Credit 余额、原始采样、提醒阈值和键盘灯效保持不变。

菜单栏提供打开工作台、便签、设置和退出。设置中可选择纯波形或波形加下半环，
半环表示主 Codex 窗口中最低剩余额度；数据不可用时显示虚线。
在**设置 → 通用**中，可以让菜单栏图标旁显示额度、任务或两者。▶ 表示运行中，! 表示需要关注。
任务提醒和额度重置通知移到**设置 → 提醒与通知**。服务状态与 Tibo 主页在菜单栏的**相关链接**中。

### 外观与布局

从工作台进入**外观与布局**。只想换总览排布时，点总览右上角的三个按钮即可。

- **组合**提供晨露、潮汐、暮霞、墨迹。可保存 8 个本地组合，替换已有组合前会再次确认。**撤销套用**恢复上次套用前的样式。
- **配色与材质**有 8 组配色。主色、辅助色可用系统取色器或六位十六进制色值调整。文字和图标会根据明暗背景调整亮度。左右拖动示例圆环查看透底效果，双击让它回到右侧，真实便签不会移动。
- **布局**可选双栏总览、额度优先或任务专注。可调整导航栏、会话间距和圆角。开启**总览会话随窗口高度展开**可浏览最近 30 个会话，关闭后可自设上限（3–12 个）。升级会保留之前设过的上限。前两种布局还可隐藏趋势、账号用量和键盘状态。
- **便签与侧边栏**分为便签、侧边栏、材质与圆环、位置与显示器。独立设置的环色或指示灯颜色优先。便签环心可显示 Credit、百分比或重置次数，侧边栏双环显示每周和 5 小时额度。

组合保留显示器、位置、置顶、数据来源、键盘和提醒配置。深浅模式与低电量策略单独设置。
macOS 26 及更新系统使用原生玻璃，旧系统使用系统模糊材质。开启“减少透明度”后显示实色。
系统“减少动态效果”优先，低电量模式默认暂停额外动效。独立预览版使用示例数据，设置仅本次有效。

### 快捷操作与桌面

**⌘1–6** 按顺序切换六个页面，**⌃⌘S** 收起或展开导航文字。
**⌘F** 可从总览进入任务搜索。按 **Esc** 清除搜索词，保留状态筛选。
双击会话、按 **⌘O** 或点总览任务右侧箭头可在 Codex 打开。异步提问的会话可同时出现在“运行中”和“需要关注”。

#### 多屏与全屏

在要使用的屏幕上点击菜单栏波形，选**在此屏打开便签**或**在此屏开启侧边栏**。侧边栏已在别处时，选**将侧边栏移至此屏**，已有入口和详情会一起移过来。这个选择在当前运行期间生效，保留固定显示器及跟随主屏的偏好。要长期更换位置，可以在设置中选择显示器或把侧边入口拖到目标屏幕边缘。

按 **⌘⇧M** 打开便签。图钉可让便签显示在普通窗口之上。把迷你圆环的单击动作设为「紧凑浮层」或「标准浮层」，点圆环，再点浮层的放大按钮即可查看完整工作台。关闭工作台，包括从系统全屏关闭时，原圆环和已开启的侧边栏仍可使用。主动关闭便签或拖回边缘停靠后，工作台不会再次唤起它。关闭窗口后监控继续，退出应用才会停止。

在便签顶部的大小菜单或**设置 → 便签与侧边栏**中，选择**迷你**（96 × 96）、
**横条**（326 × 72）、**紧凑**（220 × 180）或**标准**（344 × 400），尺寸为内容区的逻辑点。
迷你显示可缩放圆环，横条并排显示两种额度与任务状态，紧凑增加重置时间和消耗速度，标准保留趋势与最近任务。大小与置顶状态自动保存。
标准模式继续支持原有的手动缩放。原工作台、便签和小组件保留；小尺寸与侧边栏均为可选功能。
拖动迷你圆环可以移动位置，右键可切换大小、置顶、打开工作台或设置，以及关闭便签。
右键菜单内直接提供 **40–160 点大小滑块**、常用尺寸和恢复 96 点默认大小；圆环与数字同步缩放，选择自动保存。
设置页选中迷你模式后，也能调整圆环直径。
**单击圆环临时展开**可选不展开、紧凑浮层或标准浮层；设置页与圆环右键菜单均可选择并自动保存。
圆环保持原位、原大小和原模式；再次单击圆环、点击外部、按 Esc 或点浮层关闭按钮即可收起。
拖动圆环也会收起浮层。手动切换便签模式仍使用原来的模式菜单。
整个圆面及外圈边缘都可拖动，圆环外的透明四角不参与命中。
额度未知或过期时，圆环显示横线，避免把旧数字当作当前额度。

从菜单栏、工作台或同一设置页启用**屏幕侧边栏**，也可用 **⌘⇧B** 开关。
支持选择左侧或右侧、显示器、自动隐藏或始终显示。悬停屏幕边缘直接展开贴边用量条，
把鼠标移到某个来源即打开指向该来源的详情，查看可用额度和重置时间。
用量条的数字居中；有 5 小时额度时，内圈点阵显示其剩余量，仅有每周额度时内圈保持固定。
Codex 还显示当前账号、近期会话和 Token 用量。单击用量条或窄边入口打开总览，上方切换 Codex 今日、
本月和累计 Token，下方按来源查看额度。再次点击、点击外部或按 Esc 可收起总览。
把窄边入口或用量条拖入屏幕会在落点打开迷你圆环，拖回左右边缘可重新停靠。

在**便签与侧边栏 → 侧边栏 → 单击展开**选择用量总览、竖排圆环、横排圆环或额度条。
圆环外圈显示每周余额，内圈显示可用的 5 小时额度，悬停可查看
两项数字及已知的重置时间。打开**跟随系统主屏幕**后，系统变更主屏幕时，侧边栏和展开面板会一起移动。
**桌面材质**可切换液态玻璃或实色。在**材质与圆环**调整玻璃预设、材质和透明度，
用量条、来源预览、总览和迷你圆环都会采用所选玻璃质感。想用透底的薄荷色数字圆环，
在这里选择**薄荷圆环**预设，也可以右键点击现有圆环切换。
**玻璃底色**可选择跟随外观、深色或更深，便签与侧边栏会自动使用适合深底的文字颜色。

在**设置 → 通用**中开启默认关闭的**显示 Antigravity 额度**，便可在侧边栏和额度工作台查看 Gemini 与 Claude／GPT
的额度。监控期间每两分钟通过已登录的 Google Antigravity CLI（`agy` 1.1.11 或更新版本）
读取一次 `/usage`。

**单击面板内容**中可分别选择剩余额度、重置时间、
消耗估算、任务统计、最近任务和额度趋势，并指定显示 1–8 个任务。
默认只显示额度、重置时间和 3 个最近任务；取消勾选会隐藏对应内容，较少的内容使用更短的面板。
重置时间与消耗估算只在显示额度时生效。

在系统**编辑小组件 → Codex Pulse**中添加小组件，注意“更新于”时间。
刷新由 macOS 控制，需要及时数据时打开应用。登录启动可通过系统登录项添加应用。

### 设备与灯效

#### LIGHTSPEED 直连

1. 插好 G913 的 LIGHTSPEED 接收器，把键盘切到 LIGHTSPEED 模式。退出 G HUB 和其他灯控程序，无需卸载。
2. 按 **⌘4** 进入**设备**，选择 **LIGHTSPEED 直连**。若键盘休眠，轻按 Shift，再点**查找设备**。首次使用时选择识别出的完整布局 G913。
3. 关闭**键盘联动**时，可以点**试灯 2 秒**。F1–F10 应显示薄荷绿，数字小键盘应显示紫色。结束后自动归还灯控，不会开启常驻联动。设备应答可以确认命令和控制权，颜色仍需目视核实。
4. 需要持续显示任务和额度时，打开**键盘联动**，在**联动规则**或**灯效工作室**调整。没有开启底光、背景预设或自定其他区域颜色时，直连期间普通按键默认熄灭。

直连仅临时控制 RGB，硬件亮度、空闲降亮和休眠由键盘管理。不会改写板载配置或宏键。
两种连接方式分别记住设备和灯效，每次切换都关闭联动。若未确认归还，请先关闭联动、退出其他灯控软件，把原键盘关机再开机，唤醒后重新查找。不要手动删除恢复记录。

当前仅匹配已验证的全尺寸 G913、C547 接收器和固件组合。蓝牙、直接插 USB 线、G915、TKL 以及鼠标均不在直连范围内。

#### G HUB 连接

1. 运行 G HUB，连接 LIGHTSPEED 或 USB 的完整布局 G913，关闭板载模式。
2. 在**设备**中明确选择兼容布局。一次只控制一台设备，断线不自动切换。
3. 在**联动规则**开启联动，可测试 1/2/3/4 任务及结束、重置、低额度演示。
   演示自动返回实时状态，也可提前结束，不改额度或任务历史。
4. 选择任务动画风格和 2–30 秒周期；全局与分区亮度相乘，0% 熄灭该区。
   F1–F10 保留给额度，Logo 表示提醒，小键盘表示任务；F11/F12 属于其他区域。
5. 设置空闲降亮（30 秒–30 分钟）、降亮后亮度及休眠（1–120 分钟，晚于降亮）。
   这些参数交给 G HUB/键盘执行；五秒满白自检仅供目视比较，不是实体光度测量。

**灯效工作室**提供 48 个预设、10 组色板、5 种亮度布局及 G1–G5、字母、数字行、修饰键、
空格、导航、方向键、Esc/F11/F12 八区。支持按中文或英文名称、颜色、效果搜索，也可以按类别筛选或翻页。
翻页不应用，点击预设才保存并应用。

开启**低亮底光**后，可为打字区、全部可配置键或所选分区设置底色和亮度，支持单色、
横向渐变和纵向渐变。按键响应优先显示；配额键、数字小键盘和 Logo 继续显示状态，
空闲降亮和休眠沿用键盘设置。

**设计预览**可离线模拟，点击其中键帽只改变画面；**实机发送帧**显示软件输出，
与实体亮度可能不同。输入监控获准后，普通按键可以驱动交互效果。
尚不支持实体 G1–G5 独立按下检测；原宏不变，普通按键仍能驱动 G 区灯效。

### 输入监控授权

额度、任务和非交互灯效不需要按键权限。需要打字联动时，开启**响应普通键盘输入**，
在系统**隐私与安全性 → 输入监控**开启安装后的 Pulse，再退出重开。
**设置 → 隐私与诊断**显示预检、实际监听和计数；监听已验证且计数增加才说明事件到达，
仍不等于实体灯光已验证。

Ad-hoc 更新可能改变应用身份。如果开关已打开、重开后监听仍失败，可删除旧条目，
用 **＋** 添加当前应用，开启并重开。安全输入模式也可能临时阻止事件。
Pulse 不自动修改 TCC 数据库或重置系统权限。

### 命令行与异常恢复

源码目录中安装 Python 3.9+ 和 Node 22+ 后可使用：

```sh
python3 scripts/pulse.py status
python3 scripts/pulse.py lights-on
python3 scripts/pulse.py lights-off
python3 scripts/pulse.py preview --scene running --tasks 4
python3 scripts/pulse.py preview --scene reset
python3 scripts/pulse.py restore
```

`status`包含任务标题，分享前需脱敏。灯光开关通知正在运行的后台；`restore`关闭联动并
恢复已记录的临时设备控制，不是恢复键盘出厂设置。运行`run`前先退出应用，进程锁会阻止
同一目录下多个后台。`once --data-dir /path/to/isolated-data`可隔离诊断，但仍可能查询账户服务。

安装版无需另装解释器：

```sh
PULSE_RESOURCES="/Applications/Codex Pulse.app/Contents/Resources"
export PATH="$PULSE_RESOURCES/runtime/node/bin:$PATH"
"$PULSE_RESOURCES/runtime/python/bin/python3" -B \
  "$PULSE_RESOURCES/backend/scripts/pulse.py" status
# 将 status 换成 restore 可恢复临时灯光控制。
```

异常强杀后可重开应用，或执行`restore`使用已记录的恢复信息。
其他工具有未记录的临时预览时，请先关闭该工具；灯光仍接管时不要删除恢复文件。

### 更新与卸载

正常退出并释放灯光，保留旧应用，备份`~/Library/Application Support/CodexPulse/`，
再替换应用程序目录中的版本。不要同时启动下载目录和安装目录中的两份应用。
新版本启动后检查更新时间；启用了按键响应时再检查输入监控。
源码用户可在退出后使用`install_macos.py`，它会备份旧包并验证启动状态；构建本身不安装。

卸载时先关闭联动、退出，移除系统登录项，再把应用移入废纸篓。
本地数据默认保留；确定不再需要历史与设备恢复信息后才删除数据目录，且应先备份。
若曾启用源码版登录代理，先在原目录运行`python3 scripts/login_agent.py disable`。
