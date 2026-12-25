# Codex Pulse · 工作台与桌面外观更新

[English](#english) · [操作指南](../user-guide.md#中文) · [更新记录](../../CHANGELOG.md)

**2026-12-26 · main 分支，尚未打包发布。** 以下是相对 v2.2.1 的源码变化。[稳定版下载](https://github.com/QiushanHuang/Codex-Pulse/releases/tag/v2.2.1)保持不变。

## 先试这三件事

1. **选择总览布局。** 用总览右上角的三个按钮切换双栏总览、额度优先和任务专注。额度优先把两个额度窗口并排放在顶部，任务专注只留下会话列表。
2. **试一套桌面配色。** 在「外观与布局」选晨露、潮汐、暮霞或墨迹。可换用八组配色或自定主色与辅助色，调整导航、圆角、会话间距和趋势显示。拖动示例圆环可对照不同底色。最多保存八个组合，替换需确认，可撤销上一次套用。
3. **让状态常驻。** 横条便签同时显示 5 小时、每周额度与任务状态。菜单栏图标旁可选择显示额度、任务计数或两者。展开菜单即可进入需要关注的会话，菜单中不展示任务标题。

![额度优先布局，使用示例数据](../images/quota-first-dark.png)

## 操作与数据

- **任务**优先列出等待授权和回答的会话。⌘F 搜索标题或 ID，Esc 保留状态筛选并清除关键词，⌘O 或双击返回 Codex。异步问题可能同时计入运行中和需要关注。
- **额度与用量**支持按账号日期和本机任务增量分别查看。切换账号、任务或自定义时间范围后，历史图表不沿用无关数据。指定窗口缺失时留空，真实的零值保留。
- **侧边栏**可悬停查看来源详情，单击查看总览、横排或竖排圆环、额度条。暂停或数据过期时，迷你环与菜单栏不再显示旧的实时读数。停靠无法保存时保留便签。
- **可选额度来源**默认关闭。已有登录的 Antigravity CLI（`agy` 1.1.11 或更新版本）可在「设置 → 通用」启用。仅展示 CLI 实际返回的模型分组与额度窗口。
- **灯效工作室**可离线浏览预设。设计预览和实机发送帧分开显示。热图与足迹固定衰减 8 秒，其他交互效果按设置的响应时间收尾。

## 更新前须知

| 原来的入口或行为 | 当前源码 |
| --- | --- |
| 通用与外观中的任务提醒和额度重置通知 | 设置 → 提醒与通知 |
| 外观、布局与桌面显示混在同一页 | 工作台 → 外观与布局。便签、侧边栏、材质与圆环、位置与显示器在设置 → 便签与侧边栏 |
| 打开应用后偶尔没有窗口 | 仅在首次启动未出现窗口时尝试恢复一次，保留用户主动关闭、最小化或隐藏的选择 |

macOS 26 起使用原生液态玻璃。旧系统使用兼容材质。系统“减少透明度”和“减少动态效果”优先，低电量模式默认暂停额外动效。套用外观组合不会切换设备、通知、数据源、显示器或置顶状态。

文件事件会合并处理，滑块先预览再保存，隐藏窗口暂停时段查询。合成数据下重复写入减少。一次窗口不可见的连续更新回放中，CPU 时间中位数增加约 10%，随后调整了重绘范围，未复测最终版。没有整机续航结论。详见[验证范围与对照数据](../appearance-and-performance.md)。

[从源码体验](../../README.md#体验新版源码)时可先打开独立预览。完整应用与旧版共用数据目录，运行前请退出另一份 Pulse。切换签名身份后可能需要重新授权输入监控。

---

<a id="english"></a>

## Workbench and desktop customization

**December 26, 2026 · Unreleased on main.** These source changes follow v2.2.1. The [stable DMG and ZIP](https://github.com/QiushanHuang/Codex-Pulse/releases/tag/v2.2.1) remain unchanged.

### What to try

1. Switch between **Balanced**, **Quota First** and **Task Focus** from Overview. Quota First places both windows at the top. Task Focus keeps the session list front and center.
2. Open **外观与布局** (Appearance & Layout). Start with one of four combinations, choose one of eight palettes or enter two custom hex colors. Adjust navigation, density, corner radius and visible sections. Drag the sample ring to check contrast. Save up to eight combinations. Replacing a saved combination requires confirmation.
3. Choose the **Strip** sticky card to see five-hour and weekly quota alongside activity. Add a percentage or task counts to the menu bar. The menu opens the attention filter without exposing task titles.

### Changes to existing workflows

- **Tasks** prioritizes questions and approval requests. Use ⌘F to search, Esc to clear only the query, and ⌘O or a double-click to open a session. An asynchronous question can also count as running.
- **Usage** keeps the last graph during a refresh of the same rolling period. Switching accounts, task filters or custom dates clears incompatible results. Missing windows stay empty and confirmed zeroes remain visible.
- **Desktop** offers an overview, horizontal or vertical rings, and quota bars. A failed dock operation leaves the sticky card available. Stale or paused readings no longer appear live in the mini ring or menu bar.
- **Optional Antigravity quotas** require an existing signed-in `agy` CLI, version 1.1.11 or newer. Enable this under **设置 → 通用** (Settings → General). It is off by default.
- **Notifications** moved from General & Appearance to **设置 → 提醒与通知**. Desktop controls are grouped under **设置 → 便签与侧边栏**. Applying a look leaves hardware selection, notifications, data sources, display and pinning intact.
- **Lighting** separates offline designs from frames sent to hardware. Heat and trail effects have a fixed eight-second decay. Other reactive effects stop high-frequency updates when their response ends.

Native Liquid Glass requires macOS 26 or later. Earlier systems use a fallback. Reduce Transparency and Reduce Motion take precedence. Low Power Mode pauses extra effects by default.

The app coalesces file events and slider writes, pauses hidden history queries and attempts one recovery if launch presents no window. Synthetic tests showed fewer writes. In one occluded-window replay, median CPU time increased about 10% during continuous changes. Rendering was adjusted afterward without a final rerun. Battery life and physical keyboard behavior remain unmeasured. [Validation details](../appearance-and-performance.md) · [Source preview](../../README.md#try-the-source-preview)

Quit any other copy before starting the full build. A change of signing identity can require new Input Monitoring permission.
