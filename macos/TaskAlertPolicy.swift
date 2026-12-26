import Foundation

enum NotificationDelivery:String,CaseIterable,Identifiable {
    case cards,system,both,off
    var id:String {rawValue}
    var label:String {
        switch self {
        case .cards:return L("Pulse 卡片", "Pulse cards")
        case .system:return L("macOS 通知", "macOS notifications")
        case .both:return L("同时显示", "Both")
        case .off:return L("关闭", "Off")
        }
    }
    var detail:String {
        switch self {
        case .cards:return L("Pulse 卡片会从屏幕侧边滑入，点击可打开对应任务。", "Pulse cards slide in from the screen edge. Click a card to open its task.")
        case .system:return L("macOS 显示系统横幅，并将提醒保存在通知中心。", "macOS shows a banner and keeps the alert in Notification Center.")
        case .both:return L("同时显示 macOS 系统通知和 Pulse 侧边卡片。", "Show both macOS notifications and Pulse cards.")
        case .off:return L("关闭弹出提醒和提示音，任务状态仍会显示在任务列表中。", "Mute sounds and hide pop-up alerts. Task status stays visible in the list.")
        }
    }
}

enum ReminderSound:String,CaseIterable,Identifiable,Codable {
    case silent, glass="Glass", hero="Hero", ping="Ping", morse="Morse", basso="Basso", sosumi="Sosumi"
    case tink="Tink", pop="Pop", purr="Purr", submarine="Submarine", bottle="Bottle", blow="Blow", frog="Frog", funk="Funk"
    var id:String {rawValue}
    var label:String {
        switch self {
        case .silent:return L("静音", "Silent")
        case .glass:return L("清脆 · Glass", rawValue)
        case .hero:return L("凯旋 · Hero", rawValue)
        case .ping:return L("叮咚 · Ping", rawValue)
        case .morse:return L("电报码 · Morse", rawValue)
        case .basso:return L("低鸣 · Basso", rawValue)
        case .sosumi:return L("警示 · Sosumi", rawValue)
        case .tink:return L("轻铃 · Tink", rawValue)
        case .pop:return L("气泡 · Pop", rawValue)
        case .purr:return L("轻颤 · Purr", rawValue)
        case .submarine:return L("声呐 · Submarine", rawValue)
        case .bottle:return L("瓶音 · Bottle", rawValue)
        case .blow:return L("吹奏 · Blow", rawValue)
        case .frog:return L("蛙鸣 · Frog", rawValue)
        case .funk:return L("节拍 · Funk", rawValue)
        }
    }
    var path:String? {self == .silent ? nil:"/System/Library/Sounds/\(rawValue).aiff"}
}

enum ReminderEvent:String,CaseIterable,Identifiable {
    case completed, waitingInput="waiting_input", waitingApproval="waiting_approval", failed, interrupted, reset
    var id:String {rawValue}
    var label:String {
        switch self {
        case .completed:return L("轮次完成", "Turn complete")
        case .waitingInput:return L("需要回答", "Needs input")
        case .waitingApproval:return L("等待审批", "Needs approval")
        case .failed:return L("任务失败", "Task failed")
        case .interrupted:return L("任务中断", "Task interrupted")
        case .reset:return L("额度重置", "Quota reset")
        }
    }
    var defaultSound:ReminderSound {
        switch self {
        case .completed:return .glass
        case .waitingInput:return .ping
        case .waitingApproval:return .morse
        case .failed:return .basso
        case .interrupted:return .sosumi
        case .reset:return .hero
        }
    }
    var priority:Int {
        switch self {
        case .failed:return 6
        case .waitingApproval:return 5
        case .waitingInput:return 4
        case .interrupted:return 3
        case .reset:return 2
        case .completed:return 1
        }
    }
}

