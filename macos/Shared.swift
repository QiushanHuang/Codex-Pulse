import SwiftUI
import Foundation
import Darwin
import AppKit

/// Compact, keyboard-accessible context for information that is useful on demand.
struct PulseInfo: View {
    let title: String
    let message: String
    @State private var isPresented = false

    var body: some View {
        Button { isPresented.toggle() } label: {
            Image(systemName: "info.circle")
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help(message)
        .accessibilityLabel(L("\(title)说明", "About \(title)"))
        .accessibilityHint(L("显示详细信息", "Show details"))
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 12) {
                Text(title).font(.headline)
                Text(message).font(.callout).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                HStack {
                    Spacer()
                    Button(L("关闭", "Close")) { isPresented = false }
                }
            }.padding(16).frame(width: 320)
        }
    }
}

enum PulsePaths {
    #if PULSE_DESKTOP_PREVIEW
    static let data = FileManager.default.temporaryDirectory.appendingPathComponent("CodexPulse-Preview-" + UUID().uuidString, isDirectory: true)
    #else
    static var data: URL {
        let realHome = String(cString: getpwuid(getuid())!.pointee.pw_dir)
        return URL(fileURLWithPath: realHome).appendingPathComponent("Library/Application Support/CodexPulse", isDirectory: true)
    }
    #endif
}

struct QuotaPoint: Codable, Equatable { let at: Double; let remaining: Double }
struct QuotaWindow: Codable, Identifiable, Equatable {
    var displayLabel: String { PulseL10n.message(label) }
    let id: String; let bucket: String; let name: String; let label: String
    let used: Double; let remaining: Double; let reset: Double?
    let burnRate: Double?; let hoursLeft: Double?; let history: [QuotaPoint]
}
struct PulseTask: Codable, Identifiable, Equatable {
    let id: String; let title: String; let status: String; let at: Double
    var tokensUsed: Int? = nil
    var inputTokens: Int? = nil
    var outputTokens: Int? = nil
    var cachedInputTokens: Int? = nil
    var isRunning: Bool? = nil
    var comparableTokens:Int? {tokensUsed.flatMap{$0>=0 ? $0:nil}}
    var tokenLabel: String { comparableTokens.map { PulseUsageFormat.compact(Double($0)) + " tokens" } ?? "— tokens" }
    var usageSummary: String { tokenLabel }
    var label: String { PulseL10n.taskStatus(status) }
    var color: Color { status == "active" || status == "waiting_input" ? .cyan : status == "completed" ? .mint : status == "failed" ? .red : status == "waiting_approval" ? .orange:.secondary }
}
enum PulseUsageFormat {
    static func compact(_ value: Double) -> String {
        if value >= 1_000_000_000 { return String(format:"%.2fB", value / 1_000_000_000) }
        if value >= 1_000_000 { return String(format:"%.2fM",value / 1_000_000) }
        if value >= 1_000 { return String(format:"%.1fK",value / 1_000) }
        return value.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier:"en_US")))
    }
}
struct PulseCredits: Codable, Equatable {
    let balance: Double?
    let unlimited: Bool
    func display(fresh: Bool, compact: Bool = false) -> String {
        guard fresh else { return "—" }
        if unlimited { return "∞" }
        guard let balance, balance.isFinite else { return "—" }
        return compact ? PulseUsageFormat.compact(balance) : balance.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier:"en_US")))
    }
}
struct ResetVoucher:Codable,Identifiable, Equatable {let id:String;let expiresAt:Double?;let grantedAt:Double?}
struct PulseQuotaAccount:Codable, Equatable {let maskedEmail:String?;let plan:String?}
struct QuotaResetResult:Codable, Equatable {
    let requestID:String
    let accountKey:String
    let state:String
    let outcome:String?
    let message:String
    let at:Double
    var uncertain:Bool {state == "pending" || state == "unknown"}
    var succeeded:Bool {state == "completed" && (outcome == "reset" || outcome == "alreadyRedeemed")}
    func pendingID(for key:String?)->String? {
        guard uncertain,key==accountKey,UUID(uuidString:requestID) != nil else{return nil}
        return requestID.lowercased()
    }
}
enum QuotaResetPolicy {
    static func validAccount(_ key:String?)->Bool {key?.range(of:"^[0-9a-f]{64}$",options:.regularExpression) != nil}
    static func canStart(accountKey:String?,fresh:Bool,count:Int?,busy:Bool,result:QuotaResetResult?)->Bool {
        guard !busy,validAccount(accountKey) else{return false}
        return result?.pendingID(for:accountKey) != nil || (fresh && (count ?? 0)>0)
    }
}
struct PulseEvent: Codable, Equatable {
    let kind: String; let at: Double; let message: String
    var id:String? = nil
    var taskId:String? = nil
}
struct KeyboardState: Codable, Equatable {
    let status: String
    let message: String
    var provider: String? = nil
    var connectionProvider: String { provider ?? "ghub" }
}
struct AntigravityQuotaWindow: Codable, Identifiable, Equatable {
    let id: String
    let remaining: Double
    let reset: Double?
    var burnRate: Double? = nil
    var history: [QuotaPoint]? = nil
}
struct AntigravityQuotaGroup: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let windows: [AntigravityQuotaWindow]

    var title: String {
        switch id {
        case "gemini": return L("Gemini 模型", "Gemini models")
        case "claude-gpt": return L("Claude 与 GPT 模型", "Claude and GPT models")
        default: return name
        }
    }
}
struct AntigravityQuotaSnapshot: Codable, Equatable {
    let at: Double
    let groups: [AntigravityQuotaGroup]
    let error: String?

