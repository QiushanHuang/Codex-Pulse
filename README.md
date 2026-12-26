<a id="english"></a>
<p align="center"><img src="assets/branding/codex-pulse-logo-v3.png" width="88" alt="Codex Pulse"></p>
<h1 align="center">Codex Pulse</h1>
<p align="center"><strong>Track Codex sessions and remaining quota from your Mac menu bar.</strong></p>

<p align="center">
  <a href="#english"><img src="docs/images/badges/english.svg" alt="English"></a>
  <a href="#中文"><img src="docs/images/badges/chinese.svg" alt="简体中文"></a>
  <a href="https://github.com/QiushanHuang/Codex-Pulse/releases/tag/v2.4.0"><img src="docs/images/badges/version.svg" alt="v2.4.0"></a>
  <a href="#get-started"><img src="docs/images/badges/mac.svg" alt="macOS 14+ · Apple Silicon"></a>
  <a href="LICENSE"><img src="docs/images/badges/mit.svg" alt="MIT"></a>
</p>

<p align="center">
  <a href="https://github.com/QiushanHuang/Codex-Pulse/releases/download/v2.4.0/Codex-Pulse-v2.4.0-macos-arm64.dmg"><img src="docs/images/badges/dmg.svg" alt="Download DMG"></a>
  <a href="https://github.com/QiushanHuang/Codex-Pulse/releases/download/v2.4.0/Codex-Pulse-v2.4.0-macos-arm64.zip"><img src="docs/images/badges/zip.svg" alt="ZIP"></a>
  <a href="docs/releases/v2.4.0.md#english"><img src="docs/images/badges/release.svg" alt="Release notes"></a>
  <a href="https://github.com/QiushanHuang/Codex-Pulse/releases/download/v2.4.0/SHA256SUMS.txt"><img src="docs/images/badges/sha256.svg" alt="SHA-256"></a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="assets/branding/pulse-tour.png">
    <img src="assets/branding/pulse-tour.gif" width="100%" alt="A session finishes, quota changes, a sticky ring moves between displays and a keyboard lights up">
  </picture><br>
  <sub>Animated tour with sample data</sub>
</p>

## Get started

1. **Download and verify.** Choose the DMG or ZIP for an Apple Silicon Mac running macOS 14 or later. Both include Python and Node.js. From your downloads folder, run `shasum -a 256 Codex-Pulse-v2.4.0-macos-arm64.dmg` and compare the result with the matching entry in `SHA256SUMS.txt`. For the ZIP, use its filename instead.
2. **Install.** Quit any previous copy and drag **Codex Pulse.app** into **Applications**. Sign in to Codex. Pulse looks for the CLI included with Codex or ChatGPT, or a `codex` executable it can access.
3. **Choose a language.** New installations follow your system language. Pulse uses Simplified Chinese when Chinese is your first preferred language and English otherwise. To switch instantly, open **Settings → General → Language** or click the menu bar waveform and choose **Language**. Select **Follow System**, **简体中文** or **English**.
4. **Open a session.** Click the waveform and choose **Tasks** or, when available, **Needs attention**. Select a session and press **⌘O** to return to it in Codex.

> The public download is **ad-hoc signed and not notarized by Apple**. If macOS blocks it, check the troubleshooting guide before opening it. A signing change may require Input Monitoring permission again.

<p align="left">
  <a href="docs/user-guide.md"><img src="docs/images/badges/guide.svg" alt="User guide"></a>
  <a href="docs/troubleshooting.md#first-launch"><img src="docs/images/badges/help.svg" alt="Troubleshooting"></a>
  <a href="CHANGELOG.md"><img src="docs/images/badges/history.svg" alt="Changelog"></a>
  <a href="assets/branding/pulse-tour.png"><img src="docs/images/badges/still.svg" alt="Still image"></a>
</p>

## Find the task that needs you

