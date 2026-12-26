import SwiftUI
import AppKit
import Charts

@MainActor final class UsageTimelineLoader:ObservableObject {
    @Published private(set) var report:UsageHistoryReply?
    @Published private(set) var busy=false
    // Keep the cause, so a language change also updates an existing failure.
    fileprivate enum Failure {
        case range, account, preview, start, failed, timeout
        var message: String {
            switch self {
            case .range: return L("结束时间必须晚于开始时间。", "The end time must be after the start time.")
            case .account: return L("等待账号信息后即可查询历史。", "Waiting for account details to load history.")
            case .preview: return L("当前预览未连接历史数据库。", "History is unavailable in this preview.")
            case .start: return L("无法启动本地历史查询。", "Could not start a local history query.")
            case .failed: return L("历史查询未完成，请重试；已有记录会保留。", "Could not load history. Your records are safe. Try again.")
            case .timeout: return L("历史查询超时，请缩小时间范围后重试。", "History query timed out. Choose a shorter time range and try again.")
            }
        }
    }
    @Published private var failure: Failure?
    var error: String? { failure?.message }
    private(set) var reportQuery: UsageQuery?
    private var timeout: Task<Void, Never>?
    private var child:Process?
    private var revision=UUID()
    func cancel() {
        revision = UUID()
        timeout?.cancel()
        timeout = nil
        if child?.isRunning == true { child?.terminate() }
        child = nil
        if busy { busy = false }
    }
    func load(_ query: UsageQuery) {
        cancel()
        let account = query.account, window = query.window, task = query.task
        if !query.canDisplay(reportQuery) { report = nil; reportQuery = nil }
        failure = nil
        guard window.valid else {failure = .range;return}
        guard let account,!account.isEmpty else {failure = .account;return}
        guard let resources=Bundle.main.resourceURL,let python=Bundle.main.infoDictionary?["PulsePython"] as? String else {
            failure = .preview;return
        }
        let process=Process(),output=Pipe(),request=revision
        process.executableURL=PulseRuntimePaths.resolve(python,resources:resources)
        process.currentDirectoryURL=resources.appendingPathComponent("backend")
        process.arguments=["-B","-m","codex_pulse.usage_history","--data-dir",PulsePaths.data.path,
                           "--account",account,"--start",String(window.start.timeIntervalSince1970),"--end",String(window.end.timeIntervalSince1970)]
        if !task.isEmpty {process.arguments! += ["--task",task]}
        process.standardOutput=output;process.standardError=FileHandle.nullDevice
        do {try process.run();child=process;busy=true}
        catch {self.failure = .start;return}
        DispatchQueue.global(qos:.userInitiated).async {[weak self] in
            let data=output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            let value=try? JSONDecoder().decode(UsageHistoryReply.self,from:data)
            Task {@MainActor [weak self] in
                guard let self,self.revision==request else{return}
                self.timeout?.cancel();self.timeout=nil
                self.busy=false;self.child=nil
                if process.terminationStatus==0,let value {self.reportQuery=query;self.report=value}
                else {self.failure = .failed}
            }
        }
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(15)) } catch { return }
            guard let self,self.revision==request,self.busy else{return}
            self.cancel();self.failure = .timeout
        }
    }
}

