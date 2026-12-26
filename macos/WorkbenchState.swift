import SwiftUI
import Foundation

enum WorkbenchRoute: String, CaseIterable, Identifiable {
    case overview, tasks, quota, devices, rules, studio
    var id: String { rawValue }
    var shortcut: String { String((Self.allCases.firstIndex(of: self) ?? 0) + 1) }
    var title: String {
        switch self {
        case .overview: return "总览"
        case .tasks: return "任务"
        case .quota: return "额度与用量"
        case .devices: return "设备"
        case .rules: return "联动规则"
        case .studio: return "灯效工作室"
        }
    }
    var symbol: String {
        switch self {
        case .overview: return "house"
        case .tasks: return "list.bullet.rectangle"
        case .quota: return "chart.xyaxis.line"
        case .devices: return "keyboard"
        case .rules: return "link"
        case .studio: return "lightbulb"
        }
    }
}

enum PulseAppearance: String, CaseIterable, Identifiable, Codable {
    case system, light, dark
    var id: String { rawValue }
    var title: String { self == .system ? "跟随系统" : self == .light ? "浅色" : "深色" }
    var symbol: String { self == .system ? "desktopcomputer" : self == .light ? "sun.max" : "moon" }
    var preferredScheme: ColorScheme? { self == .system ? nil : self == .light ? .light : .dark }
}

enum TaskStatusFilter: String, CaseIterable, Identifiable {
    case all, active, attention, completed
    var id: String { rawValue }
    var title: String { self == .all ? "全部" : self == .active ? "运行中" : self == .attention ? "需要关注" : "轮次结束" }

    func matches(_ task: PulseTask) -> Bool {
        switch self {
        case .all: return true
        case .active: return task.status == "active" || task.isRunning == true
        case .attention: return task.status != "active" && task.status != "completed"
        case .completed: return task.status == "completed"
        }
    }
}

enum TaskSortOrder:String,CaseIterable,Identifiable {
    case activity,tokensDescending,tokensAscending
    var id:String {rawValue}
    var title:String {
        switch self {
        case .activity:return "状态与最近活动"
        case .tokensDescending:return "Token 从高到低"
        case .tokensAscending:return "Token 从低到高"
        }
    }
}

struct TaskTokenComparison {
    let maximum: Int?
    let knownCount: Int
    let missingCount: Int
    init(tasks: [PulseTask]) {
        let totals = tasks.compactMap(\.comparableTokens)
        maximum = totals.max()
        knownCount = totals.count
        missingCount = tasks.count - totals.count
    }
    func fraction(for task:PulseTask)->Double? {
        guard let tokens=task.comparableTokens,let maximum else {return nil}
        return maximum>0 ? min(1,Double(tokens)/Double(maximum)):0
    }
}

enum WorkbenchTasks {
    static func overview(_ tasks: [PulseTask]) -> [PulseTask] {
        func priority(_ task: PulseTask) -> Int {
            if task.status == "waiting_input" || task.status == "waiting_approval" { return 0 }
            if task.status == "failed" || task.status == "interrupted" { return 1 }
            if TaskStatusFilter.active.matches(task) { return 2 }
            return 3
        }
        return tasks.sorted { (priority($0), -$0.at, $0.id) < (priority($1), -$1.at, $1.id) }
    }

    static func matching(_ tasks: [PulseTask], query: String) -> [PulseTask] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return tasks }
        return tasks.filter { $0.title.localizedCaseInsensitiveContains(needle) || $0.id.localizedCaseInsensitiveContains(needle) }
    }

    static func filtered(_ tasks: [PulseTask], query: String = "", filter: TaskStatusFilter = .all, sort:TaskSortOrder = .activity) -> [PulseTask] {
        func priority(_ task: PulseTask) -> Int {
            if task.status == "waiting_input" || task.status == "waiting_approval" { return 0 }
            return task.status == "active" ? 1 : task.status == "completed" ? 3 : 2
        }
        return matching(tasks, query: query).filter(filter.matches).sorted { lhs, rhs in
            if sort == .activity {
                if priority(lhs) != priority(rhs) { return priority(lhs) < priority(rhs) }
            } else {
                let a=lhs.comparableTokens,b=rhs.comparableTokens
                if (a == nil) != (b == nil) {return a != nil}
                if let a,let b,a != b {return sort == .tokensDescending ? a>b:a<b}
            }
            if lhs.at != rhs.at { return lhs.at > rhs.at }
            return lhs.id < rhs.id
        }
    }
    static func taskURL(for task: PulseTask) -> URL? {
        guard let uuid = UUID(uuidString: task.id), uuid.uuidString.lowercased() == task.id.lowercased() else { return nil }
        return URL(string: "codex://threads/\(task.id)")
    }
}

