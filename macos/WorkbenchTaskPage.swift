import AppKit
import SwiftUI

extension PulseTask {
    var workbenchTitle: String { title.isEmpty ? "未命名任务" : title }
    var workbenchSymbol: String {
        switch status {
        case "active": return "waveform.path.ecg"
        case "waiting_input": return "bubble.left"
        case "waiting_approval": return "hand.raised"
        case "completed": return "checkmark.circle"
        case "failed": return "exclamationmark.octagon"
        case "interrupted": return "pause.circle"
        default: return "questionmark.circle"
        }
    }
    func workbenchTint(accent: Color) -> Color {
        switch status {
        case "active": return accent
        case "waiting_input", "waiting_approval", "interrupted": return workbenchAmber
        case "failed": return .red
        default: return .secondary
        }
    }
}

struct WorkbenchTaskFreshness: View {
    let snapshot: PulseSnapshot
    var running = true
    var body: some View {
        if !running {
            WorkbenchNotice(message: snapshot.tasks.isEmpty ? "监控已暂停。" : "监控已暂停，以下是上次记录。", symbol: "pause.circle")
        } else if let error = snapshot.taskError {
            WorkbenchNotice(message: "任务更新失败。\(error)" + (snapshot.tasks.isEmpty ? "" : " 以下是上次记录。"),
                            symbol: "exclamationmark.triangle")
        } else if snapshot.generatedAt <= 0 {
            WorkbenchNotice(message: "等待首次任务采样。", symbol: "clock")
        } else if snapshot.taskSampleStale {
            WorkbenchNotice(message: snapshot.tasks.isEmpty ? "任务数据待更新。" : "任务数据待更新，以下是上次记录。", symbol: "clock")
        }
    }
}

struct WorkbenchTaskPage: View {
    @ObservedObject var model: PulseModel
    @Binding var browser: WorkbenchTaskBrowser
    @FocusState private var searching: Bool
    @FocusState private var listFocused: Bool
    @Environment(\.pulseStyle) private var theme
    private var tasks: [PulseTask] { browser.results(in: model.snapshot.tasks) }

