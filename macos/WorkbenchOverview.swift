import SwiftUI

struct WorkbenchOverview: View {
    @ObservedObject var model: PulseModel
    private var snapshot: PulseSnapshot { model.snapshot }
    private var theme: PulseStyle { model.desktopPreferences.style }
    private var fresh: Bool { model.running && !snapshot.stale }
    private var currentTasks: Bool { model.running && !snapshot.taskSampleStale && snapshot.taskError == nil }

    var body: some View {
        let summary = OverviewSummary(model: model, snapshot: snapshot, running: model.running, fresh: fresh,
                                      usageStale: snapshot.usageStale, day: Calendar.current.startOfDay(for: Date()),
                                      resetsDue: snapshot.windows.filter { ($0.reset ?? .infinity) <= Date().timeIntervalSince1970 }.count)
        GeometryReader { geometry in
            let side = min(390, max(277, (geometry.size.width - 52) * 0.37))
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 12) {
                        Text("总览").font(.system(size: 29, weight: .bold)).accessibilityAddTraits(.isHeader)
                        Text(Date(), format: .dateTime.locale(Locale(identifier: "zh_CN")).month().day().weekday(.wide))
                            .font(.callout).foregroundStyle(.secondary)
                        Spacer()
                        PulseLayoutControl(layout: theme.layout) { model.saveDesktopSettings(["overviewLayout": $0.rawValue]) }
                    }
                    switch theme.layout {
                    case .balanced:
                        HStack(alignment: .top, spacing: 16) {
                            queue
                            VStack(spacing: 14) {
                                summary.equatable()
                                if theme.showDevice { device }
                            }.frame(width: side)
                        }
                    case .quotaFirst:
                        summary.ribbonOnly().equatable()
                        HStack(alignment: .top, spacing: 16) {
                            queue
                            VStack(spacing: 14) {
                                summary.equatable()
                                if theme.showDevice { device }
                            }.frame(width: side)
                        }
                    case .focus:
                        queue
                    }
                }.padding(26).frame(maxWidth: 1450, alignment: .leading).frame(maxWidth: .infinity)
            }.id(theme.layout)
        }
    }

    private var queue: some View {
        let rows = WorkbenchTasks.overview(snapshot.tasks).prefix(theme.queueLimit)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("任务动态").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { model.openTasks(search: true) } label: {
                    Image(systemName: "magnifyingglass").frame(width: 28, height: 26).contentShape(Rectangle())
                }.buttonStyle(WorkbenchRowButtonStyle()).foregroundStyle(.secondary)
                    .keyboardShortcut("f", modifiers: .command).accessibilityLabel("搜索全部任务").help("搜索全部任务  ⌘F")
                WorkbenchCardLink(title: "全部任务") { model.openTasks() }
            }.padding(.horizontal, 18).padding(.top, 14)
            HStack(spacing: 6) {
                statusMetric(.attention, icon: "bell.badge", tint: workbenchAmber)
                statusMetric(.active, icon: "waveform.path.ecg", tint: theme.accent)
                statusMetric(.completed, icon: "checkmark.circle", tint: .secondary)
            }.padding(.horizontal, 14).padding(.vertical, 12)
            WorkbenchTaskFreshness(snapshot: snapshot, running: model.running).padding(.horizontal, 14)
            if snapshot.hasWorkbenchTaskSample && !rows.isEmpty {
                HStack {
                    Text("最近会话").font(.subheadline.weight(.semibold))
                    Spacer()
                    if currentTasks { Text("今日结束 \(snapshot.completedToday) 轮").font(.caption).foregroundStyle(.secondary) }
                }.padding(.horizontal, 20).padding(.vertical, 8)
            }
            if rows.isEmpty {
                if snapshot.hasWorkbenchTaskSample {
                    WorkbenchEmptyState(title: "还没有任务记录", detail: "在 Codex 开始一个会话后，任务状态会出现在这里。", symbol: "bubble.left.and.bubble.right")
                }
            } else {
                ForEach(rows) { task in
                    OverviewTaskRow(model: model, task: task, currentTasks: currentTasks,
                                    today: Calendar.current.startOfDay(for: Date())).equatable()
                    if task.id != rows.last?.id { Divider().padding(.leading, 60).padding(.trailing, 18) }
                }
            }
        }.padding(.bottom, 12).workbenchCard(inset: 0)
    }

    private func statusMetric(_ filter: TaskStatusFilter, icon: String, tint: Color) -> some View {
        let count = snapshot.hasWorkbenchTaskSample ? String(snapshot.tasks.filter(filter.matches).count) : "—"
        let ink: Color = currentTasks ? tint : .secondary
        return Button { model.openTasks(filter) } label: {
            VStack(alignment: .leading, spacing: 6) {
                Label(filter.title, systemImage: icon).font(.callout.weight(.medium))
                    .foregroundStyle(ink).lineLimit(1)
                HStack(alignment: .lastTextBaseline) {
                    Text(count).font(.system(size: 29, weight: .semibold, design: .rounded)).monospacedDigit()
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                }
            }.padding(11).frame(maxWidth: .infinity, alignment: .leading)
                .background(ink.opacity(0.075), in: RoundedRectangle(cornerRadius: min(12, theme.cornerRadius)))
        }.buttonStyle(WorkbenchRowButtonStyle())
            .accessibilityLabel(snapshot.hasWorkbenchTaskSample ? "\(filter.title)，\(count) 个会话" : "\(filter.title)，等待数据")
            .accessibilityHint("在任务页筛选这些会话")
    }

    private var device: some View {
        Button { model.route = .devices } label: {
            HStack(spacing: 10) {
                Image(systemName: "keyboard").font(.title3).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.selectedDevice?.name ?? "键盘联动").font(.callout.weight(.medium)).lineLimit(1)
                    Text(deviceSummary).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }.padding(.horizontal, 8).padding(.vertical, 9)
        }.buttonStyle(WorkbenchRowButtonStyle()).accessibilityHint("查看设备")
    }

    private var deviceSummary: String {
        if model.selectedDeviceKey == nil { return "尚未选择设备" }
        if !model.running || model.deviceInventory.isStale() { return "设备状态待刷新" }
        if model.deviceInventory.activeKey == model.selectedDeviceKey { return snapshot.keyboard.message }
        return model.lighting ? "等待联动" : "灯光关闭"
    }
}

