import Foundation
import Observation

@main struct LocalizationTests {
    static func main() throws {
        precondition(PulseLanguage(configuration: [:]) == .system)
        precondition(PulseLanguage(configuration: ["language": "legacy"]) == .system)
        for code in ["zh", "zh_CN", "zh-Hans-CN", "zh-Hant-TW"] {
            precondition(PulseLanguage.system.resolved(preferred: [code]) == .chinese)
        }
        precondition(PulseLanguage.system.resolved(preferred: ["en-US", "zh-Hans"]) == .english)
        precondition(PulseLanguage.system.resolved(preferred: ["de"]) == .english)
        precondition(PulseLanguage.chinese.resolved(preferred: ["en"]) == .chinese)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at: dir)}
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        precondition(PulseLanguage.saved(in:dir) == .system)
        try Data(#"{"language":"en","future":true}"#.utf8).write(to:dir.appendingPathComponent("config.json"))
        PulseL10n.use(.saved(in:dir))
        precondition(PulseL10n.english && PulseL10n.locale.identifier.hasPrefix("en"))
        precondition(L("标题", "Title") == "Title" && PulseL10n.taskStatus("waiting_input") == "Needs input")
        precondition(PulseL10n.message("Codex · 5 小时") == "Codex · 5 hours")
        precondition(PulseL10n.message("Codex · 每周") == "Codex · Weekly")
        precondition(PulseL10n.message("Codex 5 小时额度已重置") == "Codex 5 hours · Quota reset")
        precondition(PulseL10n.message("Codex · 120 分钟") == "Codex · 120 min")
        precondition(PulseL10n.message("任务状态暂不可用 · TimeoutError") == "Task status unavailable · TimeoutError")
        precondition(PulseL10n.message("G913 直连 · 1 个任务 · 流星拖尾（演示）") == "G913 Direct · 1 task · Comet Tail (Demo)")
        precondition(PulseL10n.message("工作室 · 自定义设备") == "工作室 · 自定义设备")
        precondition(PulseL10n.message("发送失败：请检查通知设置、钥匙串权限或网络。已停止重试。（OSError）").contains("Retries stopped. (OSError)"))
        PulseL10n.use(.chinese)
        precondition(PulseL10n.taskStatus("waiting_input") == "等待回答")
        precondition(PulseL10n.message("Codex · 5 小时") == "Codex · 5 小时")
        print("PASS: language selection, saved configuration and localized service messages")
    }
}
