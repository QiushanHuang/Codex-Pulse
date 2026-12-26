import SwiftUI

private extension SidebarQuotaSource {
    var symbol: String {
        switch self {
        case .codex: return "waveform.path"
        case .gemini: return "sparkle"
        case .claudeGPT: return "asterisk"
        }
    }

    func tint(codex: Color) -> Color {
        switch self {
        case .codex: return codex
        case .gemini: return pulseCredit
        case .claudeGPT: return Color(red: 0.92, green: 0.53, blue: 0.25)
        }
    }
}

struct SidebarUsageRail: View {
    let snapshot: PulseSnapshot
    let running: Bool
    let antigravity: Bool
    let selected: SidebarQuotaSource?
    var open: () -> Void = {}
    var hover: (SidebarQuotaSource, Bool) -> Void = { _, _ in }
    @Environment(\.ringOuterColor) private var outer
    @Environment(\.quotaPrecision) private var precision
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let sources = SidebarQuotaSource.visible(antigravity: antigravity)
        let rows = SidebarQuotaReadout.quick(snapshot: snapshot, running: running, antigravity: antigravity)
        GeometryReader { geometry in
            let rowHeight = SidebarGeometry.hoverRowHeight(in: geometry.size.height, count: sources.count)
            VStack(spacing: 0) {
                today
                    .frame(maxWidth: .infinity)
                    .frame(height: SidebarGeometry.railHeaderHeight)
                    .overlay(alignment: .bottom) { Divider().opacity(0.65).padding(.horizontal, 11) }
                ForEach(sources) { source in
                    if let row = rows.first(where: { $0.id == source.id }) {
                        sourceButton(source, row: row)
                            .frame(maxWidth: .infinity)
                            .frame(height: rowHeight)
                            .contentShape(Rectangle())
                            .onHover { hover(source, $0) }
                    }
                }
            }.padding(.top,SidebarGeometry.railFlare)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }.foregroundStyle(desktopReadableInk(scheme),desktopReadableInk(scheme).opacity(0.88))
    }

    private var today: some View {
        let amount = SidebarTokenTotals(usage: snapshot.usage).tokens(for: .today)
        let fresh = running && !snapshot.usageStale
        let value = fresh ? amount.map { PulseUsageFormat.compact(Double($0)) } ?? "—" : "—"
        return Button(action: open) {
            VStack(spacing: 3) {
                Text(L("今日", "Today")).font(.system(size:11,weight:.medium)).foregroundStyle(.secondary)
                Text(value)
                    .font(.system(size: 16, weight: .semibold, design: .rounded)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 7)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(L("打开用量总览", "Open usage overview")).accessibilityValue(value)
    }

    private func sourceButton(_ source: SidebarQuotaSource, row: SidebarQuotaReadout) -> some View {
        let tint = source.tint(codex: outer)
        return Button(action: open) {
            VStack(spacing:4) {
                SidebarQuotaDial(row:row,outer:tint,inner:tint,diameter:44,showsStaticDots:true)
                Text(source.title).font(.system(size: 9, weight: .medium)).foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if source == selected {
                    RoundedRectangle(cornerRadius: 11).fill(tint.opacity(0.13))
                        .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(tint.opacity(0.25)) }
                        .padding(.horizontal, 6).padding(.vertical, 2)
                }
            }
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(row.accessibilityName).accessibilityValue(row.summary(showReset: false, precision: precision))
            .accessibilityHint(L("单击打开用量总览", "Click for usage details"))
    }
}

private struct SidebarUsageWindow: Identifiable {
    let id: String
    let label: String
    var displayLabel: String { PulseL10n.message(label) }
    let value: DesktopQuotaValue
    let reset: Double?
    let history: [QuotaPoint]
    var burnRate: Double? = nil
    var hoursLeft: Double? = nil

    init(_ quota: QuotaWindow, fresh: Bool) {
        id = quota.id
        label = quota.label
        value = DesktopQuotaValue(remaining: quota.remaining, fresh: fresh)
        reset = value.remaining == nil ? nil : quota.reset
        history = value.remaining == nil ? [] : quota.history
        burnRate = value.remaining == nil ? nil : quota.burnRate
        hoursLeft = value.remaining == nil ? nil : quota.hoursLeft
    }

    init(_ quota: AntigravityQuotaWindow, fresh: Bool) {
        id = quota.id
        label = quota.id == "5h" ? "5 小时" : "每周"
        value = DesktopQuotaValue(remaining: quota.remaining, fresh: fresh)
        reset = value.remaining == nil ? nil : quota.reset
        history = value.remaining == nil ? [] : quota.history ?? []
        burnRate = value.remaining == nil ? nil : quota.burnRate
    }

    static func shortFirst(_ lhs: Self, _ rhs: Self) -> Bool {
        let order = ["5 小时": 0, "每周": 1]
        let left = order[lhs.label, default: 2]
        let right = order[rhs.label, default: 2]
        return left == right ? lhs.id < rhs.id : left < right
    }
}

private struct SidebarUsageMeters: View {
    let windows: [SidebarUsageWindow]
    let tint: Color
    let showReset: Bool
    var showConsumption = false
    @Environment(\.quotaPrecision) private var precision

    var body: some View {
        if windows.isEmpty {
            Text(L("等待额度数据", "Waiting for quota")).font(.caption).foregroundStyle(.secondary)
        } else {
            let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: min(2, windows.count))
            LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                ForEach(windows.sorted(by: SidebarUsageWindow.shortFirst)) { window in
                    meter(window)
                }
            }
        }
    }

    private func meter(_ window: SidebarUsageWindow) -> some View {
        let number = precision.number(window.value.remaining)
        let summary = window.value.remaining == nil ? L("额度待更新", "Quota pending") : L("剩余百分之\(number)", "\(number) percent left")
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(window.displayLabel).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 3)
                Text(number)
                    .font(.system(size: 17, weight: .semibold, design: .rounded)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.72).layoutPriority(1)
            }
            GeometryReader { geometry in
                Capsule().fill(tint.opacity(0.16))
                    .overlay(alignment: .leading) {
                        Capsule().fill(tint).frame(width: geometry.size.width * window.value.fraction)
                    }
            }.frame(height: 5).accessibilityHidden(true)
            if showReset, let reset = window.reset, reset.isFinite, reset > Date().timeIntervalSince1970 {
                let resetLabel = L("后重置", "Resets in")
                HStack(spacing: 3) {
                    Image(systemName: "clock").font(.system(size: 9))
                    if PulseL10n.english { Text(resetLabel).fixedSize() }
                    Text(Date(timeIntervalSince1970: reset), style: .relative)
                    if !PulseL10n.english { Text(resetLabel) }
                }.font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(PulseL10n.english ? 2 : 1)
                    .minimumScaleFactor(0.85)
            }
            if showConsumption, let rate = window.burnRate, rate.isFinite {
                Text(String(format: L("每小时消耗 %.1f 百分点", "%.1f pp/hr"), rate)).font(.system(size: 10)).foregroundStyle(.secondary)
                    .accessibilityLabel(String(format: L("每小时消耗 %.1f 百分点", "%.1f percentage points per hour"), rate))
                if let hours = window.hoursLeft, hours.isFinite {
                    Text(String(format: L("预计可用 %.1f 小时", "Est. %.1f hr left"), hours)).font(.system(size: 10)).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical,9).padding(.horizontal,10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.065),in:RoundedRectangle(cornerRadius:10))
        .help(window.displayLabel + " · " + summary)
        .accessibilityElement(children: .contain).accessibilityLabel(window.displayLabel + " · " + summary)
    }
}