/// Divide the available viewport into complete rows. Page steps overlap
/// at the end so the final page never scrolls into an empty region.
struct OverviewViewport {
    let capacity: Int
    let rowHeight: CGFloat
    private let count: Int

    init(height: CGFloat, compact: Bool, count: Int) {
        self.count = count
        let safeHeight = height.isFinite ? max(0, height) : 0
        let minimum: CGFloat = compact ? 44 : 52
        capacity = max(1, Int(min(CGFloat(max(1, count)), safeHeight / minimum)))
        rowHeight = max(minimum, safeHeight / CGFloat(capacity))
    }

    func start(_ offset: Int) -> Int { max(0, min(count - capacity, offset)) }
}

enum OverviewOrder: String, CaseIterable, Identifiable {
    case priority = "状态优先", recent = "最近活动", tokens = "Token 从高到低"
    var id: Self { self }
}

struct OverviewSelection: Equatable {
    var filter: TaskStatusFilter = .all
    var order: OverviewOrder = .priority {
        didSet { if order != oldValue { firstVisibleID = nil } }
    }
    var firstVisibleID: String?

    mutating func toggle(_ item: TaskStatusFilter) {
        filter = filter == item ? .all : item
        firstVisibleID = nil
    }

    func rows(in tasks: [PulseTask], style: PulseStyle) -> [PulseTask] {
        let matches = tasks.filter(filter.matches)
        let result: [PulseTask]
        switch order {
        case .priority: result = WorkbenchTasks.overview(matches)
        case .recent:
            result = matches.sorted { $0.at == $1.at ? $0.id < $1.id : $0.at > $1.at }
        case .tokens: result = WorkbenchTasks.filtered(matches, sort: .tokensDescending)
        }
        return Array(result.prefix(style.automaticQueue ? 30 : style.queueLimit))
    }
}

struct TaskNavigationRequest: Identifiable, Equatable {
    let id = UUID()
    let filter: TaskStatusFilter
    let selectedID: String?
    let search: Bool
    var compare = false
}

struct WorkbenchTaskBrowser {
    var query = ""
    var filter: TaskStatusFilter = .all
    var selectedID: String?
    var comparing = false
    private var listOrder: TaskSortOrder = .activity
    private var comparisonOrder: TaskSortOrder = .tokensDescending

    var order: TaskSortOrder {
        get { comparing ? comparisonOrder : listOrder }
        set {
            if comparing { comparisonOrder = newValue } else { listOrder = newValue }
        }
    }

    func results(in tasks: [PulseTask]) -> [PulseTask] {
        WorkbenchTasks.filtered(tasks, query: query, filter: filter, sort: order)
    }

    mutating func open(_ filter: TaskStatusFilter, selecting id: String? = nil) {
        query = ""
        self.filter = filter
        comparing = false
        selectedID = id
    }

    mutating func clearSearch() {
        query = ""
    }

    func counts(in tasks: [PulseTask]) -> [TaskStatusFilter: Int] {
        let candidates = WorkbenchTasks.matching(tasks, query: query)
        return Dictionary(uniqueKeysWithValues: TaskStatusFilter.allCases.map { filter in
            (filter, candidates.filter(filter.matches).count)
        })
    }

    mutating func reconcile(with visible: [PulseTask]) {
        if !visible.contains(where: { $0.id == selectedID }) { selectedID = visible.first?.id }
    }
}

enum WorkbenchQuotaSection: String, CaseIterable, Identifiable {
    case windows = "额度窗口", account = "账号 Token", history = "时段分析"
    var id: Self { self }
}

