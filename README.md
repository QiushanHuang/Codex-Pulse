<a id="english"></a>

# Codex Pulse

[![English](https://img.shields.io/badge/Language-English-24292f)](#english)
[![简体中文](https://img.shields.io/badge/语言-简体中文-1677ff)](#中文)

[![Release](https://img.shields.io/github/v/release/QiushanHuang/Codex-Pulse)](https://github.com/QiushanHuang/Codex-Pulse/releases)
[![CI](https://github.com/QiushanHuang/Codex-Pulse/actions/workflows/ci.yml/badge.svg)](https://github.com/QiushanHuang/Codex-Pulse/actions/workflows/ci.yml)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111827)](https://github.com/QiushanHuang/Codex-Pulse/releases/latest)
[![Apple Silicon](https://img.shields.io/badge/Apple_Silicon-arm64-5ee8ba)](https://github.com/QiushanHuang/Codex-Pulse/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

![Codex Pulse: your Codex activity, at a glance](assets/branding/banner.svg)

**Monitor Codex tasks and quota from the Mac menu bar.** See which sessions need a reply, check when your quota resets, and jump back to the right conversation. The workbench, desktop cards and widgets work without a keyboard connection.

[Download v2.2.1 for Apple Silicon](https://github.com/QiushanHuang/Codex-Pulse/releases/tag/v2.2.1) · [Try the source preview](#try-the-source-preview) · [What changed](docs/releases/unreleased.md#english) · [User guide](docs/user-guide.md)

> **On `main`** you can switch between three overview layouts, save your own color combinations and use a horizontal quota strip. These changes are available from source. The [v2.2.1 download](docs/releases/v2.2.1.md) predates them.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/quota-first-dark.png">
  <img src="docs/images/overview-light.png" alt="Codex Pulse overview showing tasks waiting for input, running sessions, and five-hour and weekly quota">
</picture>

*The screenshots use synthetic data. The app interface is in Simplified Chinese. Both English and Chinese guides are available.*

## Install the stable app

1. On an **Apple Silicon Mac running macOS 14 or later**, download `Codex-Pulse-v2.2.1-macos-arm64.dmg` and `SHA256SUMS.txt` from [v2.2.1](https://github.com/QiushanHuang/Codex-Pulse/releases/tag/v2.2.1). A ZIP is also available. Both packages include Python and Node.js.
2. Compare the output of `shasum -a 256 Codex-Pulse-v2.2.1-macos-arm64.dmg` with the matching entry in `SHA256SUMS.txt`. Quit any previous copy, open the DMG and drag **Codex Pulse.app** into **Applications**.
3. Sign in to Codex and open Pulse. Pulse looks for Codex in `/Applications`, `~/Applications` or through a discoverable `codex` CLI.

The public package is ad-hoc signed and has not been notarized by Apple. If macOS blocks it, verify the file and follow the [first-launch instructions](docs/troubleshooting.md#first-launch). Changing the signing identity may require new Input Monitoring permission. Intel builds are unverified.

## Choose a view

| When you want to… | Use | What you see |
| --- | --- | --- |
| Stay in your editor | Menu bar | A waveform or quota arc. On `main`, add the remaining percentage, task counts or both. |
| Keep one number nearby | Mini ring | A 40–160 pt ring. Right-click to change size or choose what a click opens. |
| See both quota windows side by side | Strip · new on `main` | Five-hour and weekly quota, plus task status in 326 × 72 pt. |
| Check reset time or recent tasks | Compact or Standard card | A narrow 220 pt card or a resizable card with a trend and recent sessions. |
| Keep the desktop clear | Screen sidebar | Hover for a quick check. Click for details, drag away to detach, or drag back to dock. |
| Investigate a change | Workbench | Search the latest 30 local unarchived sessions and compare quota history or token usage. |

<p align="center"><img src="docs/images/sticky-mini-dark.png" width="86" alt="Mini quota ring"> &nbsp; <img src="docs/images/sticky-strip-dark.png" width="326" alt="Horizontal strip showing both quota windows and running tasks"></p>

### Navigate the current workbench

| Shortcut | Action |
| --- | --- |
| ⌘1–6 | Open Overview, Tasks, Quota & Usage, Devices, Rules or Lighting Studio |
| ⌘F · Esc | Search by title or session ID from Overview or Tasks. Clear the query while keeping the status filter. |
| ⌘O | Open the selected task in Codex. Double-clicking a row also works. |
| ⌃⌘S | Switch between icons and text labels in the navigation column |
| ⌘⇧M · ⌘⇧B | Open sticky mode or toggle the screen sidebar |
| ⌘, | Open Settings |

In **外观与布局** (Appearance & Layout), choose Balanced, Quota First or Task Focus. Start with one of four combinations, choose from eight palettes or enter hex colors. Drag the sample ring across the preview to check legibility. Save up to eight combinations or undo the last one you applied. Native Liquid Glass is available on macOS 26 and later. Earlier systems use a fallback material.

<details>
<summary>Preview the appearance editor and offline lighting studio</summary>

![Appearance editor with four combinations and a draggable sample ring](docs/images/appearance-light.png)

![Offline lighting studio with the G-key preset browser](docs/images/lighting-studio-light.png)

</details>

## Data, reminders and optional hardware

- **Quota.** Pulse uses the signed-in Codex App Server. The normal sampling interval is 15 seconds during active turns and 120 seconds when idle. Recent usage estimates need five minutes of continuous observations. Credit balance and reset vouchers are separate. Redeeming a voucher requires confirmation. If the result is uncertain, retry the same request.
- **Tasks.** An asynchronous question can be running and waiting for input at the same time. A finished turn tells you the reply ended. Review the result in Codex. Local token deltas and service account totals have different coverage. [Measurement limits](docs/usage-history.md)
- **Reminders.** On `main`, use **设置 → 提醒与通知**. In v2.2.1, start in **设置 → 通用与外观**. Completion alerts use local records. Connecting approval and question alerts backs up and merges `~/.codex/hooks.json` and requires trust review in Codex. [Task reminders](docs/task-reminders.md) · [Optional Bark and SMTP alerts](docs/quota-mobile-notifications.md)
- **Local data.** Settings, task metadata, quota history and lighting recovery records live in `~/Library/Application Support/CodexPulse/`. Pulse does not copy conversation bodies or login tokens into its history. Optional push and email credentials use Keychain. Quitting stops monitoring. Closing a window leaves it running.
- **Keyboard.** For a full-size Logitech G913, use LIGHTSPEED or USB with G HUB running and onboard mode off. Explicitly select the keyboard in **设备**, then enable **联动规则**. F1–F10 show quota and the number pad shows task activity. Reactive typing effects require Input Monitoring. G915 support remains unverified. [Device setup](docs/user-guide.md#device-setup-and-effects)

## Try the source preview

Use Xcode 26 or newer with a matching SDK, Python 3.9+ and Node.js 22+. The preview opens with sample sessions and temporary settings. It does not start the monitor or control a keyboard.

```sh
git clone https://github.com/QiushanHuang/Codex-Pulse.git
cd Codex-Pulse
python3 scripts/preview_desktop.py --build-only
open "build/desktop-preview/Codex Pulse Preview.app"
```

For the full app, run `python3 scripts/build_macos.py`, quit any other running copy and open `build/Codex Pulse.app`. Source builds use local runtimes. [Build and verify](docs/building.md) · [Contribute](CONTRIBUTING.md) · [Changelog](CHANGELOG.md)

---

<a id="中文"></a>

## 简体中文

**在 Mac 菜单栏查看 Codex 任务和额度。** 哪个会话等你回答、还有多少额度、什么时候重置，都能在工作台或桌面上查看。点任务旁的箭头即可回到对应会话。无需连接键盘也能使用工作台、便签和小组件。

[下载 Apple Silicon 稳定版](https://github.com/QiushanHuang/Codex-Pulse/releases/tag/v2.2.1) · [体验新版源码](#体验新版源码) · [本次更新](docs/releases/unreleased.md) · [操作指南](docs/user-guide.md#中文)

> **`main` 分支新增**三种总览布局、自定义配色组合和横条便签。下图使用新版源码和示例数据。当前下载包仍是 [v2.2.1](docs/releases/v2.2.1.md)，尚未包含这些调整。

![深色额度优先布局，顶部并排显示 5 小时与每周额度，下方列出任务、余额和重置次数](docs/images/quota-first-dark.png)

## 安装稳定版

1. 使用 **Apple Silicon Mac 和 macOS 14 或更新系统**。从 [v2.2.1](https://github.com/QiushanHuang/Codex-Pulse/releases/tag/v2.2.1) 下载 `Codex-Pulse-v2.2.1-macos-arm64.dmg` 和 `SHA256SUMS.txt`。也可选择 ZIP。两个包都内置 Python 和 Node.js。
2. 运行 `shasum -a 256 Codex-Pulse-v2.2.1-macos-arm64.dmg`，与校验文件里的对应行比对。先退出旧版，再打开 DMG，把 **Codex Pulse.app** 拖入“应用程序”。
3. 登录 Codex 后启动 Pulse。支持安装在 `/Applications` 或 `~/Applications` 的 Codex，也支持应用能找到的 `codex` 命令行工具。

公开包采用 ad-hoc 签名，未经 Apple 公证。若 macOS 阻止打开，请核对下载文件并阅读[首次打开说明](docs/troubleshooting.md#中文)。切换签名身份后可能需要重新授权输入监控。Intel Mac 尚未验证。

## 选择适合你的视图

| 需求 | 视图 | 用法 |
| --- | --- | --- |
| 不切换窗口就能看状态 | 菜单栏 | 选择纯波形或额度半环。新版还可附加额度百分比、任务计数或两者。 |
| 桌面只留一个数字 | 迷你圆环 | 直径 40–160 点。右键调整尺寸，或设置单击后临时展开的内容。 |
| 并排看两种额度 | 横条便签 · 新版 | 在 326 × 72 点内显示 5 小时、每周额度和任务状态。 |
| 查看重置时间、趋势和会话 | 紧凑或标准便签 | 紧凑版宽 220 点，标准版可调整大小。可选择置顶。 |
| 需要时再看详情 | 屏幕侧边栏 | 悬停速览，单击展开。拖入桌面变成便签，拖回屏幕边缘重新停靠。 |
| 找任务或复盘用量 | 工作台 | 搜索本机最近 30 个未归档会话，比较额度变化和任务 Token 增量。 |

### 新版工作台快捷键

| 快捷键 | 操作 |
| --- | --- |
| ⌘1–6 | 依次打开总览、任务、额度与用量、设备、联动规则、灯效工作室 |
| ⌘F · Esc | 从总览或任务页搜索名称或会话 ID。Esc 清除搜索词，保留状态筛选。 |
| ⌘O | 打开选中的 Codex 会话，也可双击任务行 |
| ⌃⌘S | 在完整导航和仅图标之间切换 |
| ⌘⇧M · ⌘⇧B | 打开便签或开关屏幕侧边栏 |
| ⌘, | 打开设置 |

进入**外观与布局**，先选双栏总览、额度优先或任务专注。可以从四套组合开始，换用八组配色或输入十六进制色值。左右拖动示例圆环，观察不同背景上的文字和玻璃效果。最多保存八个本地组合，也可撤销上次套用。macOS 26 起使用系统原生液态玻璃，旧系统使用兼容材质。

<details>
<summary>查看配色组合与灯效工作室</summary>

![外观与布局中的四套组合和示例圆环](docs/images/appearance-light.png)

![灯效工作室，可在离线状态下浏览和试用键盘灯效](docs/images/lighting-studio-light.png)

</details>

## 数据、提醒与可选设备

- **额度。** Pulse 通过已登录的 Codex App Server 查询额度。任务运行时通常每 15 秒采样，空闲时每 120 秒采样。消耗速度估计需要至少五分钟连续采样。Credit 余额和重置券分开显示。使用重置券必须确认，结果不确定时可重试同次操作。
- **任务。** 异步提问时，会话可以同时处于运行中和等待回答。轮次结束只表示这次回复结束。账号 Token 总量与本机任务增量的统计范围不同，详见[用量说明](docs/usage-history.md)。
- **提醒。** 新版入口在**设置 → 提醒与通知**，v2.2.1 从**设置 → 通用与外观**进入。轮次结束提醒使用本地记录。连接权限与问题提醒会备份并合并 `~/.codex/hooks.json`，之后须在 Codex 中审阅并信任。[任务提醒](docs/task-reminders.md#中文) · [可选的 Bark 与邮件通知](docs/quota-mobile-notifications.md)
- **本地数据。** 配置、任务元数据、额度历史和灯光恢复记录保存在 `~/Library/Application Support/CodexPulse/`。历史记录不复制会话正文或登录令牌。可选推送与邮件凭据保存在钥匙串。关闭窗口后监控继续，退出应用后停止。
- **键盘。** 完整布局 Logitech G913 通过 LIGHTSPEED 或 USB 连接，启动 G HUB 并关闭板载模式。先在**设备**明确选择键盘，再启用**联动规则**。F1–F10 显示额度，数字小键盘显示任务状态。打字响应需输入监控授权。G915 尚未验证。[设备设置](docs/user-guide.md#设备与灯效)

## 体验新版源码

需要 Xcode 26 或更新版本、匹配的 SDK、Python 3.9+ 和 Node.js 22+。下面的独立预览使用示例会话和临时设置，不启动真实监控或控制键盘。

```sh
git clone https://github.com/QiushanHuang/Codex-Pulse.git
cd Codex-Pulse
python3 scripts/preview_desktop.py --build-only
open "build/desktop-preview/Codex Pulse Preview.app"
```

完整版本请运行 `python3 scripts/build_macos.py`，退出其他运行中的副本后打开 `build/Codex Pulse.app`。源码版使用本机运行时。[构建与验证](docs/building.md#中文) · [贡献指南](CONTRIBUTING.md) · [更新记录](CHANGELOG.md)

---

Created and maintained by [Qiushan (QiushanHuang)](https://github.com/QiushanHuang) · [Contributors / 贡献者](CONTRIBUTORS.md) · [MIT License](LICENSE) · [Third-party licenses / 第三方许可](THIRD_PARTY_NOTICES.md) · [↑ English](#english)