private struct SidebarWindowTrends:View {
    let windows:[SidebarUsageWindow]
    let tint:Color
    @Environment(\.quotaPrecision) private var precision

    var body:some View {
        let ordered=windows.sorted(by:SidebarUsageWindow.shortFirst)
        VStack(alignment:.leading,spacing:12) {
            if ordered.isEmpty {
                Text(L("等待额度数据", "Waiting for quota")).font(.caption).foregroundStyle(.secondary)
            }
            ForEach(ordered) { window in
                if window.id != ordered.first?.id {Divider().opacity(0.34)}
                windowTrend(window)
            }
        }
    }

    private func windowTrend(_ window:SidebarUsageWindow)->some View {
        VStack(alignment:.leading,spacing:8) {
            HStack(spacing:12) {
                ZStack {
                    SidebarQuotaStroke(fraction:window.value.fraction,tint:tint,diameter:64)
                    SidebarDialNumber(number: precision.number(window.value.remaining), diameter: 64)
                        .foregroundStyle(window.value.remaining == nil ? Color.secondary : tint)
                }.frame(width:64,height:64)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(window.displayLabel).accessibilityValue(window.value.summary(precision))
                VStack(alignment:.leading,spacing:5) {
                    Text(window.displayLabel).font(.system(size:14,weight:.semibold))
                    if let rate=window.burnRate,rate.isFinite {
                        Text(String(format:L("消耗 %.1f 百分点／小时", "Usage rate · %.1f pp/hr"),rate))
                            .font(.system(size:11,weight:.medium)).monospacedDigit()
                            .accessibilityLabel(String(format: L("每小时消耗 %.1f 百分点", "%.1f percentage points per hour"), rate))
                    } else {
                        Text(L("消耗速度采样中", "Measuring usage rate")).font(.system(size:11)).foregroundStyle(.secondary)
                    }
                    if let deadline=window.reset,deadline.isFinite,deadline>Date().timeIntervalSince1970 {
                        HStack(spacing:4) {
                            Text(L("重置", "Resets in"))
                            Text(Date(timeIntervalSince1970:deadline),style:.relative)
                        }.font(.system(size:11)).foregroundStyle(.secondary).lineLimit(1)
                    } else {
                        Text(L("重置时间待更新", "Reset time pending")).font(.system(size:11)).foregroundStyle(.secondary)
                    }
                }.frame(maxWidth:.infinity,alignment:.leading)
            }
            if window.history.count>=2 {
                Sparkline(points:window.history,tint:tint).frame(height:32)
                    .accessibilityLabel(window.displayLabel + L("近一小时额度趋势", " quota over the last hour"))
                Text(L("近一小时额度", "Quota · Last hour")).font(.system(size:10)).foregroundStyle(.secondary)
            } else {
                Text(L("等待趋势采样", "Waiting for more samples")).font(.system(size:10)).foregroundStyle(.secondary)
            }
        }
    }
}