    var isFresh: Bool {
        error == nil && Date().timeIntervalSince1970 - at < 180
    }
}
struct PulseSnapshot: Codable, Equatable {
    var generatedAt: Double; var quotaAt: Double; var windows: [QuotaWindow]; var tasks: [PulseTask]
    var events: [PulseEvent]; var quotaError: String?; var taskError: String?; var resetCredits: Int?
    var credits: PulseCredits? = nil
    var accountKey:String? = nil
    var quotaAccount:PulseQuotaAccount? = nil
    var resetVouchers:[ResetVoucher]? = nil
    var usage: AccountUsage? = nil
    var usageAt: Double? = nil
    var usageError: String? = nil
    var historyError: String? = nil
    var quotaGraceSeconds:Double? = nil
    var antigravity: AntigravityQuotaSnapshot? = nil
    var taskSampleStale: Bool { generatedAt <= 0 || Date().timeIntervalSince1970 - generatedAt > 30 }
    var usageStale:Bool { usageError != nil || (usageAt ?? 0) <= 0 || Date().timeIntervalSince1970-(usageAt ?? 0)>660 || taskSampleStale }
    var keyboard: KeyboardState
    static var empty: PulseSnapshot { PulseSnapshot(generatedAt: 0, quotaAt: 0, windows: [], tasks: [], events: [], quotaError: L("请先打开 Codex Pulse 启动监控", "Open Codex Pulse to start monitoring."), taskError: nil, resetCredits: nil, keyboard: KeyboardState(status: "off", message: L("灯光关闭", "Lighting off"))) }
    static func read(from directory: URL = PulsePaths.data) -> PulseSnapshot {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent("snapshot.json")),
              let value = try? JSONDecoder().decode(PulseSnapshot.self, from: data) else { return .empty }
        return value
    }
    var mainWindows: [QuotaWindow] { windows.filter { $0.bucket == "codex" } }
    var primary: QuotaWindow? { mainWindows.min { $0.remaining < $1.remaining } }
    var stale: Bool { quotaAt <= 0 || taskSampleStale || quotaError != nil }
    var activeCount: Int { tasks.filter { $0.status == "active" || $0.isRunning == true }.count }
    var completedToday: Int { tasks.filter { $0.status == "completed" && Calendar.current.isDateInToday(Date(timeIntervalSince1970: $0.at)) }.count }
}