Click a status card in Overview to see matching sessions. Click it again to clear the filter. Sort by status, latest activity or cumulative tokens. The list fits more rows as you enlarge the window.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/overview-dark-en.png">
    <img src="docs/images/overview-light-en.png" width="880" alt="Overview showing pending, running and finished sessions with quota and account usage">
  </picture><br>
  <sub>The English workbench with sample sessions, shown in your light or dark theme.</sub>
</p>

<p align="center">
  <a href="docs/images/quota-first-dark-en.png"><img src="docs/images/badges/gallery.svg" alt="Quota first"></a>
  <a href="docs/images/quota-precision-en.png"><img src="docs/images/badges/precision.svg" alt="Decimal places"></a>
  <a href="docs/images/appearance-light-en.png"><img src="docs/images/badges/themes.svg" alt="Appearance"></a>
</p>

| Action | Shortcut |
| --- | --- |
| Search the 30 most recent unarchived sessions on this Mac | **⌘F** |
| Clear the search and keep the status filter | **Esc** |
| Open the selected task in Codex | **⌘O** |
| Switch between the six workbench pages | **⌘1–6** |
| Collapse or expand navigation | **⌃⌘S** |
| Open a sticky card or toggle the sidebar | **⌘⇧M** / **⌘⇧B** |

## Keep Pulse on the display you use

<p align="center">
  <img src="docs/images/sticky-mini-dark-en.png" width="82" alt="Mini quota ring">　
  <img src="docs/images/sticky-strip-dark-en.png" width="326" alt="Horizontal card with two quota windows and task status">
</p>

- **Menu bar.** Click the waveform on the target display. Bring the sticky card there or move the sidebar for this session. Your saved display preference stays intact.
- **Sticky card.** Right-click to choose the mini ring, horizontal strip, compact card or resizable standard card. Open the workbench from the ring’s popover. When you close the workbench, even from full screen, the ring and any enabled sidebar stay available.
- **Sidebar.** Hover for a quick look, click for details or drag the handle onto the desktop to detach a ring. Drag it back to an edge to dock it again.

Choose from three layouts and eight palettes, then save up to eight combinations. Native Liquid Glass is available on macOS 26 and later. Earlier systems use compatible materials.

## Read the numbers

| Reading | What it tells you |
| --- | --- |
| Quota | The signed-in Codex App Server supplies remaining quota and reset times. Pulse normally samples every 15 seconds during active turns and every 120 seconds when idle. Estimates require five minutes of continuous samples. |
| Decimal places | Set precision separately for the workbench, sidebar and sticky ring. Fixed digits can display an integer as `76.00%` without adding measurement precision. |
| Task status | A running session can also be waiting for input. A finished turn means the reply ended. |
| Tokens | Session totals and local changes cover activity observed on this Mac. Account usage can include a different set of sessions and dates. |

Choose **Settings → Notifications** to configure task and quota alerts.

Pulse stores settings, session metadata and usage history in `~/Library/Application Support/CodexPulse/`. Its history excludes conversation bodies and login tokens. Closing a window keeps monitoring active. Quit Pulse to stop it.

<p align="left">
  <a href="docs/usage-history.md"><img src="docs/images/badges/usage.svg" alt="Usage history"></a>
  <a href="docs/task-reminders.md"><img src="docs/images/badges/alerts.svg" alt="Task alerts"></a>
  <a href="docs/quota-mobile-notifications.md"><img src="docs/images/badges/reset.svg" alt="Quota alerts · ZH"></a>
</p>

<details>
<summary><strong>Optional Logitech G913 lighting</strong></summary>

All monitoring views work without a keyboard. With a compatible full-size G913 and LIGHTSPEED receiver, quit G HUB and other lighting controllers. Open **Devices** with **⌘4**, choose **LIGHTSPEED Direct** and select your keyboard. With linking off, choose **Test lights for 2s** to check the colors.