private struct SidebarQuotaHeading: View {
    let title: String
    let symbol: String
    let tint: Color
    let sampledAt: Double?
    let fresh: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(tint)
            Text(title).font(.system(size: 14, weight: .semibold)).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 6)
            if fresh, let sampledAt, sampledAt.isFinite, sampledAt > 0 {
                let date = Date(timeIntervalSince1970: sampledAt)
                HStack(spacing: 2) {
                    if Date().timeIntervalSince(date) < 60 {
                        Text(L("刚刚更新", "Just updated"))
                    } else {
                        Text(date, style: .relative)
                        Text(L("前更新", "ago"))
                    }
                }.font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                    .accessibilityLabel(L("上次采样于 \(workbenchDate(sampledAt))", "Last sample \(workbenchDate(sampledAt))"))
            } else {
                Text(L("待更新", "Pending")).font(.system(size: 10)).foregroundStyle(.secondary)
            }
        }
    }
}

private struct SidebarCodexQuotas: View {
    let snapshot: PulseSnapshot
    let running: Bool
    let content: SidebarContent
    @Environment(\.ringOuterColor) private var tint

    private var fresh: Bool { running && !snapshot.stale }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            SidebarQuotaHeading(title: "Codex", symbol: SidebarQuotaSource.codex.symbol, tint: tint,
                                sampledAt: snapshot.quotaAt, fresh: fresh)
            if content.shows(.quota) {
                SidebarUsageMeters(windows: snapshot.mainWindows.map { SidebarUsageWindow($0, fresh: fresh) },
                                   tint: tint, showReset: content.shows(.reset), showConsumption: content.shows(.consumption))
                if fresh {
                    HStack(spacing: 12) {
                        if let credits = snapshot.credits, credits.unlimited || credits.balance != nil {
                            Text("Credit \(credits.display(fresh: true, compact: true))").monospacedDigit()
                        }
                        if content.shows(.reset), let vouchers = snapshot.resetCredits, vouchers >= 0 {
                            Label(L("重置券 \(vouchers)", "Resets left · \(vouchers)"), systemImage: "ticket").monospacedDigit()
                        }
                    }.font(.system(size: 10)).foregroundStyle(.secondary)
                } else if running, let error = snapshot.quotaError, !error.isEmpty {
                    Text(PulseL10n.message(error)).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                let others = Dictionary(grouping: snapshot.windows.filter { $0.bucket != "codex" }, by: \.bucket)
                ForEach(others.keys.sorted(), id: \.self) { key in
                    if let windows = others[key], let name = windows.first?.name {
                        Text(name).font(.system(size:11,weight:.medium)).foregroundStyle(.secondary)
                        SidebarUsageMeters(windows:windows.map {SidebarUsageWindow($0,fresh:fresh)},
                                           tint:tint,showReset:content.shows(.reset),showConsumption:content.shows(.consumption))
                    }
                }
            }
        }
    }
}

