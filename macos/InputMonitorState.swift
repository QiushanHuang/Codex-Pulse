import Foundation

struct InputMonitorState {
    static func status(requested: Bool, preflight: Bool, tapActive: Bool) -> String {
        if !requested { return L("全局按键交互未开启", "Global key response is off") }
        if tapActive { return L("普通按键交互已开启", "Key response is active") }
        return preflight
            ? L("输入监听创建失败", "Couldn’t start the input listener")
            : L("系统未允许创建按键监听，请重新确认输入监控权限", "macOS blocked the input listener. Check Input Monitoring permissions.")
    }

    static func assess(requested: Bool, preflight: Bool, tapActive: Bool, continuity: String) -> InputAssessment {
        if !requested { return InputAssessment(code: "disabled") }
        if tapActive { return InputAssessment(code: "verified") }
        if preflight { return InputAssessment(code: "listener_failed") }
        return InputAssessment(code: continuity == "changed" ? "signature_changed_denied" : "permission_required")
    }
}

struct InputAssessment {
    let code: String
    var needsPermission: Bool { code == "signature_changed_denied" || code == "permission_required" }
    var title: String {
        switch code {
        case "disabled": return L("按键交互未运行 · 授权未实测", "Key response off · Permission untested")
        case "verified": return L("输入监控可用 · 监听已验证", "Input Monitoring available · Listener verified")
        case "listener_failed": return L("权限预检通过 · 监听创建失败", "Permission check passed · Listener failed to start")
        case "signature_changed_denied": return L("签名已变化 · 输入监控未生效", "Signature changed · Input Monitoring unavailable")
        default: return L("输入监控未获准", "Input Monitoring permission required")
        }
    }
    var guidance: String {
        switch code {
        case "disabled":
            return L("启用灯光、交互预设和响应普通键盘输入后验证。", "To verify access, enable lighting, select a reactive preset and turn on key response.")
        case "verified":
            return L("按普通按键后确认接收计数增加；安全输入模式可能暂时阻止事件。", "Press a regular key and check whether the count increases. Secure Input can temporarily block events.")
        case "listener_failed":
            return L("先点重新检查；仍失败时退出并重新打开本 app。此状态不能确定为授权失效。", "Click Check again. If it still fails, quit and reopen Pulse. The listener can fail even with permission.")
        default:
            return L("在系统设置 → 隐私与安全性 → 输入监控中开启 Codex Pulse，再退出并重新打开。若已开启仍失败，移除列表中的旧条目，用 ＋ 添加下方当前 app，开启后重新打开。", "Enable Codex Pulse in System Settings → Privacy & Security → Input Monitoring, then quit and reopen Pulse. If it’s already enabled and still fails, remove the old entry and use + to add the app shown below. Enable it and reopen Pulse.")
        }
    }
}
