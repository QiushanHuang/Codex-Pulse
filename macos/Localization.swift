import Foundation
import Observation

/// Stable values shared by the app, widget and notification worker.
/// Do not store translated labels or infer a language from the user's task titles.
enum PulseLanguage: String, CaseIterable, Identifiable {
    case system
    case chinese = "zh-Hans"
    case english = "en"
    var id: String { rawValue }

    init(configuration: [String: Any]) {
        self = PulseLanguage(rawValue: configuration["language"] as? String ?? "") ?? .system
    }

    func resolved(preferred: [String]) -> PulseLanguage {
        guard self == .system else { return self }
        return preferred.first?.lowercased().split(whereSeparator: { "-_".contains($0) }).first == "zh" ? .chinese : .english
    }

    var title: String {
        switch self {
        case .system: return L("跟随系统", "Follow System")
        case .chinese: return "简体中文"
        case .english: return "English"
        }
    }

    static var workerEnvironment: [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["PULSE_SYSTEM_LANGUAGE"] = system.resolved(preferred: Locale.preferredLanguages).rawValue
        return env
    }

    static func saved(in directory: URL) -> PulseLanguage {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent("config.json")),
              let settings = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return .system }
        return PulseLanguage(configuration: settings)
    }
}

/// Reading the active language during body evaluation registers an observation
/// even in an equatable row or in a separate NSHostingView. Keep window state intact.
@Observable private final class LanguageState {
    var active: PulseLanguage = .chinese
}

enum PulseL10n {
    private static let state = LanguageState()
    static var english: Bool { state.active == .english }
    static var locale: Locale { english ? Locale(identifier: "en_US") : Locale(identifier: "zh_CN") }

    static func use(_ language: PulseLanguage) {
        let next = language.resolved(preferred: Locale.preferredLanguages)
        if state.active != next { state.active = next }
    }

    static func taskStatus(_ status: String) -> String {
        switch status {
        case "active": return L("运行中", "Running")
        case "completed": return L("轮次结束", "Turn ended")
        case "waiting_input": return L("等待回答", "Needs input")
        case "waiting_approval": return L("等待授权", "Needs approval")
        case "interrupted": return L("已中断", "Interrupted")
        case "failed": return L("失败", "Failed")
        default: return L("待确认", "Unconfirmed")
        }
    }
}

/// Only evaluate interpolations for the language that will be displayed.
func L(_ chinese: @autoclosure () -> String, _ english: @autoclosure () -> String) -> String {
    PulseL10n.english ? english() : chinese()
}