    var body: some View {
        let visible = tasks
        let comparison = TaskTokenComparison(tasks: visible)
        GeometryReader { geometry in
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    WorkbenchHeader(title: "任务", info: "显示本机最近 30 个未归档会话。异步提问的会话可以同时处于运行中和等待回答。轮次结束仅表示本次回复结束。")
                    Picker("展示方式", selection: $browser.comparing) {
                        Text("会话列表").tag(false)
                        Text("用量对比").tag(true)
                    }.pickerStyle(.segmented).labelsHidden().fixedSize().accessibilityLabel("任务展示方式")
                }
                WorkbenchTaskFreshness(snapshot: model.snapshot, running: model.running)
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 0) {
                        controls.padding(16)
                        Divider()
                        if browser.comparing {
                            HStack(spacing: 4) {
                                Text("会话累计 Token").font(.callout.weight(.medium))
                                PulseInfo(title: "用量对比", message: "所有条形共用零起点和同一最大值。未提供用量的会话不参与比较。")
                            }.padding(.horizontal, 16).padding(.top, 6)
                        }
                        if visible.isEmpty {
                            emptyQueue
                        } else {
                            taskList(visible, comparison: comparison)
                        }
                        Divider()
                        HStack {
                            Text(model.snapshot.hasWorkbenchTaskSample ? "\(visible.count) 个会话" : "等待任务数据")
                            Spacer()
                            if browser.comparing {
                                Text("\(comparison.knownCount) 项可比较")
                                if comparison.missingCount > 0 { Text("· \(comparison.missingCount) 项未提供") }
                            }
                        }.font(.caption).foregroundStyle(.secondary).padding(.horizontal, 16).padding(.vertical, 10)
                    }.workbenchCard(inset: 0)
                    if !visible.isEmpty {
                        ScrollView {
                            if let task = visible.first(where: { $0.id == browser.selectedID }) {
                                WorkbenchTaskInspector(task: task) { model.openTask(task) }
                                    .id(task.id)
                            }
                        }.frame(width: min(350, max(250, (geometry.size.width - 56) * 0.32)))
                    }
                }
            }.padding(28)
        }
        .onChange(of: visible.map(\.id), initial: true) { _, _ in browser.reconcile(with: visible) }
        .onChange(of: model.taskRequest, initial: true) { _, request in
            guard let request else { return }
            browser.open(request.filter, selecting: request.selectedID)
            if request.compare { browser.comparing = true; browser.order = .tokensDescending }
            browser.reconcile(with: browser.results(in: model.snapshot.tasks))
            model.taskRequest = nil
            if request.search { searching = true }
        }
    }

    private var controls: some View {
        let counts = browser.counts(in: model.snapshot.tasks)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                HStack(spacing: 7) {
                    Button { searching = true } label: { Image(systemName: "magnifyingglass") }
                        .buttonStyle(.plain).foregroundStyle(.secondary).keyboardShortcut("f", modifiers: .command)
                        .help("搜索任务 (⌘F)").accessibilityLabel("搜索任务")
                    TextField("搜索名称或会话 ID", text: $browser.query)
                        .textFieldStyle(.plain).focused($searching).accessibilityLabel("搜索名称或会话 ID")
                        .onSubmit { if !tasks.isEmpty { listFocused = true } }
                        .onExitCommand { if !browser.query.isEmpty { browser.clearSearch() } else { searching = false } }
                    if !browser.query.isEmpty {
                        Button { browser.query = ""; searching = true } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("清除任务搜索")
                    }
                }.padding(.horizontal, 9).frame(height: 32)
                    .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 7))
                    .overlay {
                        RoundedRectangle(cornerRadius: 7).strokeBorder(searching ? theme.accent : Color.primary.opacity(0.12))
                            .allowsHitTesting(false)
                    }
                Menu {
                    Picker("任务排序", selection: $browser.order) {
                        ForEach(TaskSortOrder.allCases) { Text($0.title).tag($0) }
                    }
                } label: { Label("排序", systemImage: "arrow.up.arrow.down") }
                    .menuStyle(.borderlessButton).fixedSize().help("排序 · \(browser.order.title)")
                    .accessibilityLabel("任务排序，\(browser.order.title)")
            }
            Picker("任务状态", selection: $browser.filter) {
                ForEach(TaskStatusFilter.allCases) { filter in
                    Text(model.snapshot.hasWorkbenchTaskSample ? "\(filter.title) \(counts[filter] ?? 0)" : filter.title).tag(filter)
                }
            }.pickerStyle(.segmented).labelsHidden().accessibilityLabel("任务状态")
        }
    }

    private var emptyQueue: some View {
        VStack(spacing: 0) {
            if !model.snapshot.hasWorkbenchTaskSample {
                Label("等待会话数据", systemImage: "clock").foregroundStyle(.secondary)
            } else {
                WorkbenchEmptyState(title: model.snapshot.tasks.isEmpty ? "还没有任务记录" : "没有匹配的会话",
                                detail: model.snapshot.tasks.isEmpty ? "在 Codex 开始一个会话后可在这里查看。" : "可以更换关键词或状态。",
                                symbol: model.snapshot.tasks.isEmpty ? "bubble.left.and.bubble.right" : "magnifyingglass")
            }
            if !browser.query.isEmpty || browser.filter != .all {
                Button("清除筛选") { browser.query = ""; browser.filter = .all }
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func taskList(_ visible: [PulseTask], comparison: TaskTokenComparison) -> some View {
        ScrollViewReader { proxy in
            List(selection: $browser.selectedID) {
                ForEach(visible) { task in
                    taskRow(task, comparison: comparison)
                        .tag(task.id)
                        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                }
            }.listStyle(.plain).scrollContentBackground(.hidden).focused($listFocused)
                .contextMenu(forSelectionType: String.self) { selection in
                    if let id = selection.first, let task = visible.first(where: { $0.id == id }) {
                        Button("在 Codex 中打开") { model.openTask(task) }.disabled(WorkbenchTasks.taskURL(for: task) == nil)
                        Button("复制会话 ID") { copyTaskID(task) }
                    }
                } primaryAction: { selection in
                    if let id = selection.first, let task = visible.first(where: { $0.id == id }),
                       WorkbenchTasks.taskURL(for: task) != nil { model.openTask(task) }
                }
                .onChange(of: browser.selectedID, initial: true) { _, id in
                    if let id { proxy.scrollTo(id) }
                }
        }
    }

    private func taskRow(_ task: PulseTask, comparison: TaskTokenComparison) -> some View {
        let isSelected = task.id == browser.selectedID
        return HStack(spacing: 10) {
            Capsule().fill(isSelected ? theme.accent : .clear).frame(width: 3)
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 9) {
                    Text(task.workbenchTitle).font(.system(size: 14, weight: .medium)).lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Label(task.label, systemImage: task.workbenchSymbol)
                        .font(.caption.weight(.medium)).fixedSize().foregroundStyle(task.workbenchTint(accent: theme.accent))
                }
                if browser.comparing {
                    HStack(spacing: 12) {
                        if let fraction = comparison.fraction(for: task) {
                            WorkbenchMeter(fraction: fraction)
                        } else { Spacer(minLength: 0) }
                        Text(task.comparableTokens.map { $0.formatted() } ?? "未提供")
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            .frame(minWidth: 74, alignment: .trailing)
                    }
                } else {
                    HStack(spacing: 7) {
                        Text(workbenchDate(task.at))
                        Text("·")
                        Text(task.comparableTokens == nil ? "Token 未提供" : task.tokenLabel)
                    }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
        }.padding(.vertical, theme.compactRows ? 3 : 7).contentShape(Rectangle())
            .accessibilityElement(children: .combine)
            .help(task.workbenchTitle + " · " + (task.comparableTokens.map { "\($0.formatted()) tokens" } ?? "Token 未提供"))
    }
}

private func copyTaskID(_ task: PulseTask) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(task.id, forType: .string)
}

private struct WorkbenchTaskInspector: View {
    let task: PulseTask
    let open: () -> Void
    @State private var showingID = false
    @Environment(\.pulseStyle) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Label(task.label, systemImage: task.workbenchSymbol)
                    .font(.callout.weight(.semibold)).foregroundStyle(task.workbenchTint(accent: theme.accent))
                if task.isRunning == true && task.status == "waiting_input" {
                    Text("· 仍在运行").font(.caption).foregroundStyle(.secondary)
                }
            }
            Text(task.workbenchTitle).font(.title2.weight(.semibold)).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            Label(workbenchDate(task.at, includeYear: true), systemImage: "clock")
                .font(.caption).foregroundStyle(.secondary).accessibilityLabel("最近活动 \(workbenchDate(task.at, includeYear: true))")
            Button(action: open) {
                Label("在 Codex 中打开", systemImage: "arrow.up.right.square").frame(maxWidth: .infinity)
            }.buttonStyle(.borderedProminent).controlSize(.large).disabled(WorkbenchTasks.taskURL(for: task) == nil)
                .keyboardShortcut("o", modifiers: .command).help("在 Codex 中打开  ⌘O")
            if WorkbenchTasks.taskURL(for: task) == nil {
                Text("会话缺少可打开的标识。").font(.caption).foregroundStyle(.secondary)
            }
            Divider()
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 3) {
                    Text("累计 Token").font(.callout).foregroundStyle(.secondary)
                    PulseInfo(title: "会话用量", message: "累计用量包含输入和输出。缓存输入属于输入的一部分。服务未提供单个会话的 Credit 消耗。")
                }
                Text(task.comparableTokens.map { $0.formatted() } ?? "未提供")
                    .font(.system(size: 30, weight: .semibold, design: .rounded)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.55).textSelection(.enabled)
            }
            VStack(spacing: 10) {
                tokenLine("输入", value: task.inputTokens)
                tokenLine("其中缓存输入", value: task.cachedInputTokens).padding(.leading, 12)
                tokenLine("输出", value: task.outputTokens)
            }
            Divider()
            DisclosureGroup("会话 ID", isExpanded: $showingID) {
                HStack(alignment: .top, spacing: 7) {
                    Text(task.id).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button { copyTaskID(task) } label: { Image(systemName: "doc.on.doc") }
                        .help("复制会话 ID").accessibilityLabel("复制会话 ID")
                }.padding(.top, 6)
            }.font(.callout)
        }.workbenchCard()
    }

    private func tokenLine(_ title: String, value: Int?) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value.flatMap { $0 >= 0 ? $0.formatted() : nil } ?? "未提供").monospacedDigit().textSelection(.enabled)
        }.font(.callout)
    }
}
