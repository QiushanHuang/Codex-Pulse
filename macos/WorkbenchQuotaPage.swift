import Charts
import SwiftUI

struct WorkbenchQuotaPage: View {
    @ObservedObject var model: PulseModel
    @Binding var section: WorkbenchQuotaSection
    @Binding var selectedID: String?
    @State private var refreshPending = false
    @State private var showPrecision = false
    @Environment(\.quotaPrecision) private var precision
    private var snapshot: PulseSnapshot { model.snapshot }
    private var stale: Bool { !model.running || snapshot.stale }
    @Environment(\.pulseStyle) private var theme

    var body: some View {
        GeometryReader { geometry in
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    WorkbenchHeader(title: L("额度与用量", "Quota & Usage"))
                    if section != .account {
                        Button { showPrecision.toggle() } label: {
                            Label(L("小数位 · ", "Decimals · ") + precision.title, systemImage: "percent")
                        }
                        .accessibilityHint(L("分别调整总览与详情、侧边栏、便签与圆环的额度小数位", "Set quota precision separately for the workbench, sidebar and sticky cards"))
                        .popover(isPresented: $showPrecision, arrowEdge: .bottom) {
                            QuotaPrecisionPanel(model: model) { showPrecision = false }
                        }
                    }
                    if section == .windows { refreshButton }
                }
                Picker(L("查看内容", "View"), selection: $section) {
                    ForEach(WorkbenchQuotaSection.allCases) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().fixedSize().accessibilityLabel(L("额度与用量板块", "Quota and usage sections"))
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                        switch section {
                        case .windows: windowContent(width: geometry.size.width - 56)
                        case .account: AccountUsageHistory(snapshot: snapshot, running: model.running)
                        case .history:
                            #if PULSE_DESKTOP_PREVIEW
                            UsageTimelineView(snapshot: snapshot, fixture: DesktopFixture.usageHistory)
                            #else
                            UsageTimelineView(snapshot: snapshot)
                            #endif
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 2)
                    }.id(section)
                    .onChange(of: model.resetRevealID, initial: true) { _, id in
                        guard let id, section == .windows else { return }
                        DispatchQueue.main.async {
                            guard model.resetRevealID == id, model.route == .quota, section == .windows else { return }
                            proxy.scrollTo("quota-reset", anchor: .bottom)
                            model.resetRevealID = nil
                        }
                    }
                }
            }.padding(28)
        }
    }

    private var refreshButton: some View {
        Button { model.requestQuotaRefresh() } label: {
            Label(refreshPending ? L("已请求刷新", "Refresh requested") : L("刷新额度", "Refresh quota"), systemImage: "arrow.clockwise")
        }.disabled(model.isPreview || !model.running || model.resetBusy || refreshPending)
            .task(id: model.quotaRefreshRequestedAt) {
                let remaining = model.quotaRefreshRequestedAt + 5 - Date().timeIntervalSince1970
                refreshPending = remaining > 0
                guard remaining > 0 else { return }
                do { try await Task.sleep(for: .seconds(min(remaining, 5))) } catch { return }
                refreshPending = false
            }
    }

    @ViewBuilder private func windowContent(width: CGFloat) -> some View {
        if !model.running {
            WorkbenchNotice(message: L("监控已暂停。下方保留最近采样。", "Monitoring paused. Showing the last sample."), symbol: "pause.circle")
        } else if snapshot.generatedAt > 0, let error = snapshot.quotaError {
            WorkbenchNotice(message: L("额度更新失败。\(error)", "Could not refresh quota. \(PulseL10n.message(error))"), symbol: "exclamationmark.triangle")
        } else if stale && !snapshot.windows.isEmpty {
            WorkbenchNotice(message: L("额度待更新。当前显示上次采样的余量。", "Quota is out of date. Showing the last recorded balance."), symbol: "clock")
        }
        if let selected = snapshot.workbenchWindow(selectedID: selectedID) {
            let count = min(snapshot.windows.count, max(1, Int((width + 12) / 270)))
            let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: count)
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(snapshot.windows) { window in
                    let isSelected = window.id == selected.id
                    if snapshot.windows.count == 1 {
                        windowSummary(window, selected: false)
                    } else {
                        Button { selectedID = window.id } label: {
                            windowSummary(window, selected: isSelected)
                        }.buttonStyle(WorkbenchRowButtonStyle())
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                            .accessibilityHint(L("显示此窗口的趋势和消耗估算", "Show the trend and usage estimates for this window"))
                    }
                }
            }
            QuotaWindowTrend(quota: selected, stale: stale, sampledAt: snapshot.quotaAt).id(selected.id)
        } else {
            WorkbenchEmptyState(title: L("等待额度数据", "Waiting for quota"), detail: L("登录 Codex 后可在这里查看套餐窗口。", "Sign in to Codex to see your quota windows."), symbol: "gauge.with.dots.needle.0percent")
                .workbenchCard()
        }
        if model.desktopPreferences.antigravityEnabled {
            AntigravityQuotaList(sample: snapshot.antigravity, running: model.running)
                .desktopAppearance(model.desktopPreferences)
                .workbenchCard(inset: 16)
        }
        QuotaResetCard(model: model).id("quota-reset")
        let resets = snapshot.events.filter { $0.kind == "reset" }.suffix(5).reversed()
        if !resets.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("最近额度重置", "Recent quota resets")).font(.headline)
                ForEach(Array(resets.enumerated()), id: \.offset) { _, event in
                    HStack {
                        Text(PulseL10n.message(event.message))
                        Spacer()
                        Text(workbenchDate(event.at)).foregroundStyle(.secondary)
                    }.font(.callout)
                }
            }.workbenchCard()
        }
    }

    private func windowSummary(_ window: QuotaWindow, selected: Bool) -> some View {
        let tint: Color = stale ? .secondary : theme.accent
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("\(window.name) · \(window.displayLabel)").font(.headline)
                Spacer()
                if snapshot.windows.count > 1 {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? theme.accent : Color.secondary).accessibilityHidden(true)
                }
            }
            HStack(alignment: .lastTextBaseline, spacing: 6) {
                Text(precision.percent(window.remaining))
                    .font(.system(size: 34, weight: .semibold, design: .rounded)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.76)
                Text(stale ? L("上次剩余", "last known") : L("剩余", "remaining")).font(.callout).foregroundStyle(.secondary)
            }
            WorkbenchMeter(fraction: window.remaining / 100, tint: tint)
            Label(window.reset.map { $0 > Date().timeIntervalSince1970 ? L("\(workbenchDate($0)) 重置", "Resets \(workbenchDate($0))") : L("重置时间已到 · 等待同步", "Reset due · Waiting for sync") } ?? L("重置时间未提供", "Reset time unavailable"), systemImage: "arrow.clockwise")
                .font(.caption).foregroundStyle(.secondary)
        }.workbenchCard(inset: 16, accent: selected ? tint : nil, selected: selected)
    }
}

