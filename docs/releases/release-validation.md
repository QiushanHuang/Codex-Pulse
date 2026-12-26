# v2.4.0 validation · 双语版验证记录

2026-12-26 · 2.4.0 (22) · Apple Silicon · macOS 27.0.1 · Xcode 27.3

- Exercised the native language menu with temporary settings and verified English, Simplified Chinese and system selection, persisted preferences, stable device settings, unchanged titles and the active page.
- Rendered 48 native previews across both languages, including all six workbench pages, all six settings categories, compact desktop surfaces and light and dark overviews. Checked all 48 lighting presets, palettes, intensity profiles and zones for English display names and bilingual search.
- Passed 153 Python tests, 104 Node tests and 25 Swift suites. A mock helper could record STOP before the worker released its lock. The test now checks release only after the worker confirms the provider change. Both the lock and the recovery record must be gone.
- Verified reset notices in a simulated delivery queue. No push or email was sent. Widget language resolution and task labels were checked in code. WidgetKit controls when live widgets update.
- These checks do not cover all firmware, macOS versions or third-party messages. User-entered content, identifiers, previously delivered alerts and CLI diagnostics can remain in their original language.

使用模拟数据验证了语言菜单、偏好保存、系统语言选择、界面刷新和原始任务标题保留。两种语言共渲染 48 份原生界面预览，覆盖工作台和设置的全部主要页面、桌面小窗和明暗两种总览。检查了 48 个灯效预设的显示与跨语言搜索。提醒使用模拟发送，未发送真实推送或邮件。小组件的实际刷新时间由 macOS 决定。

[Release notes · 更新说明](v2.4.0.md)

---

# v2.3.0 validation · 验证记录

2026-12-26 · 2.3.0 (21) · Apple Silicon · macOS 27.0.1 · Xcode 27.3

| Check | Observed result |
| --- | --- |
| Display routing | Preview menu actions moved a 64 pt ring, edge entry and details onto each of four connected displays. Layout included a negative horizontal origin, a display above the primary, and two portrait displays. The saved follow-primary choice stayed intact. |
| Full-screen return | The isolated workbench entered native full screen on the primary display. Both companion windows were visible on the active Space. Closing it kept the ring frame, pin and enabled sidebar. The Mac shared Spaces across displays. |
| Navigation and formatting | Synthetic sessions exercised filtering, whole-row paging, sort reset, Token comparison, three layouts and independent decimal settings. Native desktop checks covered drag, dock, failure recovery, auto-hide and cold launch. |
| Offline checks | 151 Python tests, 104 Node tests and 24 native Swift suites passed. The protocol tests use a simulated receiver. |
| Banner | The illustrated 1540 × 280 GIF loops every 13.44 s. Decoded first and final frames are identical. The README links to a still. |

The screen checks dispatch the app's own menu actions with the selected display, without injecting global pointer events. They do not establish behavior for every window manager, protected full-screen app or independent-Spaces configuration. macOS 14 is the build target. Clean-machine first launch, Intel builds, every keyboard firmware and battery life were not tested.

四块已连接的显示器分别通过了原生菜单动作、便签、侧边栏和工作台关闭验证。用独立预览在主屏进入一次系统全屏并关闭，核对了当前桌面、圆环位置、置顶和侧边入口。此次显示器共用桌面空间，未覆盖每台显示器使用独立空间的系统配置。测试使用临时偏好和示例会话，没有注入全局鼠标事件。硬件协议回归使用模拟接收器。

For the exact downloads and checksums see the [v2.3.0 release](https://github.com/QiushanHuang/Codex-Pulse/releases/tag/v2.3.0). The public build uses ad-hoc signing and is not Apple-notarized.

---

# v2.1.2 validation

Checked on 2026-09-20, Apple Silicon, macOS 27.0. The declared deployment target is
macOS 14.0; that is not a claim of testing on macOS 14.

| Scope | Result |
| --- | --- |
| Python regression suite | 34 tests passed, including discovery of Codex.app without shell PATH |
| JavaScript regression suite | 85 tests passed; no hardware scripts executed |
| Native Swift | 14 suites passed: runtime paths, catalog, JavaScriptCore, configuration, diagram, input status, signatures, menu bar, pagination, sticky metrics/windows, trend rendering, window coordination and workbench state |
| App | Optimized arm64 build with CLT / MacOSX26.5.sdk; strict deep code-signature verification passed |
| Widget | Fresh Xcode extension build; app/extension versions both 2.1.2 |
| Packaged backend | Bundled Python imports and backend imports, 48-preset JavaScript engine and Node WebSocket passed |
| Relocation | Extracted app in a path containing spaces and Chinese characters; both runtimes launched using the app's resolver with PATH restricted to `/usr/bin:/bin` |
| Dynamic libraries | 11 runtime Mach-O files inspected; library dependencies are system or bundle-relative (self install IDs are not dependencies) |
| Packaging | ZIP extraction/seal and DMG integrity checked; hashes and runtime manifest included |
| Documentation | Same-page language anchors, staged local links and synthetic preview images checked |
| Attribution | Qiushan / QiushanHuang; GitHub-linked noreply author identity; original artwork MIT licensed |

The runtime-path regression was observed failing before the resolver change; the
Codex.app discovery regression was also observed failing before its fix. The new
Swift runner initially omitted dependencies and one output-directory argument; those
runner issues were corrected without weakening the underlying assertions.

Upstream license files are retained verbatim. reStructuredText heading underlines
can resemble conflict markers to `git diff --check`; these are upstream formatting,
not merge conflicts. Project-source whitespace checks exclude third-party notices.

The host's installed app, real account data, keyboard state and privacy settings were
not changed for release validation. The relocated backend probes do not query the
account service or take keyboard control. UI previews use synthetic fixture data.
No claim is made of clean-machine first launch, notarization, macOS 14/Intel runtime
acceptance, new physical keyboard tests, or long-term power measurements.

## 中文

在 Apple Silicon / macOS 27.0 上检查：34 项 Python、85 项 Node、14 组原生 Swift 通过；
优化构建、全新小组件、严格签名、解压后中文/空格路径、无 Homebrew 的内置运行时、
动态库依赖和 DMG 完整性均已检查。运行时路径及 Codex.app 发现回归先观察失败再修复。

未改变已安装应用、真实账户数据、键盘状态或系统权限；展示图使用模拟数据。
macOS 14 是部署目标，不代表已在该系统实测；未做全新机器首次打开、公证、Intel、
新一轮实体键盘或长期耗电验证。签名为 ad-hoc。