F1–F10 show quota and the number pad signals task activity. G HUB mode is also available. Reactive typing effects require Input Monitoring.

<p align="left">
  <a href="docs/user-guide.md#device-setup-and-effects"><img src="docs/images/badges/keyboard.svg" alt="G913 setup"></a>
  <a href="docs/images/lighting-studio-light-en.png"><img src="docs/images/badges/studio.svg" alt="Lighting Studio"></a>
</p>

</details>

<a id="try-the-source-preview"></a>
<details>
<summary><strong>Run the source preview</strong></summary>

Use Xcode 26 or later with a matching SDK, Python 3.9+ and Node.js 22+. The preview uses sample sessions and temporary settings. It leaves the monitor and keyboard control off.

```sh
git clone https://github.com/QiushanHuang/Codex-Pulse.git
cd Codex-Pulse
python3 scripts/preview_desktop.py --build-only
open "build/desktop-preview/Codex Pulse Preview.app"
```

</details>

<p align="center">
  <a href="docs/building.md"><img src="docs/images/badges/build.svg" alt="Build from source"></a>
  <a href="CONTRIBUTING.md"><img src="docs/images/badges/contribute.svg" alt="Contribute"></a>
  <a href="CONTRIBUTORS.md"><img src="docs/images/badges/credits.svg" alt="Contributors"></a>
  <a href="THIRD_PARTY_NOTICES.md"><img src="docs/images/badges/third-party.svg" alt="Third-party notices"></a>
  <a href="#english"><img src="docs/images/badges/top.svg" alt="Back to top"></a>
</p>

---

<a id="中文"></a>

<h2 align="center">简体中文</h2>
<p align="center"><strong>在 Mac 菜单栏查看 Codex 任务与剩余额度，随时回到等你回复的会话。</strong></p>

<p align="center">
  <a href="#english"><img src="docs/images/badges/english.svg" alt="English"></a>
  <a href="#中文"><img src="docs/images/badges/chinese.svg" alt="简体中文"></a>
  <a href="https://github.com/QiushanHuang/Codex-Pulse/releases/tag/v2.4.0"><img src="docs/images/badges/version.svg" alt="v2.4.0"></a>
  <a href="#安装与首次启动"><img src="docs/images/badges/mac.svg" alt="macOS 14+ · Apple Silicon"></a>
  <a href="LICENSE"><img src="docs/images/badges/mit.svg" alt="MIT"></a>
</p>

<p align="center">
  <a href="https://github.com/QiushanHuang/Codex-Pulse/releases/download/v2.4.0/Codex-Pulse-v2.4.0-macos-arm64.dmg"><img src="docs/images/badges/dmg-zh.svg" alt="下载 DMG 安装包"></a>
  <a href="https://github.com/QiushanHuang/Codex-Pulse/releases/download/v2.4.0/Codex-Pulse-v2.4.0-macos-arm64.zip"><img src="docs/images/badges/zip-zh.svg" alt="ZIP 压缩包"></a>
  <a href="docs/releases/v2.4.0.md"><img src="docs/images/badges/release-zh.svg" alt="更新说明"></a>
  <a href="https://github.com/QiushanHuang/Codex-Pulse/releases/download/v2.4.0/SHA256SUMS.txt"><img src="docs/images/badges/sha256.svg" alt="SHA-256"></a>
</p>

## 安装与首次启动