private struct SidebarSessions: View {
    let snapshot: PulseSnapshot
    let running: Bool
    let limit: Int
    var open: ((PulseTask) -> Void)? = nil
    var plain = false

    var body: some View {
        let tasks = Array(WorkbenchTasks.filtered(snapshot.tasks).prefix(limit))
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(plain ? L("会话", "Sessions"):L("Codex 最近会话", "Recent Codex sessions")).font(.system(size:12,weight:.semibold)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                if running, snapshot.taskError == nil, snapshot.activeCount > 0 {
                    Text(L("\(snapshot.activeCount) 个运行中", "\(snapshot.activeCount) running")).font(.system(size: 10)).foregroundStyle(.secondary)
                }
            }
            if let error = snapshot.taskError, running {
                Text(PulseL10n.message(error)).font(.caption).foregroundStyle(.secondary)
            } else if tasks.isEmpty {
                Text(L("暂无最近会话", "No recent sessions")).font(.caption).foregroundStyle(.secondary)
            }
            ForEach(tasks) { task in
                if let open, WorkbenchTasks.taskURL(for: task) != nil {
                    Button { open(task) } label: { row(task) }
                        .buttonStyle(.plain).help(L("在 Codex 中打开会话", "Open session in Codex"))
                } else {
                    row(task)
                }
            }
        }
    }

    private func row(_ task: PulseTask) -> some View {
        HStack(spacing: 7) {
            Circle().fill(task.color).frame(width: 5, height: 5)
            VStack(alignment: .leading, spacing: 3) {
                Text(task.title.isEmpty ? L("未命名会话", "Untitled session") : task.title).font(.system(size:plain ? 12:11,weight:.medium)).lineLimit(1)
                HStack(spacing: 5) {
                    Text(task.label)
                    if task.at > 0 { Text(Date(timeIntervalSince1970: task.at), style: .relative) }
                }.font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            if let tokens = task.comparableTokens {
                Text(PulseUsageFormat.compact(Double(tokens)))
                    .font(.system(size: 11)).monospacedDigit()
                    .accessibilityLabel("\(tokens) tokens")
            }
        }
        .padding(.vertical,5).padding(.horizontal,plain ? 0:8)
        .background(Color.primary.opacity(plain ? 0:0.045),in:RoundedRectangle(cornerRadius:7))
    }
}