private struct OverviewTaskRow: View, Equatable {
    let model: PulseModel
    let task: PulseTask
    let currentTasks: Bool
    let today: Date
    @Environment(\.pulseStyle) private var theme

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.model === rhs.model && lhs.task == rhs.task && lhs.currentTasks == rhs.currentTasks && lhs.today == rhs.today
    }

    var body: some View {
        let tint = currentTasks ? task.workbenchTint(accent: theme.accent) : .secondary
        let title = task.workbenchTitle
        let canOpen = WorkbenchTasks.taskURL(for: task) != nil
        return HStack(spacing: 2) {
            Button { model.openTasks(selecting: task.id) } label: {
                HStack(spacing: 10) {
                    Image(systemName: task.workbenchSymbol).font(.system(size: 14, weight: .medium))
                        .foregroundStyle(tint)
                        .frame(width: 32, height: 32)
                        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 9))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title).font(.system(size: 14, weight: .medium)).lineLimit(1)
                        HStack(spacing: 6) {
                            Text(workbenchDate(task.at)).lineLimit(1)
                            if task.comparableTokens != nil { Text("·"); Text(task.tokenLabel).lineLimit(1).frame(width: 94, alignment: .leading) }
                        }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    Text(task.label).font(.caption.weight(.medium)).foregroundStyle(tint).fixedSize()
                }.padding(.leading, 8).padding(.trailing, 5).padding(.vertical, theme.rowSpacing)
            }.buttonStyle(WorkbenchRowButtonStyle())
                .help(title).accessibilityLabel("\(title)，\(task.label)，\(workbenchDate(task.at))")
                .accessibilityHint("在任务页查看详情")
            Button { model.openTask(task) } label: {
                Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .semibold))
                    .frame(width: 28, height: 30).contentShape(Rectangle())
            }.foregroundStyle(.secondary).buttonStyle(WorkbenchRowButtonStyle()).disabled(!canOpen)
                .help(canOpen ? "在 Codex 中打开" : "缺少有效会话标识")
                .accessibilityLabel("在 Codex 中打开\(title)")
        }.padding(.horizontal, 10)
    }

}

