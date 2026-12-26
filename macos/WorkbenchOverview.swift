import SwiftUI

struct WorkbenchOverview: View {
    @ObservedObject var model: PulseModel
    @Binding var selection: OverviewSelection
    private var snapshot: PulseSnapshot { model.snapshot }
    private var theme: PulseStyle { model.desktopPreferences.style }
    private var fresh: Bool { model.running && !snapshot.stale }
    private var currentTasks: Bool { model.running && !snapshot.taskSampleStale && snapshot.taskError == nil }

    var body: some View {
        GeometryReader { geometry in
            let side = min(390, max(277, (geometry.size.width - 52) * 0.37))
            let tall = geometry.size.height >= 800
            // Grow the header gradually so that expanding the window never costs a visible row.
            let expansion = min(1, max(0, (geometry.size.height - (theme.layout == .quotaFirst ? 735 : 640)) / 160))
            let summary = OverviewSummary(model: model, snapshot: snapshot, running: model.running, fresh: fresh,
                usageStale: snapshot.usageStale, day: Calendar.current.startOfDay(for: Date()),
                resetsDue: snapshot.windows.filter { ($0.reset ?? .infinity) <= Date().timeIntervalSince1970 }.count,
                expanded: tall)
            VStack(alignment: .leading, spacing: 12 + 4 * expansion) {
                header
                if theme.layout == .quotaFirst {
                    summary.ribbonOnly().equatable()
                }
                HStack(alignment: .top, spacing: 16) {
                    queue(expansion: expansion)
                    if theme.layout != .focus {
                        ViewThatFits(in: .vertical) {
                            if theme.showAccount && tall && snapshot.tasks.contains(where: { ($0.comparableTokens ?? 0) > 0 }) {
                                VStack(spacing: 14) {
                                    summary.equatable()
                                    OverviewTokenLeaders(model: model, tasks: snapshot.tasks, current: currentTasks)
                                    if theme.showDevice { device }
                                }.fixedSize(horizontal: false, vertical: true)
                            }
                            ScrollView {
                                VStack(spacing: 14) {
                                    summary.equatable()
                                    if theme.showDevice { device }
                                }.padding(.bottom, 1)
                            }.scrollBounceBehavior(.basedOnSize)
                        }.frame(width: side, alignment: .top)
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }.padding(.horizontal, 24).padding(.vertical, 16 + 6 * expansion)
                .frame(maxWidth: 1450, maxHeight: .infinity, alignment: .topLeading)
                .frame(maxWidth: .infinity)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text("总览").font(.system(size: 29, weight: .bold)).accessibilityAddTraits(.isHeader)
            Text(Date().formatted(.dateTime.locale(Locale(identifier: "zh_CN")).month().day().weekday(.wide)))
                .font(.callout).foregroundStyle(.secondary)
            Spacer()
            PulseLayoutControl(layout: theme.layout) { model.saveDesktopSettings(["overviewLayout": $0.rawValue]) }
        }
    }

    private func queue(expansion: CGFloat) -> some View {
        let rows = selection.rows(in: snapshot.tasks, style: theme)
        let filtered = selection.filter != .all
        let total = snapshot.tasks.filter(selection.filter.matches).count
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("任务动态").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { model.openTasks(search: true) } label: {
                    Image(systemName: "magnifyingglass").frame(width: 28, height: 26).contentShape(Rectangle())
                }.buttonStyle(WorkbenchRowButtonStyle()).foregroundStyle(.secondary)
                    .keyboardShortcut("f", modifiers: .command).accessibilityLabel("搜索全部任务").help("搜索全部任务  ⌘F")
                WorkbenchCardLink(title: "全部任务") { model.openTasks() }
            }.padding(.horizontal, 18).padding(.top, 8 + 6 * expansion)
            HStack(spacing: 8) {
                statusMetric(.attention, icon: "bell.badge", tint: workbenchAmber, expansion: expansion)
                statusMetric(.active, icon: "waveform.path.ecg", tint: theme.accent, expansion: expansion)
                statusMetric(.completed, icon: "checkmark.circle", tint: .secondary, expansion: expansion)
            }.padding(.horizontal, 14).padding(.vertical, 8 + 4 * expansion)
            WorkbenchTaskFreshness(snapshot: snapshot, running: model.running).padding(.horizontal, 14)
            if snapshot.hasWorkbenchTaskSample {
                HStack(spacing: 7) {
                    Text(filtered ? selection.filter.title : "全部会话").font(.callout.weight(.semibold))
                    Text("\(total)").font(.caption.weight(.medium).monospacedDigit()).foregroundStyle(.secondary)
                    if filtered {
                        Button { selection.toggle(.all) } label: { Image(systemName: "xmark.circle.fill").frame(width: 22,height: 22) }
                            .buttonStyle(.plain).foregroundStyle(.secondary)
                            .accessibilityLabel("清除状态筛选").help("清除状态筛选")
                    }
                    Spacer(minLength: 4)
                    Menu {
                        Picker("排序", selection: $selection.order) {
                            ForEach(OverviewOrder.allCases) { Text($0.rawValue).tag($0) }
                        }
                    } label: { Label(selection.order.rawValue, systemImage: "arrow.up.arrow.down") }
                        .fixedSize().menuStyle(.borderlessButton).font(.callout)
                        .accessibilityLabel("会话排序，\(selection.order.rawValue)")
                }.padding(.horizontal, 19).frame(height: 34)
            }
            if rows.isEmpty {
                if snapshot.hasWorkbenchTaskSample {
                    VStack(spacing: 12) {
                        Image(systemName: filtered ? "line.3.horizontal.decrease.circle" : "bubble.left.and.bubble.right")
                            .font(.title).foregroundStyle(.secondary)
                        Text(filtered ? "没有符合条件的会话" : "还没有任务记录").font(.headline)
                        if filtered { Button("显示全部会话") { selection.toggle(.all) } }
                    }.frame(maxWidth: .infinity).padding(.vertical, 22)
                }
            } else {
                Divider()
                OverviewList(model: model, rows: rows, current: currentTasks,
                             completed: snapshot.completedToday, total: total, filter: selection.filter,
                             firstVisible: $selection.firstVisibleID)
                    .id(selection.filter.id + "/" + selection.order.rawValue)
            }
        }.padding(.bottom, rows.isEmpty ? 14 : 0).workbenchCard(inset: 0)
    }