extension PulseSnapshot {
    var hasWorkbenchTaskSample: Bool { generatedAt > 0 && (taskError == nil || !tasks.isEmpty) }

    func workbenchWindow(selectedID: String?) -> QuotaWindow? {
        windows.first { $0.id == selectedID } ?? primary ?? windows.first
    }
}

struct KeyboardDevice: Codable, Identifiable, Equatable {
    let id: String
    let key: String
    let name: String
    let model: String
    let provider: String
    let connection: String
    let state: String
    let support: String
    let reason: String
    let selectable: Bool
    let layoutId: String?
    let capabilities: [String]
    var isVerified: Bool { support == "verified" }
    var supportLabel: String {
        if provider == "hidpp" {
            if isVerified { return "键位已匹配" }
            return support == "unverified" ? "等待键位检查" : "不支持此布局"
        }
        return isVerified ? "已验证支持" : support == "unverified" ? "尚未验证" : "不支持"
    }
}

struct DeviceInventory: Codable, Equatable {
    var at: Double
    var status: String
    var message: String
    var devices: [KeyboardDevice]
    var selectedKey: String?
    var activeKey: String?
    var provider: String? = nil
    static let empty = DeviceInventory(at: 0, status: "unavailable", message: "尚未发现设备", devices: [], selectedKey: nil, activeKey: nil)
    func isStale(now: Double = Date().timeIntervalSince1970) -> Bool {
        !at.isFinite || at <= 0 || now < at || now - at > 30
    }

    func matches(provider expected: String, since: Double) -> Bool {
        (provider ?? "ghub") == expected && at.isFinite && at >= since &&
            devices.allSatisfy { $0.provider == expected }
    }

    func canSelect(_ device: KeyboardDevice, provider expected: String, now: Double = Date().timeIntervalSince1970) -> Bool {
        guard matches(provider: expected, since: 0), !isStale(now: now), status == "ready",
              activeKey?.hasPrefix(expected + ":") != false,
              selectedKey?.hasPrefix(expected + ":") != false,
              device.selectable, device.isVerified, device.state == "ACTIVE",
              !device.id.isEmpty, device.key.hasPrefix(expected + ":"),
              !device.key.dropFirst(expected.count + 1).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              devices.contains(device), devices.filter({ $0.key == device.key || $0.id == device.id }).count == 1
        else { return false }
        if expected == "hidpp" {
            return device.model.lowercased() == "g913" && device.layoutId == "g913-full" && device.connection == "LIGHTSPEED"
        }
        return expected == "ghub"
    }

    func canSample(_ device: KeyboardDevice, selected: String?, lighting: Bool,
                   preview: Bool, now: Double = Date().timeIntervalSince1970) -> Bool {
        guard !lighting, !preview, activeKey == nil, device.key == selected,
              selectedKey == selected, canSelect(device, provider: "hidpp", now: now) else { return false }
        let suffix = device.key.dropFirst("hidpp:".count)
        return suffix.utf8.count == 32 && suffix.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
}

enum KeyboardSampleOutcome {
    case released, refused, unconfirmed, unavailable, pending
    init(status: Int32, output: String) {
        let lines = output.split(whereSeparator: \.isNewline)
        if lines.contains(where: { $0.hasPrefix("UNCONFIRMED") }) { self = .unconfirmed }
        else if lines.contains(where: { $0.hasPrefix("REFUSED") }) { self = .refused }
        else if status == 0, lines.last == "RELEASED OK" { self = .released }
        else if lines.last?.hasPrefix("RELEASED ") == true { self = .refused }
        else { self = .unconfirmed }
    }

    var message: String {
        switch self {
        case .released: return "键盘已确认归还灯光控制权。颜色请以键盘实际显示为准。"
        case .refused: return "试灯未完成。请退出 G HUB 或其他灯控软件，唤醒键盘后重新查找。"
        case .unconfirmed: return "无法确认灯光控制权已归还。请关闭再打开原键盘电源，唤醒后重新查找。"
        case .unavailable: return "无法启动直连助手，请检查应用是否完整后重新查找。"
        case .pending: return "仍有灯光控制或恢复记录。请先完成原键盘的恢复，再重新查找。"
        }
    }
}