struct UsageTimelineView:View {
    let snapshot:PulseSnapshot
    var fixture:UsageHistoryReply?=nil
    @StateObject private var loader=UsageTimelineLoader()
    @State private var window=UsageTimeWindow.recent(86400)
    @State private var preset="24h"
    @State private var metric:UsageTimelineMetric = .creditBalance
    @State private var quotaID=""
    @State private var taskID=""
    @State private var taskSearch=""
    @State private var visible = false
    @Environment(\.pulseStyle) private var theme
    init(snapshot:PulseSnapshot,fixture:UsageHistoryReply?=nil,metric:UsageTimelineMetric = .creditBalance) {
        self.snapshot=snapshot;self.fixture=fixture;_metric=State(initialValue:metric)
        if let fixture {
            _window=State(initialValue:UsageTimeWindow(start:Date(timeIntervalSince1970:fixture.start),end:Date(timeIntervalSince1970:fixture.end)))
            _preset=State(initialValue:fixture.end-fixture.start == 3600 ? "1h":"custom")
        }
    }
    private var query: UsageQuery {
        UsageQuery(account: snapshot.accountKey, window: window,
                   task: metric == .tokens || metric == .tokenRate ? taskID : "", preset: preset)
    }
    private var report: UsageHistoryReply? { fixture ?? (query.canDisplay(loader.reportQuery) ? loader.report : nil) }
    private var visibleWindow: UsageTimeWindow {
        guard let report else { return window }
        return .init(start: Date(timeIntervalSince1970: report.start), end: Date(timeIntervalSince1970: report.end))
    }
    private var filteredTasks: [UsageTaskSummary] {
        let items = report?.tasks ?? []
        let needle = taskSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return items }
        return items.filter { $0.title.localizedCaseInsensitiveContains(needle) || $0.id.localizedCaseInsensitiveContains(needle) }
    }
    private var historyExplanation:String {
        var message=L("Credit 为当前账号余额的观测变化，下降与补充独立记录，不能分摊任务费用。本机 Token 来自已记录任务的累计差值，不等于账号全部用量。仅统计完整落在所选时段内的相邻记录；首条累计值不计消耗，跨边界增量不插值。图表空白不代表零用量，可拖动选取时段或用按钮缩放。", "Pulse tracks decreases and increases in your credit balance separately. It cannot assign credit costs to tasks. Local tokens reflect changes in recorded task totals and may differ from account usage. Only pairs of consecutive readings inside this range count. The first reading sets the baseline. Gaps indicate missing data. Drag to select a range or use the zoom buttons.")
        if let report {
            if let since=report.accountRecordedFrom {
                message += L("\n\nCredit 记录始于 \(timelineDate(Date(timeIntervalSince1970:since)))；更早的余额无法补录。监控暂停期间会留下采样间隔。", "\n\nCredit history starts at \(timelineDate(Date(timeIntervalSince1970:since))). Earlier balances cannot be recovered. Pausing monitoring leaves gaps.")
            } else {
                message += L("\n\n尚无 Credit 历史；至少两次有效采样才能计算消耗。", "\n\nNo credit history yet. At least two valid samples are needed to measure usage.")
            }
            if let since=report.taskRecordedFrom {
                message += L("\n\n本机 Token 记录始于 \(timelineDate(Date(timeIntervalSince1970:since)))；既有会话仅恢复可读元数据范围内的记录。", "\n\nLocal token history starts at \(timelineDate(Date(timeIntervalSince1970:since))). Older sessions include only records available in their metadata.")
            }
        }
        return message
    }
    var body:some View {
        VStack(alignment: .leading, spacing: 16) {
            timelineCard.workbenchCard()
            taskTable.workbenchCard()
        }
        .background(PreviewVisibility { next in
            if next && fixture == nil && preset != "custom" { applyPreset(preset) }
            visible = next
        })
        .task(id: visible && fixture == nil ? query : nil) {
            guard visible, fixture == nil else { loader.cancel(); return }
            do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
            reload()
        }
        .task(id: visible && fixture == nil && preset != "custom" && snapshot.accountKey != nil ? preset : nil) {
            guard visible, fixture == nil, preset != "custom", snapshot.accountKey != nil else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(30), tolerance: .seconds(2)) } catch { return }
                applyPreset(preset)
            }
        }
        .onDisappear { loader.cancel() }
    }
    private var timelineCard:some View {
        VStack(alignment:.leading,spacing:18) {
            HStack {
                Label(L("时段分析", "History"),systemImage:"chart.xyaxis.line").font(.title3.weight(.semibold))
                PulseInfo(title:L("时段分析", "History"),message:historyExplanation)
                Spacer()
                if loader.busy {ProgressView().controlSize(.small)}
                Button(L("刷新", "Refresh"),systemImage:"arrow.clockwise") {
                    if preset == "custom" { reload() } else { applyPreset(preset) }
                }.disabled(loader.busy || !window.valid || fixture != nil)
            }
            timeControls
            Picker(L("查看指标", "Metric"),selection:$metric) {
                ForEach(UsageTimelineMetric.allCases) {Text($0.title).tag($0)}
            }.pickerStyle(.segmented)
            if metric == .quota {
                Picker(L("额度窗口", "Quota window"),selection:$quotaID) {
                    Text(report?.quotas.first.map { L("默认 · ", "Default · ") + PulseL10n.message($0.label) } ?? L("默认额度窗口", "Default window")).tag("")
                    ForEach(report?.quotas ?? []) {Text(PulseL10n.message($0.label)).tag($0.id)}
                    if !quotaID.isEmpty,report?.quotas.contains(where:{$0.id==quotaID}) != true {Text(L("已选窗口 · 此时段暂无记录", "Selected window · No data in range")).tag(quotaID)}
                }.frame(maxWidth:340)
            }
            if metric == .tokens || metric == .tokenRate {
                Picker(L("本机任务", "Local tasks"),selection:$taskID) {
                    Text(L("所有已记录的本机任务", "All recorded local tasks")).tag("")
                    ForEach(report?.tasks ?? []) {Text($0.title).tag($0.id)}
                    if !taskID.isEmpty,report?.tasks.contains(where:{$0.id==taskID}) != true {Text(L("选中任务 · 此时段暂无记录", "Selected task · No data in range")).tag(taskID)}
                }.frame(maxWidth:480)
            }
            metrics
            if let error=snapshot.historyError {Label(PulseL10n.message(error),systemImage:"externaldrive.badge.exclamationmark").font(.caption).foregroundStyle(.orange)}
            if let error = loader.error {
                Label(error + (report != nil ? L(" 当前保留上次查询的图表。", " Showing the previous chart.") : ""), systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(workbenchAmber)
            }
            UsagePlot(metric: metric, points: metric.points(report, quotaID: quotaID), visibleWindow: visibleWindow,
                      busy: loader.busy, gaps: report?.credit.gaps ?? 0, change: change)
                .id(metric.rawValue + quotaID + query.task)
            HStack {
                Text("\(timelineDate(visibleWindow.start)) — \(timelineDate(visibleWindow.end))")
                Spacer()
                Text(TimeZone.current.abbreviation() ?? TimeZone.current.identifier)
            }.font(.caption).foregroundStyle(.secondary)
        }
    }
    private var timeControls:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Picker(L("时间范围", "Time range"),selection:Binding(get:{preset},set:{applyPreset($0)})) {
                    Text(L("近 1 小时", "Last hour")).tag("1h");Text(L("近 6 小时", "Last 6 hours")).tag("6h");Text(L("近 24 小时", "Last 24 hours")).tag("24h")
                    Text(L("近 7 天", "Last 7 days")).tag("7d");Text(L("近 30 天", "Last 30 days")).tag("30d");Text(L("自定义", "Custom")).tag("custom")
                }.frame(maxWidth:230)
                Spacer()
                Button {change(window.shifted(-0.5))} label:{Image(systemName:"chevron.left")}.help(L("向前查看半个时段", "Move back half a period")).accessibilityLabel(L("前一时段", "Previous period"))
                Button {change(window.zoom(0.5))} label:{Image(systemName:"plus.magnifyingglass")}.help(L("放大时间范围", "Zoom in")).accessibilityLabel(L("放大时间范围", "Zoom in"))
                Button {change(window.zoom(2))} label:{Image(systemName:"minus.magnifyingglass")}.help(L("缩小时间范围", "Zoom out")).accessibilityLabel(L("缩小时间范围", "Zoom out"))
                Button {change(window.shifted(0.5))} label:{Image(systemName:"chevron.right")}.help(L("向后查看半个时段", "Move forward half a period")).accessibilityLabel(L("后一时段", "Next period"))
            }
            if preset == "custom" {
                ViewThatFits(in:.horizontal) {
                    HStack {dateInput(L("开始", "Start"),isStart:true);dateInput(L("结束", "End"),isStart:false)}
                    VStack(alignment:.leading) {dateInput(L("开始", "Start"),isStart:true);dateInput(L("结束", "End"),isStart:false)}
                }
                if !window.valid {Text(UsageTimelineLoader.Failure.range.message).font(.caption).foregroundStyle(.orange)}
            }
        }
    }
    private func dateInput(_ title:String,isStart:Bool)->some View {
        DatePicker(title,selection:Binding(get:{isStart ? window.start:window.end},set:{date in
            if isStart {window.start=date} else {window.end=date}
        }),displayedComponents:[.date,.hourAndMinute]).datePickerStyle(.field)
    }
    private func amount(_ value:Double?,suffix:String="")->String {value.map{PulseUsageFormat.compact($0)+suffix} ?? "—"}
    private var metrics:some View {
        HStack(alignment:.top,spacing:20) {
            metricCell(L("Credit 观测消耗", "Credit decrease"),amount(report?.credit.decreased,suffix:" cr"),tint:theme.companion)
            metricCell(L("Credit 补充 / 上调", "Credit increase"),amount(report?.credit.increased,suffix:" cr"),tint:theme.accent)
            metricCell(query.task.isEmpty ? L("时段 Token 增量", "Tokens in range") : L("选中任务 Token 增量", "Selected task tokens"),amount(report?.tokens),tint:.primary)
            metricCell(L("平均 Token / 分钟", "Avg. tokens/min"),amount(report?.tokenPerMinute),tint:.primary)
        }
    }
    private func metricCell(_ label:String,_ value:String,tint:Color)->some View {
        VStack(alignment:.leading,spacing:6) {
            Text(label).font(.system(size:10)).foregroundStyle(.secondary)
            Text(value).font(.system(size:19,weight:.semibold,design:.rounded)).foregroundStyle(tint).monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    private var taskTable:some View {
        let tasks = filteredTasks
        return VStack(alignment:.leading,spacing:10) {
            HStack {
                Text(L("任务消耗与速度", "Task usage and rate")).font(.headline)
                PulseInfo(title:L("任务消耗与速度", "Task usage and rate"),message:L("点击任务可查看其时间分布。任务速度为时段内已记录增量除以首末采样间隔，包含等待和空闲；单次采样显示 —。图表速度按时间桶内已记录的增量折算为每分钟。", "Select a task to see usage over time. The average rate uses all tokens added between the first and last samples, including idle time. A single sample shows a dash. The chart shows each interval’s rate in tokens per minute."))
                Spacer()
                TextField(L("搜索名称或会话 ID", "Search name or session ID"),text:$taskSearch).textFieldStyle(.roundedBorder).frame(maxWidth:220)
                    .accessibilityLabel(L("搜索任务名称或会话 ID", "Search by task name or session ID")).onExitCommand { taskSearch = "" }
            }
            HStack {
                Text(L("本机任务", "Local tasks")).frame(maxWidth:.infinity,alignment:.leading)
                Text(L("时段增量", "Tokens added")).frame(width:94,alignment:.trailing)
                Text(L("Token / 分钟", "Tokens/min")).frame(width:105,alignment:.trailing)
            }.font(.caption).foregroundStyle(.secondary)
            if tasks.isEmpty {
                if !taskSearch.isEmpty {
                    HStack {
                        Text(L("没有匹配的任务", "No matching tasks")).font(.callout).foregroundStyle(.secondary)
                        Button(L("清除搜索", "Clear search")) { taskSearch = "" }
                    }
                } else {
                    Text(L("此时段尚无任务 Token 记录。", "No task tokens recorded for this period.")).font(.callout).foregroundStyle(.secondary)
                }
            }
            ForEach(Array(tasks.prefix(50))) {task in
                HStack(spacing:12) {
                    Button {taskID=task.id;metric = .tokens} label:{
                        VStack(alignment:.leading,spacing:4) {
                            Text(task.title).font(.callout).lineLimit(1)
                            Text(L("\(task.samples) 次记录 · \(timelineTime(task.firstAt))—\(timelineTime(task.lastAt))\(task.adjustments>0 ? " · 计数已校正":"")", "\(task.samples) \(task.samples == 1 ? "sample" : "samples") · \(timelineTime(task.firstAt))–\(timelineTime(task.lastAt))\(task.adjustments > 0 ? " · Corrected count" : "")"))
                                .font(.system(size:10)).foregroundStyle(.secondary)
                        }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                    }.buttonStyle(.plain).help(L("查看该任务的 Token 时间分布", "View token usage for this task over time"))
                    Text(amount(task.tokens)).monospacedDigit().frame(width:94,alignment:.trailing)
                    Text(amount(task.perMinute)).monospacedDigit().frame(width:105,alignment:.trailing)
                }.padding(.vertical,5)
            }
            if tasks.count>50 {Text(L("显示前 50 项；可搜索指定任务。", "Showing the first 50 tasks. Search to find another task.")).font(.caption).foregroundStyle(.secondary)}
        }
    }
    private func timelineTime(_ value: Double) -> String {
        let date = Date(timeIntervalSince1970: value)
        let format = Date.FormatStyle.dateTime.locale(PulseL10n.locale).hour().minute()
        return date.formatted(Calendar.current.isDate(visibleWindow.start, inSameDayAs: visibleWindow.end) ? format : format.month().day())
    }
    private func timelineDate(_ date: Date) -> String {
        date.formatted(.dateTime.locale(PulseL10n.locale).year().month().day().hour().minute())
    }
    private func applyPreset(_ value:String) {
        preset=value
        if let seconds=["1h":3600.0,"6h":21600,"24h":86400,"7d":604800,"30d":2592000][value] {window = .recent(seconds)}
    }
    private func change(_ value:UsageTimeWindow) {preset="custom";window=value}
    private func reload() {if fixture==nil {loader.load(query)}}
}

/// Keep pointer-rate changes inside the plot. They do not need to rebuild the
/// task table, time selectors, pickers, or data source.
private struct UsagePlot: View {
    let metric: UsageTimelineMetric
    let points: [UsageTimelinePoint]
    let visibleWindow: UsageTimeWindow
    let busy: Bool
    let gaps: Int
    let change: (UsageTimeWindow) -> Void
    @State private var hover: Date?
    @State private var dragStart: Date?
    @State private var dragEnd: Date?
    @Environment(\.pulseStyle) private var theme
    @Environment(\.quotaPrecision) private var precision
    private func amount(_ value: Double) -> String {
        metric == .quota ? precision.number(value) : PulseUsageFormat.compact(value)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:8) {
            HStack {
                Text(metric.unit).font(.caption).foregroundStyle(.secondary)
                Spacer()
                if let hover,let point=points.closest(to: hover.timeIntervalSince1970) {
                    Text("\(point.date.formatted(.dateTime.locale(PulseL10n.locale).month().day().hour().minute().second())) · \(amount(point.value)) \(metric.unit)")
                        .font(.caption).monospacedDigit().lineLimit(1)
                }
            }.frame(minHeight:18)
            Chart {
                ForEach(points) {point in
                    if metric.bars {
                        BarMark(x:.value(L("时间", "Time"),point.date),y:.value(metric.unit,point.value), width: .fixed(min(12, max(1.5, 410 / CGFloat(max(1, points.count))))))
                            .foregroundStyle(metric == .creditDrop ? theme.companion:theme.accent)
                    } else {
                        LineMark(x:.value(L("时间", "Time"),point.date),y:.value(metric.unit,point.value),series:.value(L("采样段", "Sample segment"),point.segment))
                            .foregroundStyle(metric == .creditBalance ? theme.companion:theme.accent).lineStyle(StrokeStyle(lineWidth:2))
                        if points.count<40 {PointMark(x:.value(L("时间", "Time"),point.date),y:.value(metric.unit,point.value)).symbolSize(16).foregroundStyle(metric == .creditBalance ? theme.companion:theme.accent)}
                    }
                }
                if let hover, let point = points.closest(to: hover.timeIntervalSince1970) {RuleMark(x:.value(L("查看时间", "Inspected time"),point.date)).foregroundStyle(.secondary.opacity(0.5)).lineStyle(StrokeStyle(dash:[3,3]))}
                if let a=dragStart,let b=dragEnd {RectangleMark(xStart:.value(L("开始", "Start"),min(a,b)),xEnd:.value(L("结束", "End"),max(a,b))).foregroundStyle(.cyan.opacity(0.12))}
            }
            .chartXScale(domain:visibleWindow.start...max(visibleWindow.end,visibleWindow.start.addingTimeInterval(1)))
            .chartYScale(domain:yDomain)
            .chartYAxis {
                AxisMarks(position: .leading) { tick in
                    AxisGridLine()
                    AxisTick()
                    AxisValueLabel(anchor: .trailing) {
                        if let value = tick.as(Double.self) { Text(amount(value)) }
                    }
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                    AxisGridLine()
                    AxisTick()
                    AxisValueLabel(anchor: .top)
                }
            }
            .chartOverlay {proxy in
                GeometryReader {geometry in
                    Rectangle().fill(.clear).contentShape(Rectangle())
                        .onContinuousHover {phase in
                            if case .active(let location)=phase,let frame=proxy.plotFrame {
                                let sample = proxy.value(atX: location.x - geometry[frame].minX, as: Date.self)
                                let snapped = sample.flatMap { points.closest(to: $0.timeIntervalSince1970)?.date }
                                if snapped != hover { hover = snapped }
                            } else {hover=nil}
                        }
                        .gesture(DragGesture(minimumDistance:3).onChanged {value in
                            guard let frame=proxy.plotFrame else{return}
                            let x=geometry[frame].minX
                            dragStart=proxy.value(atX:value.startLocation.x-x,as:Date.self)
                            dragEnd=proxy.value(atX:value.location.x-x,as:Date.self)
                        }.onEnded {_ in
                            if let a=dragStart,let b=dragEnd,let next=visibleWindow.selection(a,b) {change(next)}
                            dragStart=nil;dragEnd=nil
                        })
                }
            }
            .frame(height:220)
            .overlay {if points.isEmpty {Text(busy ? L("正在查询…", "Loading…"):L("此时段暂无可绘制的记录", "No samples for this period")).font(.callout).foregroundStyle(.secondary).allowsHitTesting(false)}}
            .accessibilityLabel(metric.title+L("时间趋势", " over time"))
            if gaps > 0 {Text(L("所选时段包含较长采样间隔，Credit 下降保留为区间观测，不推测其发生时刻或实时速度。", "This range includes long gaps. Credit decreases are recorded for the entire interval. Their exact timing and rates are unknown.")).font(.caption).foregroundStyle(.orange)}
        }
    }
    private var yDomain:ClosedRange<Double> {
        if metric == .quota {return 0...100}
        let low=points.lazy.map(\.value).min() ?? 0,high=points.lazy.map(\.value).max() ?? 1
        if metric.bars {return 0...max(1,high*1.08)}
        let padding=max(1,(high-low)*0.15)
        return (low-padding)...(high+padding)
    }
}
