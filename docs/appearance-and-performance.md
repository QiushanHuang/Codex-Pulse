# Codex Pulse 工作台与桌面外观

v2.3.0 开发阶段记录 · 2026-12-26 · macOS 27 / Apple Silicon

先从[外观与布局](user-guide.md#中文)选一个组合，再调整需要的部分。工作台、便签和屏幕侧边栏各有自己的用途。任务与额度的数据源、键盘接管、权限和通知发送条件独立于外观。浅深模式与低电量策略也单独保存。

## 设计决策和依据

| 用户要完成的事 | 参考产品如何处理 | 本次选择与取舍 |
| --- | --- | --- |
| 不离开当前应用，判断有没有事要处理 | [iStat Menus](https://bjango.com/mac/istatmenus/) 可以分别选择菜单栏与展开菜单的内容。[CodexBar 菜单实现](https://github.com/steipete/CodexBar/blob/main/Sources/CodexBar/StatusItemController%2BMenu.swift) 在打开时安排菜单工作，在关闭后清理 | 图标旁可选额度、任务、两者或不显示文字。展开菜单才构造入口，提供待关注筛选和额度直达。菜单不展示任务标题 |
| 迅速回到需要回答的问题 | [Linear 收件箱](https://linear.app/docs/inbox) 把按键导航、搜索和清空搜索放在同一列表。[搜索说明](https://linear.app/docs/search) 区分视图内筛选和全局搜索 | 需要回答与授权的会话排在前面。名称和 ID 搜索与状态筛选相交，计数跟随搜索。Esc 只清关键词，点击行看详情，箭头直接打开会话 |
| 既能快速选一套，也能自己调 | [Raycast Themes](https://manual.raycast.com/themes) 提供主题、色值输入和实时预览。[G HUB](https://support.logi.com/hc/en-au/articles/360023205214-How-do-I-download-and-run-a-keyboard-animation-effect-in-G-HUB) 允许浏览、筛选和稍后启用效果 | 提供 4 个整套组合、8 组配色及手动取色。文字色按背景调整明度。圆环能在预览内拖动，调整时不移动真实便签。离线灯效设计与实机发送帧分开 |
| 保留玻璃折射，又能读清任务与图表 | Apple 的[材质指南](https://developer.apple.com/design/human-interface-guidelines/materials)区分导航与内容。[自定义玻璃文档](https://developer.apple.com/documentation/swiftui/applying-liquid-glass-to-custom-views)说明同组玻璃的合成、交互和形变 | 工作台导航、布局选择器与桌面浮层使用原生玻璃。选中图标嵌入玻璃层，正文使用稳定底色。高光只响应局部鼠标事件。较早系统回退到系统材质，减少透明度时改用实色 |
| 看出数据什么时候失效 | [CodexBar 界面说明](https://github.com/steipete/CodexBar/blob/main/docs/ui.md)记录刷新失败时使用中性色呈现保留的用量 | 暂停或过期时菜单栏与小圆环隐藏实时读数，工作台仍可查带时间的旧值。有效的 0 保留。选中的额度窗口缺数据时图表留空，切账号不会借用上一账号的历史 |
| 后台保持响应，减少无效更新 | [Stats 读取组件](https://github.com/exelban/stats/blob/master/Kit/module/reader.swift)可暂停预览相关工作。Apple 的[窗口可见性指引](https://developer.apple.com/library/archive/documentation/Performance/Conceptual/power_efficiency_guidelines_osx/WorkWhenVisible.html)与[SwiftUI 性能案例](https://developer.apple.com/videos/play/wwdc2025/306/)分别关注隐藏工作和重复布局 | 文件事件触发读取，保留心跳和超时判断。隐藏窗口停止时段查询和通知状态刷新。键帽用单个画布绘制，交互按钮保持独立。预设一次应用，滑块实时预览、合并写入 |

产品手册说明公开交互。实现判断限于链接中的源码和本项目代码，未测量其他产品的耗电。

## 本机验证与边界

基线为本次优化前的开发版，已包含部分未发布功能，与公开的 v2.2.1 有差异。下表均用示例数据，计时来自中途候选版。Swift 计时交错各跑 3 轮，取各轮中位数的中位数。不同负载不能相加。

| 场景 | 改前 | 优化后 | 保留的行为 |
| --- | ---: | ---: | --- |
| 120 个连续圆环直径输入，设置文件替换次数 | 120 | 1 | 每个刻度即时显示，最后为 160 点 |
| 100 次相同快照刷新 | 48.40 ms | 7.08 ms | 仍检查过期状态 |
| 56 天账号数据，日、周、月汇总各 100 次 | 1,585.54 ms | 15.97 ms | 汇总校验值相同，测试覆盖缺失、重复、跨年、夏令时与溢出 |
| 110 键读取 1,000 帧 RGB | 23.32 ms | 5.33 ms | 同样的颜色校验值 |
| 30 个会话、240 次稳定唤醒，快照写入 | 240 | 32 | 活跃对照每秒有真实更新时，两版均写 240 次 |
| 同一稳定场景，任务历史 SQL | 14,880 | 240 | 对照快照和历史内容一致，心跳时间单独比较 |
| 10 秒内触发一次 2.4 秒涟漪，高频周期 | 125 | 38 | 热图和足迹保留 8 秒，提醒策略独立 |

在另一次原生工作台回放中，窗口可见计数为 0/40。仅更新时间时，4 秒内的进程 CPU 时间中位数由 512 ms 降至约 7 ms。连续改变任务数字时由 487 ms 增至 535 ms。随后缩小了导航、额度区和任务行的重绘范围，未重新测量最终版。该样本不能代表可见窗口的帧率。内核的[进程资源计数](https://github.com/apple-oss-distributions/xnu/blob/main/osfmk/kern/bsd_kern.c)和[整机耗电](https://developer.apple.com/documentation/xcode/measuring-your-app-s-power-use-with-power-profiler)口径不同。未测电池续航、整机瓦数或实际键盘。

使用[本地构建与验证入口](building.md)可检查 Swift、Python 和 Node 测试。合成预览包含独立窗口、切页与搜索、玻璃圆环拖动、侧边栏停靠失败回退和冷启动。完整源码版与已安装版本共享监控数据目录，避免同时启动两份。预览版使用独立临时设置，不会覆盖正式配置。