    private func statusMetric(_ filter: TaskStatusFilter, icon: String, tint: Color, expansion: CGFloat) -> some View {
        let compact = expansion < 0.62
        let count = snapshot.hasWorkbenchTaskSample ? String(snapshot.tasks.filter(filter.matches).count) : "—"
        let ink: Color = currentTasks ? tint : .secondary
        let selected = selection.filter == filter
        let shape = RoundedRectangle(cornerRadius: min(12, theme.cornerRadius), style: .continuous)
        return Button { selection.toggle(filter) } label: {
            let label = Label(filter.title, systemImage: icon).font(.callout.weight(.medium))
                .foregroundStyle(ink).lineLimit(1)
            let number = Text(count).font(.system(size: 20 + 9 * expansion, weight: .semibold, design: .rounded))
                .monospacedDigit()
            Group {
                if compact { HStack(spacing: 4) { label; Spacer(minLength: 0); number } }
                else {
                    VStack(alignment: .leading, spacing: 2 + 4 * expansion) {
                        label
                        HStack(alignment: .lastTextBaseline) {
                            number
                            Spacer(minLength: 0)
                            if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(ink) }
                        }
                    }
                }
            }.padding(.horizontal, 9 + 3 * expansion)
                .frame(maxWidth: .infinity, alignment: .leading).frame(height: 42 + 38 * expansion)
                .background(ink.opacity(selected ? 0.16 : 0.075), in: shape)
                .overlay { if selected { shape.strokeBorder(ink, lineWidth: 1.5) } }
        }.buttonStyle(WorkbenchRowButtonStyle()).disabled(!snapshot.hasWorkbenchTaskSample)
            .accessibilityLabel("\(filter.title)，\(count) 个会话").accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityHint(selected ? "再次选择显示全部会话" : "在总览筛选会话")
            .help(selected ? "取消筛选" : "只看\(filter.title)的会话")
    }

    private var device: some View {
        Button { model.route = .devices } label: {
            HStack(spacing: 11) {
                Image(systemName: "keyboard").font(.title3)
                    .foregroundStyle(model.lightingActive ? theme.accent : .secondary)
                    .frame(width: 32, height: 32)
                    .background(theme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.selectedDevice?.name ?? "键盘联动").font(.callout.weight(.medium)).lineLimit(1)
                    Text(deviceSummary).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }.workbenchCard(inset: 15)
        }.buttonStyle(WorkbenchRowButtonStyle()).accessibilityHint("查看设备").help(model.keyboardStatusMessage)
    }

    private var deviceSummary: String {
        guard model.selectedDeviceKey != nil else { return "尚未选择设备" }
        if !model.running || model.deviceInventory.isStale() { return "设备状态待刷新" }
        if !model.deviceReady { return model.keyboardStatusMessage }
        return model.keyboardProvider.title + " · " + (model.lightingActive ? "联动中" : model.lighting ? "等待联动" : "灯光关闭")
    }
}