private struct SidebarPreviewHeightKey:PreferenceKey {
    static let defaultValue=CGFloat.zero
    static func reduce(value:inout CGFloat,nextValue:()->CGFloat) {value=max(value,nextValue())}
}

struct SidebarProviderPreview: View {
    let source: SidebarQuotaSource
    let snapshot: PulseSnapshot
    let running: Bool
    let preferences: DesktopPreferences
    var contentHeightChanged:(CGFloat)->Void={_ in}
    @Environment(\.ringOuterColor) private var outer
    @Environment(\.colorScheme) private var scheme
    private var codexFresh: Bool { running && !snapshot.stale }
    private var panelDivider: some View { Divider().opacity(0.34) }

    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:15) {
                if source == .codex {
                    codexAccount
                    if preferences.sidebarContent.shows(.tasks) {
                        panelDivider
                        SidebarSessions(snapshot:snapshot,running:running,
                                        limit:min(3,preferences.sidebarContent.taskLimit),plain:true)
                    }
                    tokenCells
                } else {
                    antigravityPreview
                }
            }
            .frame(maxWidth:.infinity,alignment:.leading)
            .padding(18)
            .background {
                GeometryReader { geometry in
                    Color.clear.preference(key:SidebarPreviewHeightKey.self,value:geometry.size.height)
                }
            }
        }
        .onPreferenceChange(SidebarPreviewHeightKey.self,perform:contentHeightChanged)
        .foregroundStyle(desktopReadableInk(scheme),desktopReadableInk(scheme).opacity(0.88))
    }

    private var codexAccount: some View {
        let account=codexFresh ? snapshot.quotaAccount:nil
        return VStack(alignment:.leading,spacing:12) {
            HStack {
                Label("Codex",systemImage:SidebarQuotaSource.codex.symbol)
                    .font(.system(size:16,weight:.semibold)).accessibilityAddTraits(.isHeader)
                Spacer(minLength:6)
                if account?.maskedEmail != nil {Text(L("当前账号", "Current account")).font(.caption).foregroundStyle(.secondary)}
            }
            VStack(alignment:.leading,spacing:4) {
                HStack {
                    Text(account?.maskedEmail ?? L("当前账号", "Current account")).font(.system(size:12,weight:.medium)).lineLimit(1)
                    Spacer(minLength:6)
                    if let plan=account?.plan {Text(plan).font(.system(size:11)).foregroundStyle(.secondary)}
                }
                if codexFresh && snapshot.quotaAt>0 {
                    let date=Date(timeIntervalSince1970:snapshot.quotaAt)
                    HStack(spacing:3) {
                        if Date().timeIntervalSince(date)<60 {Text(L("刚刚更新", "Just updated"))}
                        else {Text(date,style:.relative);Text(L("前更新", "ago"))}
                    }.font(.caption).foregroundStyle(.secondary)
                } else {
                    Text(running ? L("等待额度同步", "Waiting for quota"):L("监控已暂停", "Monitoring paused")).font(.caption).foregroundStyle(.secondary)
                }
            }
            SidebarWindowTrends(windows:snapshot.mainWindows.map{SidebarUsageWindow($0,fresh:codexFresh)},tint:outer)
            if codexFresh {voucherLine}
        }
    }

    @ViewBuilder private var voucherLine: some View {
        let firstExpiry=snapshot.resetVouchers?.compactMap(\.expiresAt)
            .filter { $0.isFinite && $0>Date().timeIntervalSince1970 }.min()
        if let count=snapshot.resetCredits,count>=0 {
            HStack {
                Label(L("重置券 \(count) 次", "Resets left · \(count)"),systemImage:"ticket").monospacedDigit()
                Spacer(minLength:4)
                if count>0,let firstExpiry {
                    Text(L("最早到期", "Next expiry in"))
                    Text(Date(timeIntervalSince1970:firstExpiry),style:.relative)
                }
            }.font(.system(size:11)).foregroundStyle(.secondary).lineLimit(1)
        }
        if let credits=snapshot.credits,credits.unlimited || credits.balance != nil {
            Text("Credit \(credits.display(fresh:true,compact:true))")
                .font(.system(size:11)).foregroundStyle(.secondary).monospacedDigit()
        }
    }

    private var antigravityPreview: some View {
        let antigravity = snapshot.antigravity
        let fresh = running && antigravity?.isFresh == true
        let tint = source.tint(codex: outer)
        return VStack(alignment: .leading, spacing: 11) {
            SidebarQuotaHeading(title: source.title, symbol: source.symbol, tint: tint,
                                sampledAt: antigravity?.at, fresh: fresh)
            Text("Antigravity").font(.system(size: 10)).foregroundStyle(.secondary)
            if let group = antigravity?.groups.first(where: { $0.id == source.id }) {
                SidebarWindowTrends(windows:group.windows.map{SidebarUsageWindow($0,fresh:fresh)},tint:tint)
            } else {
                Text(running ? antigravity?.error.map(PulseL10n.message) ?? L("等待 Antigravity 同步", "Waiting for Antigravity") : L("监控已暂停", "Monitoring paused"))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var tokenCells: some View {
        let totals = SidebarTokenTotals(usage: snapshot.usage)
        return HStack(spacing: 7) {
            ForEach([SidebarTokenPeriod.today, .month]) { period in
                let amount = running && !snapshot.usageStale ? totals.tokens(for: period) : nil
                VStack(alignment: .leading, spacing: 4) {
                    Text(L(period.title + " Token", "Tokens · " + period.title)).font(.system(size: 10)).foregroundStyle(.secondary)
                    Text(amount.map { PulseUsageFormat.compact(Double($0)) } ?? "—")
                        .font(.system(size: 16, weight: .semibold, design: .rounded)).monospacedDigit()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8).background(outer.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
                .help(period == .month ? L("本月已上报 \(totals.monthReportedDays)/\(totals.monthElapsedDays) 天", "\(totals.monthReportedDays) of \(totals.monthElapsedDays) days reported this month") : L("Codex 账号今日用量", "Today’s Codex account usage"))
            }
        }
    }
}

struct SidebarDetailContent: View {
    let snapshot: PulseSnapshot
    var running = true
    var style: SidebarStyle = .glass
    var content = SidebarContent()
    var antigravityEnabled = false
    var drawsSurface = true
    var openTask: (PulseTask) -> Void = { _ in }
    var openWorkbench: () -> Void = {}
    var openSettings: () -> Void = {}
    var close: () -> Void = {}
    @State private var period: SidebarTokenPeriod = .today
    @Environment(\.ringOuterColor) private var outer
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: PulseL10n.english ? 5 : 9) {
                ViewThatFits(in: .horizontal) {
                    Label(L("用量总览", "Usage"), systemImage: "chart.bar.xaxis").fixedSize()
                    Text(L("用量总览", "Usage")).fixedSize()
                    Image(systemName: "chart.bar.xaxis").accessibilityLabel(L("用量总览", "Usage"))
                }.font(.system(size: 14, weight: .semibold)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 1)
                Picker(L("用量周期", "Usage period"), selection: $period) {
                    ForEach(SidebarTokenPeriod.allCases) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().controlSize(.small).fixedSize()
                    .accessibilityLabel(L("用量周期", "Usage period"))
                Button(action: close) { Image(systemName: "xmark").frame(width: 20, height: 22) }
                    .buttonStyle(.plain).help(L("收起（Esc）", "Close (Esc)")).accessibilityLabel(L("收起用量总览", "Close usage overview"))
            }
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        totalHeader.id("usage-total")
                        if content.shows(.quota) {
                            SidebarCodexQuotas(snapshot: snapshot, running: running, content: content)
                            if antigravityEnabled { Divider().opacity(0.65); antigravityQuotas }
                        }
                        if content.shows(.summary) {
                            HStack {
                                Text(L("\(snapshot.activeCount) 个任务运行中", "\(snapshot.activeCount) running"))
                                Spacer()
                                Text(L("今日结束 \(snapshot.completedToday)", "Ended today · \(snapshot.completedToday)"))
                            }.font(.caption).foregroundStyle(.secondary).monospacedDigit()
                        }
                        if content.shows(.tasks) {
                            Divider().opacity(0.65)
                            SidebarSessions(snapshot: snapshot, running: running, limit: content.taskLimit, open: openTask)
                        }
                        if content.shows(.trend) {
                            VStack(alignment: .leading, spacing: 7) {
                                Text(L("Codex 额度趋势", "Codex quota trend")).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                                Sparkline(points: snapshot.primary?.history ?? []).frame(height: 44)
                            }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.onChange(of: period) { _, _ in scroll.scrollTo("usage-total", anchor: .top) }
            }
            footer
        }
        .padding(17)
        .foregroundStyle(desktopReadableInk(scheme),desktopReadableInk(scheme).opacity(0.88))
        .tint(outer)
        .background { if drawsSurface { SidebarSurface(style: style) } }
    }

    private var totalHeader: some View {
        let totals = SidebarTokenTotals(usage: snapshot.usage)
        let value = totals.tokens(for: period)
        let partial = period == .month && value != nil && totals.monthReportedDays < totals.monthElapsedDays
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(L("Codex · \(period.title) Token", "Codex tokens · \(period.title)")).font(.system(size: 11, weight: .medium))
                Spacer(minLength: 6)
                if !running || snapshot.usageStale { Text(L("用量待更新", "Usage pending")).font(.system(size: 10)) }
            }.foregroundStyle(.secondary)
            Text(value.map { $0.formatted(.number.locale(PulseL10n.locale)) } ?? "—")
                .font(.system(size: 32, weight: .semibold, design: .rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.55)
            if partial {
                Text(L("已上报 \(totals.monthReportedDays)/\(totals.monthElapsedDays) 天", "Days reported · \(totals.monthReportedDays)/\(totals.monthElapsedDays)"))
                    .font(.system(size: 10)).foregroundStyle(.secondary)
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(outer.opacity(0.075), in: RoundedRectangle(cornerRadius: 13))
    }

    private var antigravityQuotas: some View {
        let sample = snapshot.antigravity
        let fresh = running && sample?.isFresh == true
        return VStack(alignment: .leading, spacing: 11) {
            SidebarQuotaHeading(title: "Antigravity", symbol: "triangle", tint: pulseCredit,
                                sampledAt: sample?.at, fresh: fresh)
            if let sample, !sample.groups.isEmpty {
                ForEach(sample.groups) { group in
                    let tint = SidebarQuotaSource(rawValue: group.id)?.tint(codex: outer) ?? pulseCredit
                    VStack(alignment: .leading, spacing: 6) {
                        Text(group.title).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                        SidebarUsageMeters(windows: group.windows.map { SidebarUsageWindow($0, fresh: fresh) },
                                           tint: tint, showReset: content.shows(.reset))
                    }
                }
            } else {
                Text(running ? sample?.error.map(PulseL10n.message) ?? L("等待 Antigravity 同步", "Waiting for Antigravity") : L("监控已暂停", "Monitoring paused"))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button(action: openWorkbench) {
                Label(L("额度工作台", "Quota & Usage"), systemImage: "arrow.up.left.and.arrow.down.right")
                    .padding(.horizontal, 9).padding(.vertical, 5)
                    .background(outer.opacity(0.10), in: Capsule())
            }.buttonStyle(.plain).fixedSize()
            Spacer(minLength: 0)
            Button(action: openSettings) {
                Image(systemName: "slider.horizontal.3").frame(width: 25, height: 24)
            }.buttonStyle(.plain).help(L("侧边栏与玻璃设置", "Sidebar and glass settings")).accessibilityLabel(L("侧边栏与玻璃设置", "Sidebar and glass settings"))
        }.font(.system(size: 11, weight: .medium))
    }
}