let pulseMint = Color(nsColor:NSColor(name:nil) { appearance in
    appearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ?
        NSColor(srgbRed:0.31,green:0.94,blue:0.73,alpha:1):NSColor(srgbRed:0.015,green:0.43,blue:0.32,alpha:1)
})

let pulseCredit = Color(nsColor:NSColor(name:nil) { appearance in
    appearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ?
        NSColor(srgbRed:0.77,green:0.65,blue:1,alpha:1):NSColor(srgbRed:0.43,green:0.23,blue:0.76,alpha:1)
})

func desktopReadableInk(_ scheme:ColorScheme)->Color {
    Color(white:scheme == .dark ? 0.98:0.10)
}

// WidgetKit composites its own material over this source gradient.
struct PulseWidgetBackground: View {
    var body: some View {
        LinearGradient(colors:[Color(red:0.055,green:0.11,blue:0.14),Color(red:0.04,green:0.065,blue:0.09)],
                       startPoint:.topLeading,endPoint:.bottomTrailing)
    }
}

struct PulseWindowBackground: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Group {
            if scheme == .dark {
                // Match the visible WidgetKit surface, not its uncomposited source.
                // Sampled from the reference widget: upper ~42/53/60, lower ~23/34/39.
                LinearGradient(colors:[
                    Color(red:46.0/255,green:58.0/255,blue:65.0/255),
                    Color(red:31.0/255,green:41.0/255,blue:48.0/255),
                    Color(red:22.0/255,green:32.0/255,blue:37.0/255)
                ],startPoint:.top,endPoint:.bottom)
                .overlay(LinearGradient(colors:[.white.opacity(0.008),.black.opacity(0.025)],
                                        startPoint:.leading,endPoint:.trailing))
            }
            else {
                LinearGradient(colors:[Color(red:0.95,green:0.97,blue:0.97),Color(red:0.89,green:0.93,blue:0.94)],
                               startPoint:.topLeading,endPoint:.bottomTrailing)
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

enum RingPalette {
    static func color(_ hex:String?,fallback:Color)->Color {
        guard let text=DesktopPalette.normalized(hex),let rgb=UInt32(text.dropFirst(),radix:16) else {return fallback}
        return Color(.sRGB,red:Double((rgb>>16)&255)/255,green:Double((rgb>>8)&255)/255,blue:Double(rgb&255)/255,opacity:1)
    }
    static func hex(_ color:Color)->String {
        let rgb=NSColor(color).usingColorSpace(.sRGB) ?? .white
        func component(_ value: CGFloat) -> Int { Int((min(1, max(0, value)) * 255).rounded()) }
        return String(format:"#%02X%02X%02X", component(rgb.redComponent), component(rgb.greenComponent), component(rgb.blueComponent))
    }
}
private struct RingOuterColorKey:EnvironmentKey {static let defaultValue=pulseMint}
private struct RingInnerColorKey:EnvironmentKey {static let defaultValue=pulseCredit}
private struct GlassTransparencyKey:EnvironmentKey {static let defaultValue=GlassPreset.clearTransparency}
private struct GlassMaterialKey:EnvironmentKey {static let defaultValue:GlassMaterial = .clear}
private struct DesktopGlassStyleKey:EnvironmentKey {static let defaultValue:SidebarStyle = .glass}
private struct GlassBackgroundToneKey:EnvironmentKey {static let defaultValue:GlassBackgroundTone = .system}
private struct QuotaPrecisionKey: EnvironmentKey { static let defaultValue: QuotaPrecision = .automatic }
extension EnvironmentValues {
    var quotaPrecision: QuotaPrecision {
        get { self[QuotaPrecisionKey.self] }
        set { self[QuotaPrecisionKey.self] = newValue }
    }
    var ringOuterColor:Color {get {self[RingOuterColorKey.self]} set {self[RingOuterColorKey.self]=newValue}}
    var ringInnerColor:Color {get {self[RingInnerColorKey.self]} set {self[RingInnerColorKey.self]=newValue}}
    var glassMaterial:GlassMaterial {get {self[GlassMaterialKey.self]} set {self[GlassMaterialKey.self]=newValue}}
    var glassTransparency:Double {get {self[GlassTransparencyKey.self]} set {self[GlassTransparencyKey.self]=newValue}}
    var desktopGlassStyle:SidebarStyle {get {self[DesktopGlassStyleKey.self]} set {self[DesktopGlassStyleKey.self]=newValue}}
    var glassBackgroundTone:GlassBackgroundTone {get {self[GlassBackgroundToneKey.self]} set {self[GlassBackgroundToneKey.self]=newValue}}
}
extension View {
    func desktopAppearance(_ preferences:DesktopPreferences, quota: QuotaSurface = .workbench)->some View {
        self.modifier(PulsePowerEnvironment()).environment(\.pulseStyle, preferences.style)
            .environment(\.locale, PulseL10n.locale)
            .environment(\.quotaPrecision, preferences.precision(for: quota))
            .environment(\.ringCenterContent,preferences.ringCenter)
            .environment(\.ringOuterColor,RingPalette.color(preferences.outerRingColor,fallback:preferences.style.accent))
            .environment(\.ringInnerColor,RingPalette.color(preferences.innerRingColor,fallback:preferences.style.companion))
            .environment(\.glassTransparency,preferences.glassTransparency)
            .environment(\.glassMaterial,preferences.glassMaterial)
            .environment(\.desktopGlassStyle,preferences.sidebarStyle)
            .environment(\.glassBackgroundTone,preferences.glassBackgroundTone)
    }
}

private struct RingCenterEnvironmentKey:EnvironmentKey {static let defaultValue:RingCenterContent = .credit}
extension EnvironmentValues {
    var ringCenterContent:RingCenterContent {
        get {self[RingCenterEnvironmentKey.self]}
        set {self[RingCenterEnvironmentKey.self]=newValue}
    }
}

struct QuotaRing: View {
    @Environment(\.quotaPrecision) private var precision
    @Environment(\.ringCenterContent) private var center
    @Environment(\.ringOuterColor) private var outerColor
    @Environment(\.ringInnerColor) private var innerColor
    let remaining: Double?
    let stale: Bool
    var size: CGFloat = 88
    var credits: PulseCredits? = nil
    var resetCredits:Int? = nil
    private var valid: Double? { guard !stale, let remaining, remaining.isFinite else { return nil }; return max(0,min(100,remaining)) }
    private var balance: String { credits?.display(fresh:!stale,compact:true) ?? "—" }
    private var percent: String { precision.number(valid) }
    private var centerColor:Color {center == .percentage ? outerColor:innerColor}
    private var centerText:String {
        if stale { return "—" }
        switch center {
        case .credit:return balance
        case .percentage:return percent
        case .resetCredits:return resetCredits.flatMap{$0>=0 ? String($0):nil} ?? "—"
        }
    }
    private var centerUnit:String {center == .credit ? "credit":center == .percentage ? L("% 剩余", "% left"):L("次重置", "resets")}
    var body: some View {
        let width=max(2,size*0.055)
        ZStack {
            Circle().stroke(Color.primary.opacity(0.09),style:StrokeStyle(lineWidth:width,dash:valid == nil ? [2,3]:[]))
            if let valid {
                Circle().trim(from:0,to:valid/100).stroke(valid<=10 ? .red:outerColor,style:StrokeStyle(lineWidth:width,lineCap:.round)).rotationEffect(.degrees(-90))
            }
            // No credit capacity is supplied. A dashed inner key identifies the
            // balance; it deliberately does not encode a made-up percentage.
            Circle().stroke(balance == "—" ? Color.secondary.opacity(0.25):innerColor.opacity(0.55),style:StrokeStyle(lineWidth:max(1.3,width*0.55),dash:[2,3]))
                .padding(size*0.105)
            VStack(spacing:size*0.015) {
                Text(centerText).font(.system(size:size*(center == .credit ? 0.205:0.27),weight:.semibold,design:.rounded)).monospacedDigit()
                    .foregroundStyle(stale ? Color.secondary:centerColor).lineLimit(1).minimumScaleFactor(0.32)
                if size>=60 {Text(centerUnit).font(.system(size:max(8,size*0.095))).foregroundStyle(centerColor)}
                if size>=52 {Text(stale ? "—" : center == .percentage ? balance+" cr":precision.percent(valid))
                    .font(.system(size:max(8,size*0.115),weight:.medium)).foregroundStyle(stale ? Color.secondary:(center == .credit ? outerColor:innerColor))
                    .lineLimit(1).minimumScaleFactor(0.5)}
            }.frame(width:size*0.56)
        }.padding(width/2).frame(width:size,height:size)
            .accessibilityElement(children:.ignore)
            .accessibilityLabel(accessibleReading)
            .help(L("外环表示套餐剩余百分比；环内可切换显示。Credit 余额和可用重置次数独立，内环标识不表示比例。", "The outer ring shows remaining quota. Choose the center value. Credits and resets are separate values. The inner markings are decorative."))
    }
}

private extension QuotaRing {
    var accessibleReading: String {
        if stale {return L("额度、Credit 余额与重置次数待更新", "Quota, credit balance and reset count need to refresh.")}
        let quota = valid.map { precision.percent($0) } ?? L("待更新", "Pending")
        let balance = credits?.display(fresh:true) ?? L("未提供", "Unavailable")
        let count = resetCredits.map(String.init) ?? L("未提供", "Unavailable")
        return L("剩余额度 \(quota)，Credit 余额 \(balance)，可用重置次数 \(count) 次",
                 "\(quota) remaining, credit balance \(balance), available resets \(count)")
    }
}

struct CreditBalanceLine: View {
    let snapshot: PulseSnapshot
    var running = true
    var textColor = pulseCredit
    var body: some View {
        VStack(spacing:5) {
            HStack {
                Label {Text(L("Credit 余额", "Credit balance"))} icon:{Image(systemName:"circle.dotted").foregroundStyle(pulseCredit)}
                Spacer(minLength:4)
                Text(snapshot.credits?.display(fresh:!snapshot.stale && running) ?? L("未提供", "Unavailable")).monospacedDigit()
            }
            HStack {
                Label {Text(L("可用重置次数", "Available resets"))} icon:{Image(systemName:"arrow.counterclockwise").foregroundStyle(pulseCredit)}
                Spacer(minLength:4)
                Text(!snapshot.stale && running ? snapshot.resetCredits.map{L("\($0) 次", "\($0)")} ?? L("未提供", "Unavailable"):L("待更新", "Pending")).monospacedDigit()
            }
        }.font(.system(size:11,weight:.medium)).foregroundStyle(textColor)
            .help(L("Credit 按用量扣减；重置券用于恢复符合条件的套餐窗口。两项独立，使用重置券前需确认。", "Usage draws from your credit balance. A reset restores eligible quota windows and requires confirmation. It does not add credits."))
    }
}

// Keep small changes visible without magnifying sub-percentage noise.
struct QuotaTrendScale {
    let lower: Double
    let upper: Double
    init(points: [QuotaPoint]) {
        let values = points.map { min(100, max(0, $0.remaining)) }
        guard let low = values.min(), let high = values.max() else {
            lower = 0; upper = 100; return
        }
        let padding = max(1, (high - low) * 0.15)
        let span = min(100, max(5, ceil(high + padding) - floor(low - padding)))
        lower = max(0, min(floor((low + high - span) / 2), 100 - span))
        upper = lower + span
    }
    func fraction(_ value: Double) -> Double {
        min(1, max(0, (value - lower) / (upper - lower)))
    }
}

struct Sparkline: View {
    @Environment(\.quotaPrecision) private var precision
    let points: [QuotaPoint]
    var tint:Color = pulseMint
    var body: some View {
        let scale = QuotaTrendScale(points: points)
        HStack(spacing: 6) {
            if points.count >= 2, let first = points.first, let last = points.last {
                VStack {
                    Text(precision.percent(scale.upper))
                    Spacer(minLength: 0)
                    Text(precision.percent(scale.lower))
                }.font(.system(size: 9)).monospacedDigit().foregroundStyle(.secondary)
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                    .frame(minWidth: 30, alignment: .trailing)
                GeometryReader { geo in
                    Path { path in
                        for (i, point) in points.enumerated() {
                            let x = (point.at-first.at)/max(1,last.at-first.at)*geo.size.width
                            let y = 2 + (1-scale.fraction(point.remaining))*max(0,geo.size.height-4)
                            if i == 0 { path.move(to: CGPoint(x:x,y:y)) } else { path.addLine(to:CGPoint(x:x,y:y)) }
                        }
                    }.stroke(tint.opacity(0.8), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                }
            } else {
                Text(L("开始记录额度趋势", "Collecting quota samples")).font(.caption2).foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

struct PulseCard: View {
    @Environment(\.quotaPrecision) private var precision
    let snapshot: PulseSnapshot
    var compact = false
    var expanded = false
    var headerControls: AnyView? = nil
    var adaptiveForeground = false
    var running = true
    @Environment(\.pulseStyle) private var theme
    private var stale:Bool { !running || snapshot.stale }
    @Environment(\.colorScheme) private var scheme
    private var ink:Color {adaptiveForeground ? desktopReadableInk(scheme):.white}
    private var mutedInk:Color {ink.opacity(adaptiveForeground ? 0.92:0.67)}
    private var smallCaption:Font {.system(size:adaptiveForeground ? 10:9,weight:adaptiveForeground ? .medium:.regular)}
    private var spacing:CGFloat {adaptiveForeground ? 9:10}
    var body: some View {
        VStack(alignment:.leading,spacing:spacing) {
            header
            if adaptiveForeground && expanded {
                ViewThatFits(in:.vertical) {
                    details.fixedSize(horizontal:false,vertical:true)
                    ScrollView { details.frame(maxWidth:.infinity,alignment:.leading) }
                }.frame(maxHeight:.infinity,alignment:.topLeading)
            } else {
                details
            }
            footer
        }.foregroundStyle(ink,mutedInk)
    }

    private var header:some View {
        HStack(spacing:7) {
            HStack(spacing:7) {
                Image(systemName:"waveform.path").foregroundStyle(theme.accent)
                Text(compact ? "CODEX":"CODEX PULSE").font(.system(size:11,weight:.bold,design:.rounded)).tracking(1.5).lineLimit(1)
            }.frame(maxWidth:.infinity,minHeight:18,alignment:.leading)
            if let headerControls {headerControls}
            Circle().fill(stale ? .orange : theme.accent).frame(width:6,height:6)
        }
    }

    private var details:some View {
        VStack(alignment:.leading,spacing:spacing) {
            if compact {
                HStack {
                    QuotaRing(remaining: snapshot.primary?.remaining, stale: stale, size: 70, credits:snapshot.credits,resetCredits:snapshot.resetCredits)
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 8) {
                        Text(snapshot.primary?.displayLabel ?? L("额度", "Quota")).font(.caption)
                        Text(L("\(snapshot.activeCount) 运行", "\(snapshot.activeCount) running")).font(.system(size: 11)).foregroundStyle(.cyan)
                        Text(stale ? L("数据待更新", "Stale data") : L("最近采样", "Last sample")).font(smallCaption).foregroundStyle(mutedInk)
                    }
                }
            } else {
                HStack(spacing: 20) {
                    QuotaRing(remaining: snapshot.primary?.remaining, stale: stale, size: 84, credits:snapshot.credits,resetCredits:snapshot.resetCredits)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(snapshot.primary.map { "\($0.name) · \($0.displayLabel)" } ?? L("等待额度数据", "Waiting for quota")).font(.system(size: 13, weight: .medium))
                        if !stale, let rate = snapshot.primary?.burnRate {
                            Text(String(format: L("%.1f 百分点 / 小时", "%.1f pp/h"), rate)).font(.system(size:12,weight:.medium,design:.monospaced))
                                .foregroundStyle(adaptiveForeground ? ink:theme.accent)
                        } else { Text(L("消耗速度 · 积累样本中", "Estimating rate…")).font(.system(size: 11)).foregroundStyle(mutedInk) }
                        if !stale, let reset = snapshot.primary?.reset, reset > Date().timeIntervalSince1970 {
                            HStack(spacing: 4) { Text(L("重置", "Reset")); Text(Date(timeIntervalSince1970: reset), style: .relative) }.font(.system(size: 11)).foregroundStyle(mutedInk)
                        }
                        HStack(spacing: 12) {
                            Label {
                                Text(L("\(snapshot.activeCount) 运行", "\(snapshot.activeCount) running")).foregroundStyle(adaptiveForeground ? ink:.cyan)
                            } icon:{Image(systemName:"circle.dotted").foregroundStyle(.cyan)}
                            Label {
                                Text(L("\(snapshot.completedToday) 今日结束", "\(snapshot.completedToday) ended today")).foregroundStyle(adaptiveForeground ? ink:theme.accent)
                            } icon:{Image(systemName:"checkmark.circle").foregroundStyle(theme.accent)}
                        }.font(.system(size:10,weight:adaptiveForeground ? .medium:.regular))
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            CreditBalanceLine(snapshot:snapshot,running:running,textColor:adaptiveForeground ? ink:theme.companion)
            if expanded {
                Sparkline(points: snapshot.primary?.history ?? [], tint: stale ? .secondary : theme.accent).frame(height: 34)
                HStack {
                    Text(L("近一小时 · 自动缩放", "Last hour · Auto scale"))
                    Spacer(minLength: 4)
                    if let first = snapshot.primary?.history.first, let last = snapshot.primary?.history.last {
                        Text(precision.percent(first.remaining) + " → " + precision.percent(last.remaining)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.75)
                    }
                }.font(smallCaption).foregroundStyle(mutedInk)
                Divider().overlay(.white.opacity(0.06))
                ForEach(Array(snapshot.tasks.prefix(3))) { task in
                    HStack(spacing: 7) {
                        Circle().fill(task.color).frame(width: 5,height: 5)
                        VStack(alignment:.leading,spacing:3) {
                            Text(task.title).font(.system(size:adaptiveForeground ? 12:11,weight:adaptiveForeground ? .medium:.regular)).lineLimit(1)
                            Text(task.usageSummary).font(smallCaption).foregroundStyle(mutedInk).lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        Text(task.label).font(.system(size:10,weight:adaptiveForeground ? .medium:.regular))
                            .foregroundStyle(adaptiveForeground ? ink:task.color)
                    }
                }
                if let event = snapshot.events.last {
                    Text((event.kind == "reset" ? "↻ " : "• ") + (event.kind == "reset" || event.kind == "recovery" ? PulseL10n.message(event.message) : event.message)).font(.system(size:10)).foregroundStyle(mutedInk).lineLimit(1)
                }
            }
        }
    }

    private var footer:some View {
        HStack(spacing:3) {
            Text(stale ? L("待更新", "Pending"):L("更新于", "Updated"))
            if snapshot.quotaAt>0 { Text(Date(timeIntervalSince1970:snapshot.quotaAt),style:.time) }
            Spacer(minLength:3)
            if !compact { Text(L("本机会话", "Local sessions")) }
        }.font(smallCaption).foregroundStyle(stale ? .orange:mutedInk)
            .fixedSize(horizontal:false,vertical:true)
    }
}
