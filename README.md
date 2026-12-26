<p align="center"><img src="assets/branding/codex-pulse-logo-v3.png" width="84" alt="Codex Pulse"></p>
<h1 align="center">Codex Pulse</h1>
<p align="center">
  <strong>See which Codex sessions need you and how much quota is left, right from the Mac menu bar.</strong><br>
  在 Mac 菜单栏看谁在等你回复、额度还剩多少，点一下回到对应的 Codex 会话。
</p>

<p align="center">
  <a href="#english">English</a> · <a href="#中文">简体中文</a> ·
  <a href="https://github.com/QiushanHuang/Codex-Pulse/releases/tag/v2.3.0">v2.3.0</a> · macOS 14+ · Apple Silicon · <a href="LICENSE">MIT</a>
</p>
<p align="center">
  <a href="https://github.com/QiushanHuang/Codex-Pulse/releases/download/v2.3.0/Codex-Pulse-v2.3.0-macos-arm64.dmg"><strong>Download DMG · 下载安装包</strong></a>　·　
  <a href="https://github.com/QiushanHuang/Codex-Pulse/releases/download/v2.3.0/Codex-Pulse-v2.3.0-macos-arm64.zip">ZIP</a>　·　
  <a href="https://github.com/QiushanHuang/Codex-Pulse/releases/download/v2.3.0/SHA256SUMS.txt">SHA-256</a>　·　
  <a href="docs/releases/v2.3.0.md">Release notes · 更新说明</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="assets/branding/pulse-tour.png">
    <img src="assets/branding/pulse-tour.gif" width="100%" alt="Tasks, quota history, moving a sticky ring between displays, and optional keyboard lighting · 任务、额度趋势、多屏便签和可选键盘灯效">
  </picture><br>
  <sub>Illustration with sample data · 动画使用示例数据　<a href="assets/branding/pulse-tour.png">Still image · 静态图</a></sub>
</p>

<a id="english"></a>

## English

When several Codex sessions are running, the important question is often **which one is waiting for me?** Pulse puts that count in the menu bar. Open the list, pick a session and press **⌘O** to return to it. The interface is in Simplified Chinese. All monitoring views work without a keyboard connection.

### Install and open