private struct OverviewSummary: View, Equatable {
    let model: PulseModel
    let snapshot: PulseSnapshot
    let running: Bool
    let fresh: Bool
    let usageStale: Bool
    let day: Date
    let resetsDue: Int
    var ribbon = false
    @Environment(\.pulseStyle) private var theme

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        let a = lhs.snapshot, b = rhs.snapshot
        return lhs.ribbon == rhs.ribbon && lhs.model === rhs.model && lhs.running == rhs.running && lhs.fresh == rhs.fresh
            && lhs.usageStale == rhs.usageStale && lhs.day == rhs.day && lhs.resetsDue == rhs.resetsDue
            && a.windows == b.windows && a.quotaAt == b.quotaAt && a.credits == b.credits
            && a.resetCredits == b.resetCredits && a.usage == b.usage
    }

    func ribbonOnly() -> Self {
        var copy = self
        copy.ribbon = true
        return copy
    }

    var body: some View {
        if ribbon { quotaRibbon }
        else {
            if theme.layout == .balanced { quota } else { balance }
            if theme.showAccount { account }
        }
    }

    private var quota: some View {
        let window = snapshot.workbenchWindow(selectedID: nil)
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("套餐额度").font(.headline)
                Spacer()
                WorkbenchCardLink(title: "明细") { model.openQuota(.windows) }
            }
            if let window {
                Button { model.openQuota(.windows, selectedID: window.id) } label: {
                    HStack(spacing: 14) {
                        SummaryDial(remaining: window.remaining, fresh: fresh, tint: theme.accent)
                            .frame(width: 86, height: 86)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(window.name).font(.callout.weight(.medium)).lineLimit(1)
                            Text("\(window.label) · \(fresh ? "剩余" : "上次剩余")").font(.subheadline).foregroundStyle(.secondary)
                            resetLabel(window)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }.buttonStyle(WorkbenchRowButtonStyle())
                    .accessibilityHint("查看该额度窗口")
                if let second = snapshot.mainWindows.first(where: { $0.id != window.id }) {
                    Button { model.openQuota(.windows, selectedID: second.id) } label: {
                        HStack(spacing: 10) {
                            Text(second.label).font(.callout).foregroundStyle(.secondary).fixedSize()
                            WorkbenchMeter(fraction: second.remaining / 100, tint: fresh ? theme.accent : .secondary)
                            Text("\(second.remaining, specifier: "%.0f")%").font(.callout.monospacedDigit().weight(.medium))
                        }.padding(.vertical, 4)
                    }.buttonStyle(WorkbenchRowButtonStyle()).accessibilityHint("查看\(second.label)额度趋势")
                }
                if theme.showTrend && window.history.count >= 2 {
                    Button { model.openQuota(.windows, selectedID: window.id) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(window.label) · 近一小时").font(.caption).foregroundStyle(.secondary)
                            Sparkline(points: window.history, tint: fresh ? theme.accent : .secondary).frame(height: 36)
                        }
                    }.buttonStyle(WorkbenchRowButtonStyle()).accessibilityLabel("查看\(window.label)的近一小时趋势")
                }
            } else {
                Text(running ? "等待额度数据" : "监控已暂停").font(.title3.weight(.medium)).foregroundStyle(.secondary)
            }
            Divider()
            balanceLines
        }.workbenchCard(inset: 18, accent: fresh ? theme.accent : nil)
    }

    @ViewBuilder private func resetLabel(_ window: QuotaWindow) -> some View {
        if fresh {
            Text(window.reset.map { $0 > Date().timeIntervalSince1970 ? workbenchDate($0) + " 重置" : "重置时间已到 · 等待同步" } ?? "重置时间未提供")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        } else {
            Text("上次采样 \(workbenchDate(snapshot.quotaAt))").font(.caption).foregroundStyle(workbenchAmber)
        }
    }

    var quotaRibbon: some View {
        let windows = snapshot.mainWindows.isEmpty ? snapshot.windows.prefix(2) : snapshot.mainWindows.prefix(2)
        return HStack(spacing: 14) {
            if windows.isEmpty {
                Button { model.openQuota(.windows) } label: {
                    Label("等待额度数据", systemImage: "clock").workbenchCard()
                }.buttonStyle(WorkbenchRowButtonStyle())
            }
            ForEach(windows) { window in
                Button { model.openQuota(.windows, selectedID: window.id) } label: {
                    HStack(spacing: 16) {
                        SummaryDial(remaining: window.remaining, fresh: fresh, tint: theme.accent).frame(width: 74, height: 74)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(window.name) · \(window.label)").font(.headline)
                            resetLabel(window)
                            if theme.showTrend && window.history.count >= 2 {
                                Sparkline(points: window.history, tint: fresh ? theme.accent : .secondary).frame(height: 30)
                                    .accessibilityLabel("近一小时剩余额度趋势")
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }.workbenchCard(inset: 18, accent: fresh ? theme.accent : nil)
                }.buttonStyle(WorkbenchRowButtonStyle()).accessibilityHint("查看额度明细")
            }
        }
    }

    private var balance: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("余额与重置券").font(.headline)
            balanceLines
        }.workbenchCard(inset: 18)
    }

    private var balanceLines: some View {
        Button { model.openQuota(.windows, revealReset: true) } label: {
            VStack(spacing: 10) {
                HStack {
                    Text("Credit 余额")
                    Spacer()
                    Text(snapshot.credits?.display(fresh: fresh) ?? "—").fontWeight(.semibold).foregroundStyle(fresh ? theme.companion : .secondary)
                }
                HStack {
                    Text("可用重置次数")
                    Spacer()
                    Text(fresh ? snapshot.resetCredits.map { "\($0) 次" } ?? "—" : "—").fontWeight(.medium)
                }
            }.font(.callout).monospacedDigit()
        }.buttonStyle(WorkbenchRowButtonStyle()).accessibilityHint("查看余额与重置券")
    }

    private var account: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("账号用量").font(.headline)
                Spacer()
                WorkbenchCardLink(title: "时段分析") { model.openQuota(.history) }
            }
            Button { model.openQuota(.account) } label: {
                AccountUsageSummary(snapshot: snapshot, running: running)
            }.buttonStyle(WorkbenchRowButtonStyle()).accessibilityHint("查看每日和每周 Token 用量")
        }.workbenchCard(inset: 18)
    }

}

struct SummaryDial: View {
    let remaining: Double
    let fresh: Bool
    let tint: Color
    var body: some View {
        let color: Color = !fresh ? .secondary : remaining <= 10 ? .red : tint
        ZStack {
            Circle().stroke(color.opacity(0.14), lineWidth: 7)
            Circle().trim(from: 0, to: max(0, min(1, remaining / 100)))
                .stroke(color, style: StrokeStyle(lineWidth: 7, lineCap: .round)).rotationEffect(.degrees(-90))
            Text("\(remaining, specifier: "%.0f")%").font(.system(size: 21, weight: .semibold, design: .rounded))
                .monospacedDigit().foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.65).padding(5)
        }.padding(4).accessibilityElement(children: .ignore)
            .accessibilityLabel("\(fresh ? "剩余" : "上次剩余") \(remaining, specifier: "%.0f")%")
    }
}