1. **下载并校验。** 适用于 Apple Silicon Mac，系统要求 macOS 14 或更新版本。DMG 和 ZIP 都已内置 Python 与 Node.js。在下载目录运行 `shasum -a 256 Codex-Pulse-v2.4.0-macos-arm64.dmg`，与 `SHA256SUMS.txt` 的同名记录比对。使用 ZIP 时换成对应文件名。
2. **安装应用。** 退出旧版，把 **Codex Pulse.app** 拖入「应用程序」，再登录 Codex。Pulse 会查找 Codex 或 ChatGPT 自带的命令行工具，也支持应用能访问的 `codex` 可执行文件。
3. **选择语言。** 初次安装默认跟随系统。系统首选语言为中文时显示简体中文，其他语言显示英文。打开「设置 → 通用 → 语言」，或点菜单栏波形，选择「语言」（Language），即可在「跟随系统」「简体中文」和「English」之间即时切换。
4. **回到会话。** 点菜单栏的波形，打开「任务」。有待处理的会话时，也可直接点「需要关注」。选中一条会话，按 **⌘O** 就能回到 Codex 继续处理。

> 公开包采用 **ad-hoc 签名，未经 Apple 公证**。如果 macOS 阻止打开，请先核对下载文件，再查看故障排查指南。签名身份变化后，系统可能要求重新授权输入监控。

<p align="left">
  <a href="docs/user-guide.md#中文"><img src="docs/images/badges/guide-zh.svg" alt="操作指南"></a>
  <a href="docs/troubleshooting.md#中文"><img src="docs/images/badges/help-zh.svg" alt="故障排查"></a>
  <a href="CHANGELOG.md"><img src="docs/images/badges/history-zh.svg" alt="更新记录"></a>
  <a href="assets/branding/pulse-tour.gif"><img src="docs/images/badges/tour-zh.svg" alt="功能动图"></a>
  <a href="assets/branding/pulse-tour.png"><img src="docs/images/badges/still-zh.svg" alt="静态图"></a>
</p>

## 找到等待处理的任务

在「总览」点「需要关注」「运行中」或「轮次结束」就能原地筛选，再点一次恢复全部会话。列表支持按状态、最近活动或累计 Token 排序。拉高窗口能看到更多完整行，也可滚动或逐屏翻页。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/overview-dark.png">
    <img src="docs/images/overview-light.png" width="880" alt="总览中的状态筛选、会话列表、套餐额度与账号用量">
  </picture><br>
  <sub>工作台使用示例数据，截图随页面的深浅色主题切换。</sub>
</p>

<p align="center">
  <a href="docs/images/quota-first-dark.png"><img src="docs/images/badges/gallery-zh.svg" alt="额度优先"></a>
  <a href="docs/images/quota-precision.png"><img src="docs/images/badges/precision-zh.svg" alt="小数位"></a>
  <a href="docs/images/appearance-light.png"><img src="docs/images/badges/themes-zh.svg" alt="外观编辑器"></a>
</p>

| 操作 | 快捷键 |
| --- | --- |
| 搜索本机最近 30 个未归档会话 | **⌘F** |
| 清空搜索词，保留状态筛选 | **Esc** |
| 在 Codex 中打开选中的会话 | **⌘O** |
| 切换工作台的六个页面 | **⌘1–6** |
| 收起或展开导航文字 | **⌃⌘S** |
| 打开便签或开关侧边栏 | **⌘⇧M** / **⌘⇧B** |

## 在当前屏幕使用便签和侧边栏

<p align="center">
  <img src="docs/images/sticky-mini-dark.png" width="82" alt="迷你额度圆环">　
  <img src="docs/images/sticky-strip-dark.png" width="326" alt="同时显示五小时额度、每周额度和任务状态的横条便签">
</p>

- **菜单栏。** 在目标屏幕点击波形，选「在此屏打开便签」或「在此屏开启侧边栏」。侧边栏已在别处打开时，选「将侧边栏移至此屏」。这次移动会保留已保存的显示器偏好。
- **便签。** 右键选择迷你圆环、横条、紧凑或标准便签。设置单击圆环展开临时浮层后，点浮层的放大按钮就能进入工作台。即使从全屏关闭工作台，原圆环和已开启的侧边栏也会保留。
- **侧边栏。** 悬停屏幕边缘速览用量，单击展开详情。把侧边入口拖入桌面变成迷你圆环，拖回边缘重新停靠。

