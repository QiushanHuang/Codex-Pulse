import Foundation

extension PulseL10n {
    // Existing snapshots and queued receipts retain their original wire values.
    private static let translations: [String: String] = [
        // Window labels from existing snapshots and history.
        "5 小时": "5 hours",
        "每周": "Weekly",
        "每日": "Daily",
        "未命名任务": "Untitled task",
        // Account, usage and monitoring.
        "未发现键盘": "No keyboard found",
        "列表已更新": "Device list updated",
        "请先打开 Codex Pulse 启动监控": "Open Codex Pulse to start monitoring.",
        "正在读取额度": "Reading quota…",
        "正在读取每日用量": "Reading daily usage…",
        "服务未提供每日用量": "The service did not report daily usage.",
        "正在读取当前账号用量": "Reading usage for the current account…",
        "服务未提供额度窗口": "No quota windows were reported.",
        "账号状态变化，正在重新读取": "Account changed. Refreshing…",
        "用量历史暂不可写，请检查磁盘空间。": "Cannot save usage history. Check available disk space.",
        "暂时无法同步额度，请检查网络或 Codex 登录状态": "Unable to sync quota. Check your network and Codex sign-in.",
        "额度已重置": "Quota reset",
        "额度回升（重置或服务端调整）": "Quota increased after a reset or service adjustment",
        "起止时间无效；结束时间必须晚于开始时间。": "The end time must be later than the start time.",
        "当前账号不可用。": "The current account is unavailable.",
        "找不到 Codex CLI": "Codex CLI not found",
        "Codex App Server 已关闭": "Codex App Server stopped",
        "Codex 读取超时": "Codex request timed out",
        "本机 Codex 任务数据库不可用": "Local Codex session database unavailable",
        "Antigravity 额度格式暂不可用。": "Could not read the Antigravity quota format.",
        "Antigravity CLI 未返回额度，请检查 CLI 登录状态。": "No quota returned. Check your Antigravity CLI sign-in.",
        "Antigravity CLI 未返回额度，请在终端运行 agy 检查登录。": "No quota returned. Run agy in Terminal to check your sign-in.",
        "需要 Antigravity CLI（agy）。安装并登录后即可同步。": "Install and sign in to Antigravity CLI (agy) to sync quota.",
        "请更新 Antigravity CLI 至支持 /usage JSON 的版本（1.1.11+）。": "Update Antigravity CLI to 1.1.11 or later for /usage JSON support.",
        "Antigravity 未提供额度，请检查 CLI 登录和套餐状态。": "Check your Antigravity sign-in and plan. No quota was reported.",
        // Quota reset receipts. Preserve distinctions between rejected, pending and uncertain requests.
        "重置成功，已使用 1 次重置机会；正在刷新额度。": "Quota reset. One reset used. Refreshing quota…",
        "这次操作此前已成功完成，没有重复使用重置次数。": "This reset already succeeded. No additional reset was used.",
        "服务确认当前没有可重置的额度窗口，未执行重置。": "The service found no eligible windows. No reset was performed.",
        "当前账号没有可用重置次数。": "No resets available for this account.",
        "缺少有效确认、请求编号或账号绑定，未执行重置。": "Invalid confirmation, request ID or account. No reset was performed.",
        "另一个重置操作仍在处理，请等待其结果。": "Another reset is in progress. Wait for it to finish.",
        "请求编号所属账号不一致，未执行重置。": "The request belongs to a different account. No reset was performed.",
        "上一次操作结果尚未确认，请重试同一次操作，不能发起新的重置。": "The previous result is unconfirmed. Retry the same request before starting another reset.",
        "登录账号已变化或无法确认，请刷新后重新确认。未执行重置。": "The account changed or could not be verified. Refresh and confirm again. No reset was performed.",
        "验证期间登录账号发生变化，未执行重置。": "The account changed during verification. No reset was performed.",
        "服务未提供可用重置次数，未执行重置。": "The service did not report a reset count. No reset was performed.",
        "重置请求已提交，正在等待服务确认。": "Reset submitted. Waiting for confirmation…",
        "服务返回了未知结果；请重试同一次操作确认，勿重复发起。": "Unknown response. Retry the same request to confirm its status.",
        "连接中断，重置可能已执行。重试将沿用同一请求编号，避免重复使用次数。": "Connection lost. The reset may have succeeded. Retry with the same request ID to avoid using another reset.",
        "无法验证当前账号或重置次数，未发送重置请求。": "Could not verify the account or reset count. No request was sent.",
        // Remote and local notifications.
        "通知队列暂不可用，额度监控继续运行。": "Notifications unavailable. Quota monitoring continues.",
        "无法记录重置通知，请重新启动监控。": "Could not save the reset alert. Restart monitoring.",
        "通知队列暂不可用，请重新启动监控。": "Notification queue unavailable. Restart monitoring.",
        "通知服务已接受发送，请在手机上确认收到。": "Notification accepted. Check your phone to confirm delivery.",
        "测试已提交给通知服务，请在手机上确认收到。": "Test submitted. Check your phone to confirm delivery.",
        "测试发送失败，请检查设置、钥匙串权限或网络。": "Test failed. Check your settings, Keychain permissions and network.",
        "发送失败：请检查通知设置、钥匙串权限或网络。已停止重试。": "Delivery failed. Check settings, Keychain permissions and network. Retries stopped.",
        "发送失败：请检查通知设置、钥匙串权限或网络。稍后自动重试。": "Delivery failed. Check settings, Keychain permissions and network. Pulse will retry.",
        "请先在设置中保存推送地址或邮箱授权码": "Save the push URL or email app password in Settings first.",
        "通知凭据格式无效": "Invalid notification credentials.",
        "推送服务发生重定向，请直接填写最终 HTTPS 地址": "The push service redirected the request. Enter the final HTTPS URL.",
        "请填写完整 HTTPS Bark 推送地址（含设备密钥）": "Enter the full HTTPS Bark URL, including the device key.",
        "推送服务未确认发送成功": "The push service did not confirm delivery.",
        "请完整填写 SMTP、发件邮箱、收件邮箱及授权码": "Enter the SMTP server, sender, recipient and app password.",
        "邮件服务器拒绝收件地址": "The mail server rejected the recipient.",
        "请选择推送或邮件": "Choose push or email.",
        // LIGHTSPEED and G HUB diagnostics.
        "灯光关闭": "Lighting off",
        "灯光未启动": "Lighting inactive",
        "灯光进程已退出；请重新启动监控": "The lighting process stopped. Restart monitoring.",
        "无法确认直连灯光已归还。请退出其他灯控软件，将原键盘关机再开机，唤醒后重新查找。": "Could not confirm release. Quit other lighting apps, power-cycle the original keyboard, wake it and scan again.",
        "未找到 G913。请插入 LIGHTSPEED 接收器并切换到无线模式。": "G913 not found. Insert the LIGHTSPEED receiver and switch to wireless mode.",
        "已识别 G913 接收器，键盘未回应。请打开电源、选择 LIGHTSPEED 并轻按 Shift。": "Receiver detected. Turn on the G913, select LIGHTSPEED and press Shift.",
        "无法访问接收器。请检查 USB 连接和 macOS 设备访问权限。": "Receiver inaccessible. Check USB and macOS device permissions.",
        "G913 身份未核实，已停止直连。请唤醒原键盘后重新查找。": "G913 identity unverified. Direct mode stopped. Wake the original keyboard and scan again.",
        "检测到多台 G913。请只保留目标键盘的接收器后再试。": "Multiple G913 receivers detected. Leave only the target receiver connected and retry.",
        "当前键盘的固件或键位不匹配，未接管灯光。": "Firmware or layout mismatch. Lighting control was not taken.",
        "请退出 G HUB 或其他灯控软件后重新查找。无需卸载。": "Quit G HUB and other lighting apps, then scan again. No uninstall needed.",
        "键盘当前由其他软件控制或未在板载模式。请退出其他灯控软件，必要时将键盘关机再开机。": "Keyboard busy or onboard mode off. Quit other lighting apps and power-cycle the keyboard if necessary.",
        "已核对 G913 全尺寸键位。只临时控制灯光，保留板载模式、宏键及硬件省电设置。": "Full-size G913 layout verified. Temporary lighting preserves onboard mode, macros and power settings.",
        "直连助手不可用，请检查本机应用是否完整。": "The direct lighting helper is unavailable. Check the app installation.",
        "G913 键位不匹配": "G913 layout mismatch",
        "G913 键位表不完整": "Incomplete G913 key map",
        "灯光帧不完整，已停止直连": "Incomplete lighting frame. Direct mode stopped.",
        "直连会话已结束": "Direct session ended",
        "键盘未确认灯光指令，已停止发送。请检查连接和灯控软件。": "Lighting command unconfirmed. Transmission stopped. Check the connection and other lighting apps.",
        "G913 尚未连接": "G913 disconnected",
        "已验证 G913 完整布局；启用时检查实际键位。": "Full-size G913 supported. The actual layout is checked on activation.",
        "此型号尚未验证，请等待适配。": "This model has not been verified yet.",
        "此型号或布局尚不支持。": "Unsupported model or layout.",
        "此连接方式尚未验证，请使用 LIGHTSPEED 或有线连接。": "Unverified connection. Use LIGHTSPEED or a USB cable.",
        "设备未连接或未激活。": "Device offline or inactive.",
        "请在 G HUB 关闭板载内存模式。": "Turn off onboard memory mode in G HUB.",
        "设备标识重复，无法安全选择。": "Duplicate device ID. Selection blocked.",
        "设备标识重复，无法安全选择": "Duplicate device ID. Selection blocked.",
        "设备未提供持久标识，无法安全选择。": "Missing persistent device ID. Selection blocked.",
        "设备运行标识缺失或重复，无法安全控制。": "Runtime ID missing or duplicated. Control blocked.",
        "未知键盘": "Unknown keyboard",
        "请选择要联动的键盘": "Select a keyboard for lighting.",
        "所选键盘暂未连接；不会切换到其他设备": "Selected keyboard disconnected. Pulse will wait for the same keyboard.",
        "所选键盘不可用": "Selected keyboard unavailable",
        "此键盘型号或布局未验证": "Unverified keyboard model or layout",
        "键盘恢复记录无法识别，请检查后再开启联动": "Unrecognized recovery record. Check it before enabling lighting.",
        "键盘恢复标识无效，请检查恢复记录": "Invalid keyboard ID. Check the recovery record.",
        "原键盘尚未安全释放；请重新连接原设备并刷新": "Release not confirmed. Reconnect the original keyboard and refresh.",
        "键盘恢复记录必须是对象": "Invalid keyboard recovery record.",
        "灯效预览仍然存在；恢复记录已保留": "Lighting preview still active. Recovery record retained.",
        "G HUB 正在预览灯效；请结束预览后再开启状态灯": "End the G HUB lighting preview before enabling status lights.",
        "尚未接管键盘": "Keyboard control not acquired",
        "灯光目标与所选键盘不一致": "Lighting target does not match the selected keyboard.",
        "上次灯光发送未确认，请先恢复原键盘": "Previous frame unconfirmed. Restore the original keyboard first.",
        "等待设备发现": "Waiting for device discovery",
        "G HUB 返回的设备列表无效": "Invalid device list from G HUB",
        "设备列表已更新": "Device list updated",
        "未发现键盘，请检查 G HUB 和设备连接": "No keyboard found. Check G HUB and the connection.",
        "键盘省电设置读回与选择不一致": "Keyboard power settings do not match the selected values.",
        "G HUB 连接超时": "G HUB connection timed out",
        "G HUB 未运行": "G HUB is not running",
        "G HUB 连接断开": "Disconnected from G HUB",
        "G HUB 未连接": "G HUB disconnected",
        "G HUB 响应超时": "G HUB response timed out",
        "灯光锁文件异常，请检查 keyboard.lock": "Invalid lighting lock. Check keyboard.lock.",
        "另一个灯光脚本仍在运行；请先关闭灯光开关": "Another lighting process is running. Turn off lighting first.",
        "恢复记录必须是对象": "Invalid recovery record.",
        "键盘恢复记录损坏，已保留原文件": "Damaged recovery record. The original file was preserved.",
        "目标键盘已选择，正在准备联动": "Keyboard selected. Preparing lighting…",
        "已交回 G HUB，恢复原配置灯效": "Control returned to G HUB. Original lighting restored.",
        "G913 直连就绪，灯光由键盘控制": "G913 direct mode ready. The keyboard controls its lighting.",
        "请明确选择已连接的 G913，不会自动切换设备。": "Select the connected G913. Pulse will not switch devices automatically.",
        "后台数据过期，已停止直连灯效": "Stale monitor data. Direct lighting stopped.",
        "正在验证 G913 和灯光控制权": "Verifying the G913 and lighting control…",
        "已停止直连灯效": "Direct lighting stopped",
        "未知的键盘连接方式": "Unknown keyboard connection",
        "未知的键盘连接方式，已暂停联动": "Unknown keyboard connection. Lighting paused.",
        "请在直连键盘的联动规则中使用演示": "Use the demo in Lighting Rules for direct mode.",
        "没有待恢复的直连会话": "No direct session to restore.",
        "G HUB 已接管灯光": "G HUB controls lighting.",
        "正在切换键盘连接方式": "Switching keyboard connection…",
        "原 G HUB 灯效尚未归还，请先切回 G HUB 恢复": "Switch back to G HUB mode to restore the previous lighting.",
        "G HUB 暂不可用，等待下次发现": "G HUB unavailable. Waiting for the next scan.",
        "灯光监控已关闭": "Lighting monitor off",
        "后台数据过期，已交回 G HUB": "Stale monitor data. Control returned to G HUB.",
        "请退出其他灯控程序，将原键盘关机再开机后重新查找。": "Quit other lighting apps, power-cycle the original keyboard and scan again.",
        "原 G HUB 预览未归还，请先打开 G HUB 并切回 G HUB 模式。": "Open G HUB and switch back to G HUB mode to release its preview.",
        "G913 灯光已交还键盘": "Lighting returned to the G913.",
        "释放预览失败，请在 G HUB 关闭灯效预览；恢复记录已保留": "Release failed. End the G HUB preview. The recovery record was preserved.",
        // Live keyboard frame descriptions.
        "G913 直连": "G913 Direct",
        "满亮白光自检": "White light test",
        "重置同步快闪": "Reset flash",
        "重置收尾": "Reset glow",
        "结束绿光上涌": "Completion wave",
        "结束确认": "Turn complete",
        "等待任务": "Idle",
        "任务需要关注": "Needs attention",
        "经典外圈": "Outer Ring",
        "经典双区": "Dual Zones",
        "等距上行": "Rising Steps",
        "斜线平移": "Diagonal Sweep",
        "柔光环浪": "Soft Ring",
        "上下交叠": "Two Waves",
        "错峰潮汐": "Staggered Tide",
        "四排柔浪": "Four Waves",
        "环形心跳": "Heartbeat",
        "双区呼应": "Paired Pulse",
        "三拍律动": "Three Beats",
        "四拍轮动": "Four Beats",
        "中心涟漪": "Center Ripple",
        "双心涟漪": "Twin Ripples",
        "斜向涟漪": "Diagonal Ripple",
        "水波横移": "Drifting Ripple",
        "流星拖尾": "Comet Tail",
        "双星环绕": "Twin Orbits",
        "三道流光": "Three Trails",
        "四道星轨": "Four Orbits",
    ]

/// Match only messages emitted by Pulse. Never translate arbitrary user input,
    /// device names, account names or conversation titles.
    static func message(_ source: String) -> String {
        guard english else { return source }
        if let value = translations[source] { return value }
        if source.hasSuffix(" 分钟"), let minutes = Double(source.dropLast(3)) {
            return "\(minutes.formatted(.number.locale(locale))) min"
        }
        for (prefix, translation) in [
            ("每日用量暂不可用 · ", "Daily usage unavailable · "),
            ("额度暂不可用 · ", "Quota unavailable · "),
            ("任务状态暂不可用 · ", "Task status unavailable · "),
            ("Codex 接口错误 ", "Codex API error "),
            ("键盘布局不完整或颜色数据无效：", "Invalid key layout or color data: "),
            ("灯光省电设置未应用：", "Power settings not applied: ")
        ] where source.hasPrefix(prefix) {
            let suffix = String(source.dropFirst(prefix.count))
            return translation + (translations[suffix] ?? suffix)
        }
        if source.hasPrefix("G HUB: 协议错误") {
            return "G HUB: Protocol error" + source.dropFirst("G HUB: 协议错误".count)
        }
        if source.hasSuffix("）"), let split = source.lastIndex(of: "（"),
           let reason = translations[String(source[..<split])] {
            return "\(reason) (\(source[source.index(after: split)...].dropLast()))"
        }
        for suffix in ["额度已重置", "额度回升（重置或服务端调整）"] where source.hasSuffix(suffix) {
            let window = String(source.dropLast(suffix.count))
            let label = quotaLabel(window)
            return "\(label) · \(translations[suffix]!)"
        }
        if source.contains(" · ") {
            let demo = source.hasSuffix("（演示）")
            var parts = (demo ? String(source.dropLast(4)) : source).components(separatedBy: " · ")
            if parts.count >= 2, let last = parts.last, let translated = translations[last] {
                parts[parts.count - 1] = translated
                if parts[0] == "G913 直连" { parts[0] = "G913 Direct" }
                if parts.count == 3, parts[1].hasSuffix(" 个任务"), let count = Int(parts[1].dropLast(4)) {
                    parts[1] = count == 1 ? "1 task" : "\(count) tasks"
                }
                return parts.joined(separator: " · ") + (demo ? " (Demo)" : "")
            }
            if let last = parts.last, last.hasSuffix(" 分钟") {
                parts[parts.count-1] = message(last)
                return parts.joined(separator: " · ")
            }
        }
        return source
    }

    private static func quotaLabel(_ label: String) -> String {
        for key in ["5 小时", "每周", "每日"] where label.hasSuffix(key) {
            return String(label.dropLast(key.count)) + (translations[key] ?? key)
        }
        if label.hasSuffix(" 分钟"), let separator = label.dropLast(3).lastIndex(of: " ") {
            return String(label[...separator]) + message(String(label[label.index(after: separator)...]))
        }
        return label
    }
}