private struct OverviewList: View {
    let model: PulseModel
    let rows: [PulseTask]
    let current: Bool
    let completed: Int
    let total: Int
    let filter: TaskStatusFilter
    @Binding var firstVisible: String?
    @Environment(\.pulseStyle) private var theme

    var body: some View {
        let day = Calendar.current.startOfDay(for: Date())
        GeometryReader { proxy in
            let viewport = OverviewViewport(height: proxy.size.height - 34,
                                            compact: theme.compactRows, count: rows.count)
            let start = viewport.start(firstVisible.flatMap { id in rows.firstIndex { $0.id == id } } ?? 0)
            VStack(spacing: 0) {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(rows) { task in
                            OverviewTaskRow(model: model, task: task, currentTasks: current, today: day)
                                .equatable().frame(height: viewport.rowHeight)
                                .overlay(alignment: .bottom) {
                                    if task.id != rows.last?.id { Divider().padding(.leading, 60).padding(.trailing, 18) }
                                }
                                .id(task.id)
                        }
                    }.scrollTargetLayout()
                }
                .scrollPosition(id: $firstVisible, anchor: .top)
                .scrollTargetBehavior(.viewAligned(limitBehavior: .never))
                .scrollBounceBehavior(.basedOnSize)
                .onChange(of: rows.map(\.id)) { old, new in
                    if let firstVisible, firstVisible == old.first || !new.contains(firstVisible) {
                        self.firstVisible = new.first
                    }
                }
                .accessibilityLabel("总览会话列表")
                HStack(spacing: 8) {
                    if current { Text("今日结束 \(completed) 轮") }
                    Spacer(minLength: 4)
                    if rows.count < total {
                        Button("查看全部 \(total) 个") { model.openTasks(filter) }
                            .buttonStyle(.plain).foregroundStyle(theme.accent)
                    }
                    if viewport.capacity < rows.count {
                        Text("\(start + 1)–\(start + viewport.capacity) / \(rows.count)")
                            .accessibilityLabel("第 \(start + 1) 至 \(start + viewport.capacity) 个，共 \(rows.count) 个")
                        pageButton("上一屏", symbol: "chevron.up", target: viewport.start(start - viewport.capacity), start: start)
                        pageButton("下一屏", symbol: "chevron.down", target: viewport.start(start + viewport.capacity), start: start)
                    }
                }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    .frame(height: 34).padding(.leading, 18).padding(.trailing, 12)
                    .overlay(alignment: .top) { Divider() }
            }
        }.frame(maxHeight: CGFloat(rows.count) * (theme.compactRows ? 46 : 58) + 34)
    }

    private func pageButton(_ title: String, symbol: String, target: Int, start: Int) -> some View {
        Button { firstVisible = rows[target].id } label: {
            Image(systemName: symbol).font(.callout.weight(.medium))
                .frame(width: 26, height: 26).contentShape(Rectangle())
        }.buttonStyle(WorkbenchRowButtonStyle()).help(title).accessibilityLabel(title)
            .disabled(target == start)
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
                            if task.comparableTokens != nil { Text("·"); Text(task.tokenLabel).lineLimit(1).fixedSize(horizontal: true, vertical: false) }
                        }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    Text(task.label).font(.caption.weight(.medium)).foregroundStyle(tint).fixedSize()
                }.padding(.leading, 8).padding(.trailing, 5).frame(maxHeight: .infinity)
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
    @Environment(\.quotaPrecision) private var precision
    let model: PulseModel
    let snapshot: PulseSnapshot
    let running: Bool
    let fresh: Bool
    let usageStale: Bool
    let day: Date
    let resetsDue: Int
    let expanded: Bool
    var ribbon = false
    @Environment(\.pulseStyle) private var theme

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        let a = lhs.snapshot, b = rhs.snapshot
        return lhs.expanded == rhs.expanded && lhs.ribbon == rhs.ribbon && lhs.model === rhs.model && lhs.running == rhs.running && lhs.fresh == rhs.fresh
            && lhs.usageStale == rhs.usageStale && lhs.day == rhs.day && lhs.resetsDue == rhs.resetsDue
            && a.windows == b.windows && a.quotaAt == b.quotaAt && a.credits == b.credits
            && a.resetCredits == b.resetCredits && a.usage == b.usage && a.usageError == b.usageError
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
                            Text(precision.percent(second.remaining)).font(.callout.monospacedDigit().weight(.medium))
                        }.padding(.vertical, 4)
                    }.buttonStyle(WorkbenchRowButtonStyle()).accessibilityHint("查看\(second.label)额度趋势")
                }
                if theme.showTrend && window.history.count >= 2 {
                    Button { model.openQuota(.windows, selectedID: window.id) } label: {
                        if expanded {
                            OverviewTrend(window: window, tint: fresh ? theme.accent : .secondary)
                        } else {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("\(window.label) · 近一小时").font(.caption).foregroundStyle(.secondary)
                                Sparkline(points: window.history, tint: fresh ? theme.accent : .secondary).frame(height: 36)
                            }
                        }
                    }.buttonStyle(WorkbenchRowButtonStyle()).accessibilityHint("查看\(window.label)的近一小时趋势")
                }
                if expanded && fresh && window.history.count >= 2 && (window.burnRate != nil || window.hoursLeft != nil) {
                    estimates(window)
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
        let index = UsageDayIndex(usage: snapshot.usage, now: day, calendar: .current)
        let hasUsage = index.row(.daily).tokens != nil || index.row(.weekly).tokens != nil
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("账号用量").font(.headline)
                Spacer()
                WorkbenchCardLink(title: "时段分析") { model.openQuota(.history) }
            }
            Button { model.openQuota(.account) } label: {
                if hasUsage {
                    AccountUsageSummary(snapshot: snapshot, running: running)
                } else {
                    HStack(spacing: 7) {
                        Image(systemName: "clock").foregroundStyle(workbenchAmber)
                        Text(!running ? "监控已暂停" : snapshot.usageError != nil ? "账号用量更新失败" : "本周暂无用量报告")
                            .font(.callout).foregroundStyle(.secondary)
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }.padding(.vertical, 3)
                }
            }.buttonStyle(WorkbenchRowButtonStyle())
                .help(snapshot.usageError ?? "查看每日与每周账号 Token")
                .accessibilityHint("查看每日和每周 Token 用量")
        }.workbenchCard(inset: 18)
    }

    private func estimates(_ window: QuotaWindow) -> some View {
        let rate = window.burnRate.flatMap { $0 >= 0 && $0.isFinite ? $0 : nil }
        let remaining = window.hoursLeft.flatMap { $0 >= 0 && $0.isFinite && (rate ?? 0) > 0 ? $0 : nil }
        return HStack(spacing: 12) {
            estimate("消耗速度", value: rate.map { String(format: "%.1f 百分点/时", $0) } ?? "待估算")
            Divider()
            estimate("预计耗尽", value: remaining.map { String(format: "约 %.1f 小时", $0) } ?? "待估算")
        }.fixedSize(horizontal: false, vertical: true)
            .help("速度以每小时消耗的额度百分点计。耗尽时间按近期速度估算，未考虑下次重置。")
    }

    private func estimate(_ label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.callout.weight(.medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct OverviewTokenLeaders: View {
    let model: PulseModel
    let tasks: [PulseTask]
    let current: Bool
    @Environment(\.pulseStyle) private var theme

    var body: some View {
        let top = WorkbenchTasks.filtered(tasks, sort: .tokensDescending)
            .filter { ($0.comparableTokens ?? 0) > 0 }.prefix(3)
        let comparison = TaskTokenComparison(tasks: Array(top))
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 4) {
                Text("会话累计 Token").font(.headline)
                Spacer(minLength: 4)
                WorkbenchCardLink(title: "对比") { model.openTasks(compare: true) }
            }
            ForEach(top) { task in
                Button { model.openTasks(selecting: task.id, compare: true) } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 10) {
                            Text(task.workbenchTitle).font(.callout).lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(PulseUsageFormat.compact(Double(task.comparableTokens ?? 0)))
                                .font(.caption.monospacedDigit().weight(.medium)).fixedSize()
                        }
                        WorkbenchMeter(fraction: comparison.fraction(for: task) ?? 0,
                                       tint: current ? theme.companion : .secondary)
                    }.padding(.vertical, 2)
                }.buttonStyle(WorkbenchRowButtonStyle())
                    .help(task.workbenchTitle + " · " + (task.comparableTokens ?? 0).formatted() + " tokens")
                    .accessibilityHint("在用量对比中查看会话")
            }
        }.workbenchCard(inset: 18).help("本机最近会话中，累计 Token 最高的三项。各条以最高值为基准。")
    }
}