1. Download the DMG or ZIP for an **Apple Silicon Mac running macOS 14 or later**. Compare `shasum -a 256 Codex-Pulse-v2.3.0-macos-arm64.dmg` with the matching line in [SHA256SUMS.txt](https://github.com/QiushanHuang/Codex-Pulse/releases/download/v2.3.0/SHA256SUMS.txt). Use the ZIP filename if you chose that archive.
2. Quit any running copy of Pulse. Drag **Codex Pulse.app** into **Applications**. Both packages include Python and Node.js.
3. Sign in to Codex, start Pulse and click its waveform in the menu bar. Pulse can discover the CLI bundled with Codex or ChatGPT, or an accessible `codex` executable.

The download is **ad-hoc signed and has no Apple notarization**. If macOS blocks it, verify the download and follow the [first-launch guide](docs/troubleshooting.md#first-launch). A change of signing identity may require Input Monitoring permission again.

### Pick a view

| If you want to… | Start here |
| --- | --- |
| Answer a pending question | **总览 → 需要关注** filters the list in place. Click again to clear it. **⌘F** searches the latest 30 local unarchived sessions. |
| Check whether quota will last | **额度与用量** shows the available windows, reset times and recent consumption. Choose **小数位** for separate workbench, sidebar and sticky precision. |
| Keep a number in sight | **⌘⇧M** opens a sticky card. Right-click for the mini ring, horizontal strip, compact card or resizable standard view. |
| Move to another display | Click the waveform on that display. **在此屏打开便签** brings the card there. **将侧边栏移至此屏** moves the existing sidebar without changing your saved display preference. |
| Review a full task list | Expand the ring and open the workbench. Closing the workbench, including from full screen, leaves the ring and any enabled sidebar available. |
| Set up alerts | **设置 → 提醒与通知** offers local alerts and optional [task hooks](docs/task-reminders.md) or [quota notifications](docs/quota-mobile-notifications.md). |

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/overview-dark.png">
    <img src="docs/images/overview-light.png" width="880" alt="Native workbench with status filters, sessions, quota and account usage · 使用示例数据的原生工作台">
  </picture><br>
  <sub>Workbench with sample sessions · 工作台示例　<a href="docs/images/quota-first-dark.png">Quota First · 额度优先</a>　·　<a href="docs/images/quota-precision.png">Decimal places · 小数位</a></sub>
</p>

### What the numbers mean

- **Quota** comes from the signed-in Codex App Server. The usual interval is 15 seconds during active turns and 120 seconds when idle. Estimates need at least five minutes of continuous samples. Formatting an integer as `76.00%` adds no measurement precision.
- **Sessions** can be running and awaiting input at the same time. A turn ending means a reply finished. Local Token history covers what this Mac observed. Account totals can cover a different period and set of sessions. [How usage is measured](docs/usage-history.md)
- **Local data** lives in `~/Library/Application Support/CodexPulse/`. History stores task metadata and sampled usage, excluding conversation bodies and login tokens. Closing a window leaves monitoring running. Quit Pulse to stop it.

<details>
<summary><strong>Appearance, shortcuts and optional G913 lighting</strong></summary>

Use **外观与布局** for three layouts, eight palettes and up to eight saved combinations. Native Liquid Glass is available on macOS 26 and later. Earlier systems use compatible materials.

**⌘1–6** switches pages. **⌃⌘S** collapses navigation. **⌘⇧B** toggles the sidebar. Hover at the edge for a quick check, click for details or drag the handle onto your desktop to detach the ring.

For a matched full-size Logitech G913 with a LIGHTSPEED receiver, quit G HUB and other lighting controllers, then choose **设备 → LIGHTSPEED 直连**. Select the keyboard and use **试灯 2 秒** before enabling linking. F1–F10 show quota and the number pad shows task activity. G HUB mode remains available. Reactive typing effects require Input Monitoring. [Compatibility and recovery](docs/user-guide.md#device-setup-and-effects)

[Appearance editor](docs/images/appearance-light.png) · [Lighting Studio](docs/images/lighting-studio-light.png)

</details>

[User guide](docs/user-guide.md) · [Troubleshooting](docs/troubleshooting.md) · [Build and verify](docs/building.md) · [Changelog](CHANGELOG.md)

---

<a id="中文"></a>

## 简体中文

同时跑着好几个 Codex 会话时，最容易错过的是那条正在等你确认的消息。**点菜单栏的波形，打开「需要关注」，按 ⌘O 回到对应会话。** 任务、额度、便签和小组件都可以独立使用，键盘联动按需开启。

### 安装与首次启动

1. 使用 **Apple Silicon Mac 和 macOS 14 或更新系统**。下载 [DMG 安装包](https://github.com/QiushanHuang/Codex-Pulse/releases/download/v2.3.0/Codex-Pulse-v2.3.0-macos-arm64.dmg) 或 [ZIP](https://github.com/QiushanHuang/Codex-Pulse/releases/download/v2.3.0/Codex-Pulse-v2.3.0-macos-arm64.zip)，两者都内置 Python 和 Node.js。
2. 在下载目录运行 `shasum -a 256 Codex-Pulse-v2.3.0-macos-arm64.dmg`，与[校验文件](https://github.com/QiushanHuang/Codex-Pulse/releases/download/v2.3.0/SHA256SUMS.txt)中同名文件的记录比对。使用 ZIP 时换成对应文件名。退出旧版，把 **Codex Pulse.app** 拖进「应用程序」。
3. 登录 Codex，启动 Pulse。它会查找 Codex 或 ChatGPT 自带的命令行工具，也支持应用能找到的 `codex` 可执行文件。

公开包采用 **ad-hoc 签名，未经 Apple 公证**。若 macOS 提示无法打开，请先核对下载文件，再看[首次打开说明](docs/troubleshooting.md#中文)。更换签名身份后，系统可能要求重新授权输入监控。

### 选一个适合当前工作的视图

| 想做什么 | 从这里开始 |
| --- | --- |
| 找出谁在等我 | 在**总览**点状态卡原地筛选，再点一次取消。列表可排序、滚动或翻页。按 **⌘F** 搜索本机最近 30 个未归档会话。 |
| 看额度能否用到重置 | 打开**额度与用量**，查看剩余比例、重置时间和消耗趋势。点**小数位**，分别调整工作台、侧边栏和便签圆环。 |
| 只留一个数字 | 按 **⌘⇧M** 打开便签，右键选择迷你圆环、横条、紧凑或标准便签。 |
| 换到另一块屏幕 | 在目标屏幕点菜单栏波形，选**在此屏打开便签**或**在此屏开启侧边栏**。侧边栏已在别处时，选**将侧边栏移至此屏**。固定屏幕偏好会保留。 |
| 看完完整任务再回去 | 从圆环展开详情，点放大按钮打开工作台。即使切到全屏，关闭工作台后，原圆环和已开启的侧边栏仍可用。 |
| 不想错过回复或重置 | 在**设置 → 提醒与通知**配置本机提示，或按需接入[任务提醒](docs/task-reminders.md#中文)与[额度通知](docs/quota-mobile-notifications.md)。 |

<p align="center">
  <img src="docs/images/sticky-mini-dark.png" width="86" alt="迷你额度圆环">　
  <img src="docs/images/sticky-strip-dark.png" width="326" alt="同时显示五小时与每周额度的横条便签">
</p>

### 读懂这些数字

- **额度**来自已登录的 Codex。任务运行时通常每 15 秒采样，空闲时每 120 秒采样。至少连续采样五分钟后才估算消耗速度。来源只返回整数时，`76.00%` 的末尾两位是补零。
- **会话**可以同时处于运行中和等待回答。轮次结束只表示这次回复已结束。本机 Token 增量和账号总量的统计范围不同，详见[用量说明](docs/usage-history.md)。
- **本地记录**保存在 `~/Library/Application Support/CodexPulse/`。历史记录包含任务元数据和用量采样，不复制会话正文或登录令牌。关闭窗口后监控继续，退出应用才停止。

<details>
<summary><strong>外观、快捷键与 G913 键盘联动</strong></summary>

在**外观与布局**选择双栏总览、额度优先或任务专注。可选八套配色，最多保存八个自定义组合。macOS 26 起可使用原生液态玻璃，较早系统使用兼容材质。

**⌘1–6** 依次切换六个页面，**⌃⌘S** 收起导航文字，**⌘⇧B** 开关侧边栏。悬停屏幕边缘能速览用量，单击展开详情。把侧边入口拖入桌面变成迷你圆环，拖回边缘重新停靠。

全尺寸 Logitech G913 在接收器和固件匹配时支持免 G HUB 直连。退出 G HUB 和其他灯控程序，在**设备 → LIGHTSPEED 直连**选择键盘，先点**试灯 2 秒**，再决定是否开启联动。F1–F10 显示额度，数字小键盘显示任务活动。仍可选择 G HUB 模式，打字响应效果需要输入监控权限。[适配范围与恢复方法](docs/user-guide.md#设备与灯效)

[外观编辑器](docs/images/appearance-light.png) · [灯效工作室](docs/images/lighting-studio-light.png)

</details>

[操作指南](docs/user-guide.md#中文) · [故障排查](docs/troubleshooting.md#中文) · [构建与验证](docs/building.md#中文) · [更新记录](CHANGELOG.md)

---

<a id="try-the-source-preview"></a>
<a id="体验新版源码"></a>

## Source preview · 源码预览

With Xcode 26+, a matching SDK, Python 3.9+ and Node.js 22+, run the following commands. The preview uses temporary settings and sample data. It never starts the monitor or controls a keyboard.

需要 Xcode 26 或更新版本、匹配的 SDK、Python 3.9+ 和 Node.js 22+。以下独立预览只使用临时配置和示例数据，不会启动监控或控制键盘。

```sh
git clone https://github.com/QiushanHuang/Codex-Pulse.git
cd Codex-Pulse
python3 scripts/preview_desktop.py --build-only
open "build/desktop-preview/Codex Pulse Preview.app"
```

[Build the full app · 构建完整应用](docs/building.md) · [Contribute · 参与贡献](CONTRIBUTING.md) · [Contributors · 贡献者](CONTRIBUTORS.md)

Created by [Qiushan (QiushanHuang)](https://github.com/QiushanHuang) · [MIT License](LICENSE) · [Third-party notices · 第三方许可](THIRD_PARTY_NOTICES.md) · [↑ English](#english) · [↑ 简体中文](#中文)