struct QuotaPrecisionPanel: View {
    @ObservedObject var model: PulseModel
    let close: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Text(L("额度小数位", "Quota decimal places")).font(.headline)
                Spacer()
                Text(L("示例 74.26%", "Example 74.26%")).font(.caption).foregroundStyle(.secondary)
            }
            ForEach(QuotaSurface.allCases) { surface in
                QuotaPrecisionPicker(model: model, surface: surface)
            }
            Divider()
            Text(L("自动模式最多显示两位小数。来源只提供整数时，选 1 位或 2 位会在末尾补零。", "Auto shows up to two decimal places. With whole-number readings, fixed precision adds trailing zeros."))
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button(L("完成", "Done"), action: close).keyboardShortcut(.defaultAction)
            }
        }.padding(18).frame(width: PulseL10n.english ? 516 : 466)
    }
}

private struct QuotaWindowTrend: View {
    let quota: QuotaWindow
    let stale: Bool
    let sampledAt: Double
    @State private var inspectedAt: Date?
    @Environment(\.quotaPrecision) private var precision
    @Environment(\.pulseStyle) private var theme
    private var tint: Color { stale ? .secondary : theme.accent }
    private var inspectedPoint: QuotaPoint? {
        guard let timestamp = inspectedAt?.timeIntervalSince1970 else { return nil }
        return quota.history.min { abs($0.at - timestamp) < abs($1.at - timestamp) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 5) {
                Text(L("\(quota.displayLabel) · 近一小时趋势", "\(quota.displayLabel) · Last hour")).font(.headline)
                PulseInfo(title: L("额度趋势", "Quota trend"), message: L("图中为本机观测到的剩余百分比。选择图上的位置可查看采样值。消耗速度和耗尽时间根据近期连续观测估算。", "This Mac tracks the remaining percentage. Select a point to see its value. Recent consecutive samples determine the estimated usage rate and time left."))
                Spacer()
                if let point = inspectedPoint {
                    Text("\(workbenchDate(point.at)) · \(precision.percent(point.remaining))")
                        .font(.caption.monospacedDigit())
                } else {
                    Text(L("\(quota.history.count) 次采样", "\(quota.history.count) \(quota.history.count == 1 ? "sample" : "samples")")).font(.caption).foregroundStyle(.secondary)
                }
            }
            if quota.history.count >= 2 {
                historyChart.frame(height: 116)
            } else {
                Text(L("等待更多采样以绘制趋势", "Waiting for more samples to plot a trend")).font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 70)
            }
            Divider()
            HStack(alignment: .top, spacing: 14) {
                statistic(L("已使用", "Used"), precision.percent(quota.used))
                statistic(L("近期消耗速度", "Recent usage rate"), estimate(quota.burnRate, format: L("%.1f 百分点 / 小时", "%.1f percentage points/hr")))
                statistic(L("预计耗尽", "Time left"), estimate(quota.hoursLeft, format: L("约 %.1f 小时后", "About %.1f hr")))
            }
            HStack {
                Text(L("最近采样 \(workbenchDate(sampledAt, includeYear: true))", "Last sample \(workbenchDate(sampledAt, includeYear: true))"))
                if (precision == .one || precision == .two) && quota.remaining.rounded() == quota.remaining {
                    Spacer()
                    Text(L("本次采样为整数，小数位已补零", "Whole-number reading with trailing zeros"))
                }
            }.font(.caption).foregroundStyle(.secondary)
        }.workbenchCard()
    }

    private var historyChart: some View {
        let scale = QuotaTrendScale(points: quota.history)
        return Chart {
            ForEach(Array(quota.history.enumerated()), id: \.offset) { _, point in
                let at = Date(timeIntervalSince1970: point.at)
                AreaMark(x: .value(L("时间", "Time"), at), yStart: .value(L("下界", "Lower bound"), scale.lower), yEnd: .value(L("剩余", "remaining"), point.remaining))
                    .foregroundStyle(LinearGradient(colors: [tint.opacity(0.18), tint.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                    .accessibilityHidden(true)
                LineMark(x: .value(L("时间", "Time"), at), y: .value(L("剩余", "remaining"), point.remaining))
                    .lineStyle(StrokeStyle(lineWidth: 2)).foregroundStyle(tint)
            }
            if let point = inspectedPoint {
                let at = Date(timeIntervalSince1970: point.at)
                RuleMark(x: .value(L("选中时间", "Selected time"), at)).foregroundStyle(.secondary.opacity(0.5))
                PointMark(x: .value(L("时间", "Time"), at), y: .value(L("剩余", "remaining"), point.remaining)).foregroundStyle(tint)
            }
        }
        .chartYScale(domain: scale.lower...scale.upper)
        .chartYAxis {
            AxisMarks(position: .leading, values: [scale.lower, (scale.lower + scale.upper) / 2, scale.upper]) { value in
                AxisGridLine()
                AxisValueLabel(anchor: .trailing) {
                    if let number = value.as(Double.self) { Text(precision.percent(number)) }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 5)) { tick in
                AxisValueLabel(anchor: .top) {
                    if let at = tick.as(Date.self) { Text(at, format: .dateTime.locale(PulseL10n.locale).hour().minute()) }
                }
            }
        }
        .chartXSelection(value: $inspectedAt)
        .accessibilityLabel(L("\(quota.name) \(quota.displayLabel) 剩余额度趋势", "\(quota.name) \(quota.displayLabel) remaining quota trend"))
    }

    private func statistic(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.callout.weight(.medium)).monospacedDigit()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func estimate(_ value: Double?, format: String) -> String {
        guard !stale else { return L("待更新", "Out of date") }
        guard quota.history.count >= 2, let value, value.isFinite, value >= 0 else { return L("暂不可估算", "Not enough data") }
        return String(format: format, value)
    }
}