private struct OverviewTrend: View {
    @Environment(\.quotaPrecision) private var precision
    let window: QuotaWindow
    let tint: Color
    @State private var hovered: Double?

    private func time(_ stamp: Double) -> String {
        Date(timeIntervalSince1970: stamp).formatted(.dateTime.locale(Locale(identifier: "zh_CN")).hour().minute())
    }

    var body: some View {
        let points = window.history
        if let first = points.first, let last = points.last, last.at > first.at {
            let scale = QuotaTrendScale(points: points)
            let span = last.at - first.at
            let selected = hovered.flatMap { stamp in points.min { abs($0.at - stamp) < abs($1.at - stamp) } }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) {
                    Text("近一小时").foregroundStyle(.secondary)
                    Spacer(minLength: 2)
                    if let selected {
                        Text("\(time(selected.at)) · \(precision.percent(selected.remaining))")
                    } else {
                        Text(precision.percent(first.remaining) + " → " + precision.percent(last.remaining))
                    }
                }.font(.caption.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.82)
                GeometryReader { geometry in
                    let size = geometry.size
                    Canvas { context, _ in
                        func position(_ p: QuotaPoint) -> CGPoint {
                            let x = (p.at - first.at) / span * size.width
                            let y = 3 + (1 - scale.fraction(p.remaining)) * max(0, size.height - 6)
                            return CGPoint(x: x, y: y)
                        }
                        for fraction in [0.0, 0.5, 1.0] {
                            var grid = Path()
                            grid.move(to: CGPoint(x: 0, y: fraction * size.height))
                            grid.addLine(to: CGPoint(x: size.width, y: fraction * size.height))
                            context.stroke(grid, with: .color(.secondary.opacity(0.25)), style: StrokeStyle(lineWidth: 0.7, dash: [3, 4]))
                        }
                        var line = Path()
                        line.addLines(points.map(position))
                        var area = line
                        area.addLine(to: CGPoint(x: size.width, y: size.height))
                        area.addLine(to: CGPoint(x: 0, y: size.height))
                        area.closeSubpath()
                        context.fill(area, with: .linearGradient(Gradient(colors: [tint.opacity(0.22), tint.opacity(0.01)]),
                                                                startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                        context.stroke(line, with: .color(tint), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        let point = position(selected ?? last)
                        if selected != nil {
                            context.fill(Path(CGRect(x: point.x, y: 0, width: 1, height: size.height)), with: .color(.secondary.opacity(0.45)))
                        }
                        context.fill(Path(ellipseIn: CGRect(x: point.x-3, y: point.y-3, width: 6, height: 6)), with: .color(tint))
                    }
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        if case .active(let location) = phase {
                            let stamp = first.at + min(1, max(0, location.x / max(size.width, 1))) * span
                            let nearest = points.min { abs($0.at - stamp) < abs($1.at - stamp) }?.at
                            if hovered != nearest { hovered = nearest }
                        } else { hovered = nil }
                    }
                }.frame(height: 68)
                HStack { Text(time(first.at)); Spacer(); Text(time(last.at)) }
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }.accessibilityElement(children: .ignore)
                .accessibilityLabel("\(window.label)额度，\(time(first.at))剩余\(precision.percent(first.remaining))，\(time(last.at))剩余\(precision.percent(last.remaining))")
        }
    }
}

struct SummaryDial: View {
    @Environment(\.quotaPrecision) private var precision
    let remaining: Double
    let fresh: Bool
    let tint: Color
    var body: some View {
        let color: Color = !fresh ? .secondary : remaining <= 10 ? .red : tint
        ZStack {
            Circle().stroke(color.opacity(0.14), lineWidth: 7)
            Circle().trim(from: 0, to: max(0, min(1, remaining / 100)))
                .stroke(color, style: StrokeStyle(lineWidth: 7, lineCap: .round)).rotationEffect(.degrees(-90))
            Text(precision.percent(remaining)).font(.system(size: 21, weight: .semibold, design: .rounded))
                .monospacedDigit().foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.45).padding(6)
        }.padding(4).accessibilityElement(children: .ignore)
            .accessibilityLabel("\(fresh ? "剩余" : "上次剩余") \(precision.percent(remaining))")
    }
}