struct NotificationPreferences:Codable,Equatable {
    var systemEnabled=true
    var cardsEnabled=true
    var soundEnabled=false
    var soundSelections:[String:String]=[:]
    init(_ values:[String:Any]=[:]) {
        systemEnabled=values["systemEnabled"] as? Bool ?? true
        cardsEnabled=values["cardsEnabled"] as? Bool ?? true
        soundEnabled=values["soundEnabled"] as? Bool ?? false
        let selections=values["soundSelections"] as? [String:String] ?? [:]
        for event in ReminderEvent.allCases {
            soundSelections[event.rawValue]=(selections[event.rawValue].flatMap(ReminderSound.init(rawValue:)) ?? event.defaultSound).rawValue
        }
    }
    init(from decoder:Decoder) throws {
        let values=try decoder.container(keyedBy:CodingKeys.self)
        self.init(["systemEnabled":try values.decodeIfPresent(Bool.self,forKey:.systemEnabled) ?? true,
                   "cardsEnabled":try values.decodeIfPresent(Bool.self,forKey:.cardsEnabled) ?? true,
                   "soundEnabled":try values.decodeIfPresent(Bool.self,forKey:.soundEnabled) ?? false,
                   "soundSelections":try values.decodeIfPresent([String:String].self,forKey:.soundSelections) ?? [:]])
    }
    func sound(for event:ReminderEvent)->ReminderSound {
        soundSelections[event.rawValue].flatMap(ReminderSound.init(rawValue:)) ?? event.defaultSound
    }
    func soundCandidate(in alerts:[TaskAlert])->ReminderSound? {
        guard soundForReminders else{return nil}
        return alerts.compactMap {alert -> ReminderEvent? in
            guard let event=ReminderEvent(rawValue:alert.kind),sound(for:event) != .silent else{return nil}
            return event
        }.max(by:{$0.priority<$1.priority}).map {sound(for:$0)}
    }
    var delivery:NotificationDelivery {
        get {systemEnabled ? (cardsEnabled ? .both:.system):(cardsEnabled ? .cards:.off)}
        set {systemEnabled=newValue == .system || newValue == .both;cardsEnabled=newValue == .cards || newValue == .both}
    }
    var soundForReminders:Bool {soundEnabled && delivery != .off}
    var dictionary:[String:Any] {["systemEnabled":systemEnabled,"cardsEnabled":cardsEnabled,"soundEnabled":soundEnabled,"soundSelections":soundSelections]}
}
struct TaskAlert:Equatable,Identifiable {
    let id:String
    let taskID:String
    let kind:String
    let at:Double
    let title:String
    var heading:String {
        ["completed":L("轮次已完成", "Turn complete"),"waiting_approval":L("需要你授权", "Approval needed"),"waiting_input":L("需要你回答", "Input needed"),
         "failed":L("任务失败", "Task failed"),"interrupted":L("任务已中断", "Task interrupted"),"reset":L("额度已重置", "Quota reset")][kind] ?? L("任务状态更新", "Task update")
    }
    var detail:String {kind=="reset" ? L("服务端已确认额度重置", "The service confirmed the quota reset."):kind=="completed" ? L("点击查看结果 · 轮次结束不代表目标已验收", "Click to review the result. The task may still need work."):L("点击打开任务并处理", "Click to open the task in Codex.")}
    var symbol:String {
        kind=="reset" ? "arrow.clockwise.circle.fill":kind=="completed" ? "checkmark.circle.fill":kind=="waiting_approval" ? "lock.shield.fill":
        kind=="waiting_input" ? "bubble.left.and.bubble.right.fill":"exclamationmark.circle.fill"
    }
    func resolved(taskStatus:String?)->Bool {!taskID.isEmpty && kind.hasPrefix("waiting_") && taskStatus != kind}
}
struct TaskAlertPolicy {
    private var initialized=false
    private var seen:[String]=[]
    mutating func consume(_ alerts:[TaskAlert],now:Double)->[TaskAlert] {
        let prior=Set(seen)
        let fresh=alerts.filter {
            let waiting=$0.kind.hasPrefix("waiting_")
            return (initialized || waiting) && !prior.contains($0.id) && $0.at.isFinite && 0<=now-$0.at && now-$0.at<(waiting ? 86400:120)
        }
        initialized=true
        seen=Array((seen+alerts.map(\.id).filter{!prior.contains($0)}).suffix(256))
        return fresh
    }
}

struct TaskSoundPolicy {
    private var lastPlayed:TimeInterval?
    mutating func consume(enabled:Bool,at:TimeInterval)->Bool {
        guard enabled,at.isFinite,lastPlayed.map({at-$0>=0.8}) ?? true else{return false}
        lastPlayed=at;return true
    }
}
