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
            Text(L("总览", "Overview")).font(.system(size: 29, weight: .bold)).accessibilityAddTraits(.isHeader)
            Text(Date().formatted(.dateTime.locale(PulseL10n.locale).month().day().weekday(.wide)))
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
                Text(L("任务动态", "Activity")).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { model.openTasks(search: true) } label: {
                    Image(systemName: "magnifyingglass").frame(width: 28, height: 26).contentShape(Rectangle())
                }.buttonStyle(WorkbenchRowButtonStyle()).foregroundStyle(.secondary)
                    .keyboardShortcut("f", modifiers: .command).accessibilityLabel(L("搜索全部任务", "Search all tasks")).help(L("搜索全部任务  ⌘F", "Search all tasks  ⌘F"))
                WorkbenchCardLink(title: L("全部任务", "All tasks")) { model.openTasks() }
            }.padding(.horizontal, 18).padding(.top, 8 + 6 * expansion)
            HStack(spacing: 8) {
                statusMetric(.attention, icon: "bell.badge", tint: workbenchAmber, expansion: expansion)
                statusMetric(.active, icon: "waveform.path.ecg", tint: theme.accent, expansion: expansion)
                statusMetric(.completed, icon: "checkmark.circle", tint: .secondary, expansion: expansion)
            }.padding(.horizontal, 14).padding(.vertical, 8 + 4 * expansion)
            WorkbenchTaskFreshness(snapshot: snapshot, running: model.running).padding(.horizontal, 14)
            if snapshot.hasWorkbenchTaskSample {
                HStack(spacing: 7) {
                    Text(filtered ? selection.filter.title : L("全部会话", "All sessions")).font(.callout.weight(.semibold))
                    Text("\(total)").font(.caption.weight(.medium).monospacedDigit()).foregroundStyle(.secondary)
                    if filtered {
                        Button { selection.toggle(.all) } label: { Image(systemName: "xmark.circle.fill").frame(width: 22,height: 22) }
                            .buttonStyle(.plain).foregroundStyle(.secondary)
                            .accessibilityLabel(L("清除状态筛选", "Clear status filter")).help(L("清除状态筛选", "Clear status filter"))
                    }
                    Spacer(minLength: 4)
                    Menu {
                        Picker(L("排序", "Sort"), selection: $selection.order) {
                            ForEach(OverviewOrder.allCases) { Text($0.title).tag($0) }
                        }
                    } label: { Label(selection.order.title, systemImage: "arrow.up.arrow.down") }
                        .fixedSize().menuStyle(.borderlessButton).font(.callout)
                        .accessibilityLabel(L("会话排序，\(selection.order.title)", "Sort sessions by \(selection.order.title)"))
                }.padding(.horizontal, 19).frame(height: 34)
            }
            if rows.isEmpty {
                if snapshot.hasWorkbenchTaskSample {
                    VStack(spacing: 12) {
                        Image(systemName: filtered ? "line.3.horizontal.decrease.circle" : "bubble.left.and.bubble.right")
                            .font(.title).foregroundStyle(.secondary)
                        Text(filtered ? L("没有符合条件的会话", "No matching sessions") : L("还没有任务记录", "No tasks yet")).font(.headline)
                        if filtered { Button(L("显示全部会话", "Show all sessions")) { selection.toggle(.all) } }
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
            let label = Label(compact ? filter.compactTitle : filter.title, systemImage: icon)
                .font(.callout.weight(.medium)).foregroundStyle(ink)
                .lineLimit(1).minimumScaleFactor(0.82)
            let number = Text(count).font(.system(size: 20 + 9 * expansion, weight: .semibold, design: .rounded))
                .monospacedDigit().fixedSize()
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
            .accessibilityLabel(L("\(filter.title)，\(count) 个会话", "\(filter.title), \(count) \(count == "1" ? "session" : "sessions")")).accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityHint(selected ? L("再次选择显示全部会话", "Select again to show all sessions") : L("在总览筛选会话", "Filter sessions in Overview"))
            .help(selected ? L("取消筛选", "Clear filter") : L("只看\(filter.title)的会话", "Filter by \(filter.title)"))
    }

    private var device: some View {
        Button { model.route = .devices } label: {
            HStack(spacing: 11) {
                Image(systemName: "keyboard").font(.title3)
                    .foregroundStyle(model.lightingActive ? theme.accent : .secondary)
                    .frame(width: 32, height: 32)
                    .background(theme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.selectedDevice?.name ?? L("键盘联动", "Keyboard lighting")).font(.callout.weight(.medium)).lineLimit(1)
                    Text(deviceSummary).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }.workbenchCard(inset: 15)
        }.buttonStyle(WorkbenchRowButtonStyle()).accessibilityHint(L("查看设备", "View devices")).help(model.keyboardStatusMessage)
    }

    private var deviceSummary: String {
        guard model.selectedDeviceKey != nil else { return L("尚未选择设备", "No device selected") }
        if !model.running || model.deviceInventory.isStale() { return L("设备状态待刷新", "Waiting for device status") }
        if !model.deviceReady { return model.keyboardStatusMessage }
        return model.keyboardProvider.title + " · " + (model.lightingActive ? L("联动中", "Lighting active") : model.lighting ? L("等待联动", "Lighting pending") : L("灯光关闭", "Lighting off"))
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
                .accessibilityLabel(L("总览会话列表", "Overview sessions"))
                HStack(spacing: 8) {
                    if current { Text(L("今日结束 \(completed) 轮", "Ended today: \(completed)")) }
                    Spacer(minLength: 4)
                    if rows.count < total {
                        Button(L("查看全部 \(total) 个", "Show all \(total)")) { model.openTasks(filter) }
                            .buttonStyle(.plain).foregroundStyle(theme.accent)
                    }
                    if viewport.capacity < rows.count {
                        Text("\(start + 1)–\(start + viewport.capacity) / \(rows.count)")
                            .accessibilityLabel(L("第 \(start + 1) 至 \(start + viewport.capacity) 个，共 \(rows.count) 个", "Items \(start + 1) to \(start + viewport.capacity) of \(rows.count)"))
                        pageButton(L("上一屏", "Previous page"), symbol: "chevron.up", target: viewport.start(start - viewport.capacity), start: start)
                        pageButton(L("下一屏", "Next page"), symbol: "chevron.down", target: viewport.start(start + viewport.capacity), start: start)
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
                .help(title).accessibilityLabel(L("\(title)，\(task.label)，\(workbenchDate(task.at))", "\(title), \(task.label), \(workbenchDate(task.at))"))
                .accessibilityHint(L("在任务页查看详情", "View details in Tasks"))
            Button { model.openTask(task) } label: {
                Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .semibold))
                    .frame(width: 28, height: 30).contentShape(Rectangle())
            }.foregroundStyle(.secondary).buttonStyle(WorkbenchRowButtonStyle()).disabled(!canOpen)
                .help(canOpen ? L("在 Codex 中打开", "Open in Codex") : L("缺少有效会话标识", "Missing or invalid session ID"))
                .accessibilityLabel(L("在 Codex 中打开\(title)", "Open \(title) in Codex"))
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
                Text(L("套餐额度", "Plan quota")).font(.headline)
                Spacer()
                WorkbenchCardLink(title: L("明细", "Details")) { model.openQuota(.windows) }
            }
            if let window {
                Button { model.openQuota(.windows, selectedID: window.id) } label: {
                    HStack(spacing: 14) {
                        SummaryDial(remaining: window.remaining, fresh: fresh, tint: theme.accent)
                            .frame(width: 86, height: 86)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(window.name).font(.callout.weight(.medium)).lineLimit(1)
                            Text("\(window.displayLabel) · \(fresh ? L("剩余", "remaining") : L("上次剩余", "last known"))").font(.subheadline).foregroundStyle(.secondary)
                            resetLabel(window)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }.buttonStyle(WorkbenchRowButtonStyle())
                    .accessibilityHint(L("查看该额度窗口", "View this quota window"))
                if let second = snapshot.mainWindows.first(where: { $0.id != window.id }) {
                    Button { model.openQuota(.windows, selectedID: second.id) } label: {
                        HStack(spacing: 10) {
                            Text(second.displayLabel).font(.callout).foregroundStyle(.secondary).fixedSize()
                            WorkbenchMeter(fraction: second.remaining / 100, tint: fresh ? theme.accent : .secondary)
                            Text(precision.percent(second.remaining)).font(.callout.monospacedDigit().weight(.medium))
                        }.padding(.vertical, 4)
                    }.buttonStyle(WorkbenchRowButtonStyle()).accessibilityHint(L("查看\(second.displayLabel)额度趋势", "View the \(second.displayLabel) quota trend"))
                }
                if theme.showTrend && window.history.count >= 2 {
                    Button { model.openQuota(.windows, selectedID: window.id) } label: {
                        if expanded {
                            OverviewTrend(window: window, tint: fresh ? theme.accent : .secondary)
                        } else {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(L("\(window.displayLabel) · 近一小时", "\(window.displayLabel) · Last hour")).font(.caption).foregroundStyle(.secondary)
                                Sparkline(points: window.history, tint: fresh ? theme.accent : .secondary).frame(height: 36)
                            }
                        }
                    }.buttonStyle(WorkbenchRowButtonStyle()).accessibilityHint(L("查看\(window.displayLabel)的近一小时趋势", "View the \(window.displayLabel) trend for the last hour"))
                }
                if expanded && fresh && window.history.count >= 2 && (window.burnRate != nil || window.hoursLeft != nil) {
                    estimates(window)
                }
            } else {
                Text(running ? L("等待额度数据", "Waiting for quota") : L("监控已暂停", "Monitoring paused")).font(.title3.weight(.medium)).foregroundStyle(.secondary)
            }
            Divider()
            balanceLines
        }.workbenchCard(inset: 18, accent: fresh ? theme.accent : nil)
    }

    @ViewBuilder private func resetLabel(_ window: QuotaWindow) -> some View {
        if fresh {
            Text(window.reset.map { $0 > Date().timeIntervalSince1970 ? L("\(workbenchDate($0)) 重置", "Resets \(workbenchDate($0))") : L("重置时间已到 · 等待同步", "Reset due · Waiting for sync") } ?? L("重置时间未提供", "Reset time unavailable"))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        } else {
            Text(L("上次采样 \(workbenchDate(snapshot.quotaAt))", "Last sample \(workbenchDate(snapshot.quotaAt))")).font(.caption).foregroundStyle(workbenchAmber)
        }
    }

    var quotaRibbon: some View {
        let windows = snapshot.mainWindows.isEmpty ? snapshot.windows.prefix(2) : snapshot.mainWindows.prefix(2)
        return HStack(spacing: 14) {
            if windows.isEmpty {
                Button { model.openQuota(.windows) } label: {
                    Label(L("等待额度数据", "Waiting for quota"), systemImage: "clock").workbenchCard()
                }.buttonStyle(WorkbenchRowButtonStyle())
            }
            ForEach(windows) { window in
                Button { model.openQuota(.windows, selectedID: window.id) } label: {
                    HStack(spacing: 16) {
                        SummaryDial(remaining: window.remaining, fresh: fresh, tint: theme.accent).frame(width: 74, height: 74)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(window.name) · \(window.displayLabel)").font(.headline)
                            resetLabel(window)
                            if theme.showTrend && window.history.count >= 2 {
                                Sparkline(points: window.history, tint: fresh ? theme.accent : .secondary).frame(height: 30)
                                    .accessibilityLabel(L("近一小时剩余额度趋势", "Remaining quota over the last hour"))
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }.workbenchCard(inset: 18, accent: fresh ? theme.accent : nil)
                }.buttonStyle(WorkbenchRowButtonStyle()).accessibilityHint(L("查看额度明细", "View quota details"))
            }
        }
    }

    private var balance: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("余额与重置券", "Balance & resets")).font(.headline)
            balanceLines
        }.workbenchCard(inset: 18)
    }

    private var balanceLines: some View {
        Button { model.openQuota(.windows, revealReset: true) } label: {
            VStack(spacing: 10) {
                HStack {
                    Text(L("Credit 余额", "Credit balance"))
                    Spacer()
                    Text(snapshot.credits?.display(fresh: fresh) ?? "—").fontWeight(.semibold).foregroundStyle(fresh ? theme.companion : .secondary)
                }
                HStack {
                    Text(L("可用重置次数", "Available resets"))
                    Spacer()
                    Text(fresh ? snapshot.resetCredits.map { L("\($0) 次", "\($0)") } ?? "—" : "—").fontWeight(.medium)
                }
            }.font(.callout).monospacedDigit()
        }.buttonStyle(WorkbenchRowButtonStyle()).accessibilityHint(L("查看余额与重置券", "View balance and reset credits"))
    }

    private var account: some View {
        let index = UsageDayIndex(usage: snapshot.usage, now: day, calendar: .current)
        let hasUsage = index.row(.daily).tokens != nil || index.row(.weekly).tokens != nil
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L("账号用量", "Account usage")).font(.headline)
                Spacer()
                WorkbenchCardLink(title: L("时段分析", "History")) { model.openQuota(.history) }
            }
            Button { model.openQuota(.account) } label: {
                if hasUsage {
                    AccountUsageSummary(snapshot: snapshot, running: running)
                } else {
                    HStack(spacing: 7) {
                        Image(systemName: "clock").foregroundStyle(workbenchAmber)
                        Text(!running ? L("监控已暂停", "Monitoring paused") : snapshot.usageError != nil ? L("账号用量更新失败", "Could not update usage") : L("本周暂无用量报告", "No usage report this week"))
                            .font(.callout).foregroundStyle(.secondary)
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }.padding(.vertical, 3)
                }
            }.buttonStyle(WorkbenchRowButtonStyle())
                .help(snapshot.usageError.map(PulseL10n.message) ?? L("查看每日与每周账号 Token", "View daily and weekly account tokens"))
                .accessibilityHint(L("查看每日和每周 Token 用量", "View daily and weekly token usage"))
        }.workbenchCard(inset: 18)
    }

    private func estimates(_ window: QuotaWindow) -> some View {
        let rate = window.burnRate.flatMap { $0 >= 0 && $0.isFinite ? $0 : nil }
        let remaining = window.hoursLeft.flatMap { $0 >= 0 && $0.isFinite && (rate ?? 0) > 0 ? $0 : nil }
        return HStack(spacing: 12) {
            estimate(L("消耗速度", "Usage rate"), value: rate.map { String(format: L("%.1f 百分点/时", "%.1f pp/hr"), $0) } ?? L("待估算", "Pending"))
            Divider()
            estimate(L("预计耗尽", "Time left"), value: remaining.map { String(format: L("约 %.1f 小时", "~%.1f hr"), $0) } ?? L("待估算", "Pending"))
        }.fixedSize(horizontal: false, vertical: true)
            .help(L("速度以每小时消耗的额度百分点计。耗尽时间按近期速度估算，未考虑下次重置。", "Usage is in percentage points per hour. Time left assumes the current rate and excludes future resets."))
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
                Text(L("会话累计 Token", "Session tokens")).font(.headline)
                Spacer(minLength: 4)
                WorkbenchCardLink(title: L("对比", "Compare")) { model.openTasks(compare: true) }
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
                    .accessibilityHint(L("在用量对比中查看会话", "View this session in Compare usage"))
            }
        }.workbenchCard(inset: 18).help(L("本机最近会话中，累计 Token 最高的三项。各条以最高值为基准。", "The three most token-intensive recent sessions on this Mac. Bars are relative to the highest total."))
    }
}

private struct OverviewTrend: View {
    @Environment(\.quotaPrecision) private var precision
    let window: QuotaWindow
    let tint: Color
    @State private var hovered: Double?

    private func time(_ stamp: Double) -> String {
        Date(timeIntervalSince1970: stamp).formatted(.dateTime.locale(PulseL10n.locale).hour().minute())
    }

    var body: some View {
        let points = window.history
        if let first = points.first, let last = points.last, last.at > first.at {
            let scale = QuotaTrendScale(points: points)
            let span = last.at - first.at
            let selected = hovered.flatMap { stamp in points.min { abs($0.at - stamp) < abs($1.at - stamp) } }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) {
                    Text(L("近一小时", "Last hour")).foregroundStyle(.secondary)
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
                .accessibilityLabel(L("\(window.displayLabel)额度，\(time(first.at))剩余\(precision.percent(first.remaining))，\(time(last.at))剩余\(precision.percent(last.remaining))", "\(window.displayLabel) quota, \(precision.percent(first.remaining)) left at \(time(first.at)), \(precision.percent(last.remaining)) left at \(time(last.at))"))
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
            .accessibilityLabel("\(fresh ? L("剩余", "remaining") : L("上次剩余", "last known")) \(precision.percent(remaining))")
    }
}