在「外观与布局」选择双栏总览、额度优先或任务专注。可选八套配色，最多保存八个自定义组合。macOS 26 起支持原生液态玻璃，较早系统使用兼容材质。

## 读懂额度与用量

| 指标 | 如何理解 |
| --- | --- |
| 套餐额度 | 已登录的 Codex 提供剩余比例和重置时间。任务运行时通常每 15 秒采样，空闲时每 120 秒采样。连续采样至少五分钟后才估算消耗速度。 |
| 小数位 | 在「额度与用量 → 小数位」分别调整工作台、侧边栏和便签圆环。来源只提供整数时，`76.00%` 的末尾两位是补零。 |
| 会话状态 | 会话可以同时处于运行中和等待回答。「轮次结束」只表示这次回复已结束。 |
| Token | 会话累计值和本机增量来自这台 Mac 可见的记录。账号总量可能覆盖不同的日期和会话。 |

在「设置 → 提醒与通知」配置任务提醒和额度重置通知。

设置、会话元数据和用量历史保存在 `~/Library/Application Support/CodexPulse/`。历史记录不保存会话正文或登录令牌。关闭窗口后监控继续，退出应用才会停止。

<p align="left">
  <a href="docs/usage-history.md#中文"><img src="docs/images/badges/usage-zh.svg" alt="用量统计"></a>
  <a href="docs/task-reminders.md#中文"><img src="docs/images/badges/alerts-zh.svg" alt="任务提醒"></a>
  <a href="docs/quota-mobile-notifications.md"><img src="docs/images/badges/reset-zh.svg" alt="额度提醒"></a>
</p>

<details>
<summary><strong>可选的罗技 G913 键盘联动</strong></summary>

不连接键盘也可以使用全部监控视图。全尺寸 G913 在接收器和固件匹配时支持 LIGHTSPEED 直连。退出 G HUB 和其他灯控程序，按 **⌘4** 进入「设备」，选择「LIGHTSPEED 直连」和对应键盘。先点「试灯 2 秒」，再决定是否开启联动。

F1–F10 显示额度，数字小键盘显示任务活动。你也可以继续用 G HUB 模式。打字响应效果需要输入监控权限。

<p align="left">
  <a href="docs/user-guide.md#设备与灯效"><img src="docs/images/badges/keyboard-zh.svg" alt="G913 连接指南"></a>
  <a href="docs/images/lighting-studio-light.png"><img src="docs/images/badges/studio-zh.svg" alt="灯效工作室"></a>
</p>

</details>

<a id="体验新版源码"></a>
<details>
<summary><strong>从源码运行独立预览</strong></summary>

需要 Xcode 26 或更新版本、匹配的 SDK、Python 3.9+ 和 Node.js 22+。预览使用示例会话和临时配置，不启动实际监控或控制键盘。

```sh
git clone https://github.com/QiushanHuang/Codex-Pulse.git
cd Codex-Pulse
python3 scripts/preview_desktop.py --build-only
open "build/desktop-preview/Codex Pulse Preview.app"
```

</details>

<p align="center">
  <a href="docs/building.md#中文"><img src="docs/images/badges/build-zh.svg" alt="源码构建"></a>
  <a href="CONTRIBUTING.md#中文"><img src="docs/images/badges/contribute-zh.svg" alt="参与贡献"></a>
  <a href="CONTRIBUTORS.md"><img src="docs/images/badges/credits-zh.svg" alt="贡献者"></a>
  <a href="THIRD_PARTY_NOTICES.md#中文"><img src="docs/images/badges/third-party-zh.svg" alt="第三方许可"></a>
  <a href="#english"><img src="docs/images/badges/top-zh.svg" alt="返回顶部"></a>
</p>

<p align="center"><sub>由 <a href="https://github.com/QiushanHuang">Qiushan</a> 开发与维护 · MIT 许可</sub></p>
