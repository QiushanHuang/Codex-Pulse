import SwiftUI
import AppKit

private let workbenchSurface = Color(nsColor: .controlBackgroundColor).opacity(0.72)

struct WorkbenchShell: View {
    @ObservedObject var model: PulseModel
    @State private var taskBrowser = WorkbenchTaskBrowser()
    @State private var overview = OverviewSelection()
    private var theme: PulseStyle { model.desktopPreferences.style }
    private var icons: Bool { theme.iconNavigation }

    var body: some View {
        HStack(spacing: 0) {
            WorkbenchNavigation(model: model, state: NavigationState(model: model))
                .equatable()
                .frame(width: icons ? 64 : 200)
                .modifier(PulseNavigationSurface())
                .padding(.vertical, 12).padding(.leading, 12)
            VStack(spacing: 0) {
                if let notice = model.configurationNotice {
                    WorkbenchNotice(message: notice, symbol: "exclamationmark.triangle")
                        .padding(.horizontal, 26).padding(.top, 16)
                }
                if let error = model.error {
                    HStack {
                        WorkbenchNotice(message: error, symbol: "exclamationmark.circle")
                        if !model.running { Button("重新启动监控") { model.start() } }
                        Button { model.error = nil } label: { Image(systemName: "xmark.circle") }
                            .buttonStyle(.plain).accessibilityLabel("关闭错误提示")
                    }.padding(.horizontal, 26).padding(.top, 12)
                }
                if model.running && model.lighting && model.preferences.ambientEnabled && model.preferences.ambientInputEnabled {
                    InputAttentionNotice(model:model).padding(.horizontal,26)
                }
                page.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background { PulseBackdrop().ignoresSafeArea(.container, edges: .top) }
        .frame(minWidth: icons ? 896 : 1024, idealWidth: 1280, minHeight: 640, idealHeight: 820)
        .tint(theme.accent)
        .desktopAppearance(model.desktopPreferences)
        .preferredColorScheme(model.appearance.preferredScheme)
    }

    @ViewBuilder private var page: some View {
        switch model.route {
        case .overview:
            WorkbenchOverview(model: model, selection: $overview)
        case .tasks:
            WorkbenchTaskPage(model: model, browser: $taskBrowser)
        case .quota:
            WorkbenchQuotaPage(model: model, section: $model.quotaSection, selectedID: $model.selectedQuotaID)
        case .devices:
            WorkbenchDevicesPage(model: model)
        case .rules:
            WorkbenchRulesPage(model: model)
        case .studio:
            VStack(spacing: 0) {
                WorkbenchDeviceContext(model: model).padding(.horizontal, 24).padding(.top, 18)
                AmbientLibraryPage(model: model) { model.route = .rules }
            }
        }
    }
}

/// Keep a task's changing token total out of sidebar layout and glass.
private struct NavigationState: Equatable {
    let route: WorkbenchRoute
    let sidebarEnabled: Bool
    let minute: Double
    let attention: Int
    let running: Bool
    let stale: Bool
    let theme: PulseStyle
    let today: Date

    @MainActor init(model: PulseModel) {
        route = model.route
        theme = model.desktopPreferences.style
        sidebarEnabled = model.desktopPreferences.sidebarEnabled
        running = model.running
        stale = model.snapshot.taskSampleStale || model.snapshot.taskError != nil
        minute = floor(model.snapshot.generatedAt / 60)
        attention = running && !stale ? model.snapshot.tasks.filter(TaskStatusFilter.attention.matches).count : 0
        today = Calendar.current.startOfDay(for: Date())
    }
}

private struct WorkbenchNavigation: View, Equatable {
    let model: PulseModel
    let state: NavigationState
    @Environment(\.openWindow) private var openWindow
    private var theme: PulseStyle { state.theme }
    private var icons: Bool { theme.iconNavigation }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.model === rhs.model && lhs.state == rhs.state
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                if !icons {
                    Image(systemName: "waveform.path").font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(theme.accent).accessibilityHidden(true)
                    Text("Codex Pulse").font(.system(size: 16, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.84)
                    Spacer(minLength: 0)
                }
                Button { model.saveDesktopSettings(["iconNavigation": !icons]) } label: {
                    Image(systemName: "sidebar.leading").frame(width: 30, height: 30).contentShape(Rectangle())
                }.buttonStyle(WorkbenchRowButtonStyle()).foregroundStyle(.secondary)
                    .help(icons ? "展开导航" : "收起导航").accessibilityLabel(icons ? "展开导航" : "收起导航")
                    .keyboardShortcut("s", modifiers: [.command, .control])
            }.frame(maxWidth: .infinity).padding(.horizontal, icons ? 0 : 5).padding(.top, 18).padding(.bottom, 23)
            navigationGroup("工作台", routes: [.overview, .tasks, .quota])
            Divider().padding(.horizontal, 9).padding(.vertical, 17)
            navigationGroup("键盘联动", routes: [.devices, .rules, .studio])
            Spacer(minLength: 14)
            VStack(alignment: .leading, spacing: 2) {
                utilityButton("便签模式", symbol: "rectangle.on.rectangle") {
                    model.presentWindow("sticky", using: { openWindow(id: $0) })
                }
                utilityButton(state.sidebarEnabled ? "关闭屏幕侧边栏" : "屏幕侧边栏",
                              symbol: state.sidebarEnabled ? "sidebar.right.fill" : "sidebar.right") {
                    model.toggleSidebar()
                }
                utilityButton("外观与布局", symbol: "paintpalette") {
                    model.settingsCategory = .appearance
                    openWindow(id: "settings")
                }
                utilityButton("设置", symbol: "gearshape") { openWindow(id: "settings") }
                    .keyboardShortcut(",", modifiers: .command)
            }
            Divider().padding(.horizontal, 9).padding(.vertical, 10)
            monitorStatus.padding(.bottom, 12)
        }.padding(.horizontal, 10)
    }

    private func utilityButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).frame(width: 21)
                if !icons { Text(title); Spacer(minLength: 0) }
            }.font(.system(size: 13, weight: .medium)).frame(maxWidth: .infinity, minHeight: 34)
                .padding(.horizontal, icons ? 0 : 10)
        }.buttonStyle(WorkbenchRowButtonStyle()).accessibilityLabel(title).help(title)
    }

    private var monitorStatus: some View {
        let status = !state.running ? "监控已暂停" : state.stale ? "等待同步" : "监控运行中"
        let updated = state.minute > 0 ? workbenchDate(state.minute * 60) : "等待首次数据"
        return Button {
            model.settingsCategory = .general
            openWindow(id: "settings")
        } label: {
            HStack(spacing: 9) {
                Image(systemName: state.running ? "waveform.path.ecg" : "pause.circle")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(state.running && !state.stale ? theme.accent : workbenchAmber)
                    .frame(width: 21)
                if !icons {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(status).font(.callout.weight(.medium))
                        Text(updated).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
                }
            }.frame(maxWidth: .infinity, minHeight: 43).padding(.horizontal, icons ? 0 : 10)
        }.buttonStyle(WorkbenchRowButtonStyle()).accessibilityLabel("\(status)，\(updated)")
            .accessibilityHint("打开后台监控设置").help("\(status) · \(updated) · 打开后台监控设置")
    }

    private func navigationGroup(_ title: String, routes: [WorkbenchRoute]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if !icons {
                Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    .padding(.horizontal, 10).padding(.bottom, 4)
            }
            ForEach(routes) { route in
                let selected = state.route == route
                let attention = route == .tasks ? state.attention : 0
                Button { model.route = route } label: {
                    HStack(spacing: 10) {
                        Image(systemName: route.symbol).font(.system(size: 16)).frame(width: 21)
                            .overlay(alignment: .topTrailing) {
                                if icons && attention > 0 { Circle().fill(workbenchAmber).frame(width: 7, height: 7).offset(x: 5, y: -3) }
                            }
                        if !icons {
                            Text(route.title).font(.system(size: 14, weight: selected ? .semibold : .regular))
                            Spacer(minLength: 0)
                            if attention > 0 {
                                Text("\(attention)").font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(workbenchAmber).padding(.horizontal, 7).padding(.vertical, 2)
                                    .background(workbenchAmber.opacity(0.12), in: Capsule())
                                    .help("\(attention) 个任务需要关注")
                            }
                        }
                    }.padding(.horizontal, icons ? 0 : 10)
                        .frame(maxWidth: .infinity, minHeight: 39)
                        .foregroundStyle(selected ? theme.accent : Color.primary)
                        .background(selected ? theme.accent.opacity(0.13) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }.buttonStyle(WorkbenchRowButtonStyle())
                    .keyboardShortcut(KeyEquivalent(Character(route.shortcut)), modifiers: .command)
                    .help("\(route.title)  ⌘\(route.shortcut)")
                    .accessibilityLabel(route.title).accessibilityValue(attention > 0 ? "\(attention) 项需要关注" : "")
                    .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

}

struct WorkbenchHeader: View {
    let title: String
    var info: String? = nil
    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 29, weight: .bold)).accessibilityAddTraits(.isHeader)
            if let info { PulseInfo(title: title, message: info) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct WorkbenchNotice: View {
    let message: String
    var symbol = "info.circle"
    var body: some View {
        Label {
            Text(message).font(.callout).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        } icon: { Image(systemName: symbol).foregroundStyle(.orange) }
            .frame(maxWidth: .infinity, alignment: .leading).padding(12)
            .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
    }
}

struct WorkbenchEmptyState: View {
    let title: String
    let detail: String
    let symbol: String
    var body: some View {
        VStack(spacing: 13) {
            Image(systemName: symbol).font(.system(size: 30, weight: .light)).foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(detail).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 430)
        }.frame(maxWidth: .infinity).padding(32)
    }
}

/// Uses the bundled layout geometry and the current palette. This is a
/// static illustration, independent of discovery and the live preview lease.
private struct KeyboardIllustration: View {
    @Environment(\.pulseStyle) private var theme
    var body: some View {
        let accent = theme.accent, other = theme.companion
        Canvas { context, size in
            let scale = size.width / 24.8
            for key in AmbientCatalog.shared.keys {
                let bounds = CGRect(x: (key.x + 1.7) * scale, y: key.y * scale,
                                    width: (key.w - 0.12) * scale, height: (key.h - 0.12) * scale)
                let path = Path(roundedRect: bounds, cornerRadius: scale * 0.17)
                let color = key.protected ? other : accent
                let intensity = key.protected ? 0.70 : 0.18 + 0.50 * (1 - key.x / 23)
                context.fill(path, with: .color(color.opacity(intensity)))
                context.stroke(path, with: .color(color.opacity(0.35)), lineWidth: 0.5)
            }
        }.aspectRatio(24.8 / 6.5, contentMode: .fit)
            .padding(11).background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 14))
            .accessibilityHidden(true)
    }
}

private struct WorkbenchDevicesPage: View {
    @ObservedObject var model: PulseModel
    @State private var inspectedID: String?
    private var inventory: DeviceInventory { model.deviceInventory }
    private var inspected: KeyboardDevice? {
        inventory.devices.first { $0.id == inspectedID } ?? model.selectedDevice ?? inventory.devices.first
    }
    private var notice: String? {
        if model.changingProvider || model.directSampleBusy || model.directSampleResult != nil { return nil }
        if model.keyboardStatusCurrent && model.snapshot.keyboard.status == "error" {
            return model.keyboardStatusMessage
        }
        if inventory.isStale() && !inventory.devices.isEmpty { return "设备状态待更新，请重新查找。" }
        if inventory.status != "ready" && inventory.at > 0 { return inventory.message }
        if model.selectedDeviceKey != nil && model.selectedDevice == nil {
            return "已保留原键盘的选择。重新连接后请刷新设备列表。"
        }
        return model.deviceScanNotice
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
                WorkbenchHeader(title: "设备", info: "一次只能联动一台键盘。两种连接方式分别记住设备和灯效，切换后需要手动开启联动。")
                Button { model.rescanDevices() } label: {
                    Label(model.deviceScanAt == nil ? "查找设备" : "正在查找…", systemImage: "arrow.clockwise")
                }.disabled(!model.running || model.deviceScanAt != nil || model.directSampleBusy).controlSize(.large)
            }
            connectionSettings.workbenchCard(inset: 15)
            if let result = model.directSampleResult {
                Label(result.message, systemImage: result == .released ? "checkmark.circle" : "exclamationmark.triangle")
                    .font(.callout).foregroundStyle(result == .released ? model.desktopPreferences.style.accent : workbenchAmber)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
            if !model.running {
                HStack {
                    Label("监控暂停，无法查找设备。", systemImage: "pause.circle").foregroundStyle(.secondary)
                    Spacer()
                    Button("启动监控") { model.start() }
                }.workbenchCard(inset: 14)
            } else if let notice, !notice.isEmpty {
                Label(notice, systemImage: "info.circle")
                    .font(.callout).foregroundStyle(.secondary)
                    .lineLimit(3).help(notice).textSelection(.enabled)
            }
            if inventory.devices.isEmpty {
                noDevices
            } else {
                HStack(alignment: .top, spacing: 22) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("发现的设备（\(inventory.devices.count)）").font(.caption).foregroundStyle(.secondary)
                            ForEach(inventory.devices) { device in deviceRow(device) }
                        }
                    }.frame(width: 205)
                    Divider()
                    if let device = inspected { deviceDetail(device).frame(maxWidth: .infinity, maxHeight: .infinity) }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.padding(28)
            .onChange(of: model.keyboardProvider) { _, _ in inspectedID = nil }
    }

    private var connectionSettings: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Picker("连接方式", selection: Binding(get: { model.keyboardProvider }, set: { model.setKeyboardProvider($0) })) {
                    ForEach(KeyboardProvider.allCases) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented).fixedSize().disabled(model.changingProvider || model.directSampleBusy)
                    .help("切换会关闭联动，分别保留两种连接方式的设备和灯效。")
                PulseInfo(title: "连接方式", message: "LIGHTSPEED 直连仅支持配套接收器上的完整布局 G913。退出 G HUB 后再启用直连。直连临时接管灯效，关闭时归还控制权，不写入板载配置。实机发送帧来自已确认的指令，实际颜色以键盘为准。")
                Spacer(minLength: 8)
                Toggle("键盘联动", isOn: Binding(get: { model.lighting }, set: { model.saveLighting($0) }))
                    .toggleStyle(.switch).disabled(!model.lighting && !model.deviceReady)
                    .help(model.lighting ? "关闭联动并归还灯光控制权" : "先选择一台在线且布局匹配的键盘")
            }
            if model.directSampleBusy {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(model.keyboardStatusMessage).font(.callout).foregroundStyle(.secondary)
                }
            } else if model.changingProvider {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("正在切换连接方式…").font(.callout).foregroundStyle(.secondary)
                }
            } else if model.lighting {
                Text("切换连接方式会关闭联动，设备和灯效分别保存。")
                    .font(.callout).foregroundStyle(.secondary)
            } else if model.isDirectKeyboard && model.selectedDeviceKey != nil {
                HStack(spacing: 12) {
                    Button("试灯 2 秒") { model.sampleDirect() }.disabled(!model.canSampleDirect)
                    Text(model.selectedDevice == nil ? "唤醒已选的 G913 后点“查找设备”，即可试灯。" : "F1–F10 薄荷绿，数字小键盘紫色。2 秒后自动归还灯光控制权。")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            } else if model.isDirectKeyboard {
                Text("请退出 G HUB，接入 G913 的接收器并唤醒键盘。选中设备后开启联动。")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private var noDevices: some View {
        ScrollView {
            VStack(spacing: 14) {
                KeyboardIllustration().frame(maxWidth: 340).padding(.bottom, 4)
                Text(model.deviceScanAt == nil ? "还没有发现键盘" : "正在查找键盘…").font(.title2.weight(.semibold))
                Text(model.isDirectKeyboard ? "确认已选择 LIGHTSPEED 模式，按 Shift 唤醒后再查找。" : "连接兼容键盘并打开 Logitech G HUB。")
                    .foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("离线设计灯效") { model.route = .studio }.buttonStyle(.bordered).controlSize(.large)
            }.frame(maxWidth: .infinity).padding(.vertical, 16)
                .workbenchCard(accent: model.desktopPreferences.style.accent)
                .frame(maxWidth: 610).frame(maxWidth: .infinity)
        }
    }

    private func deviceRow(_ device: KeyboardDevice) -> some View {
        Button { inspectedID = device.id } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "keyboard").font(.title3).foregroundStyle(device.isVerified ? model.desktopPreferences.style.accent : Color.secondary)
                VStack(alignment: .leading, spacing: 6) {
                    Text(device.name).font(.callout.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                    Text(device.connection).font(.caption).foregroundStyle(.secondary)
                    Text(device.supportLabel).font(.caption).foregroundStyle(device.isVerified ? model.desktopPreferences.style.accent : Color.secondary)
                    if model.selectedDeviceKey == device.key { Text("已选择").font(.caption2).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 0)
            }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(inspected?.id == device.id ? model.desktopPreferences.style.accent.opacity(0.12) : workbenchSurface, in: RoundedRectangle(cornerRadius: 9))
        }.buttonStyle(.plain).accessibilityAddTraits(inspected?.id == device.id ? .isSelected : [])
    }
    private func deviceDetail(_ device: KeyboardDevice) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(device.name).font(.title.weight(.semibold))
                    Text(model.isDirectKeyboard ? "LIGHTSPEED 直连" : "\(device.connection) · G HUB").foregroundStyle(.secondary)
                }
                HStack(spacing: 12) {
                    Label(device.supportLabel, systemImage: device.isVerified ? "checkmark.seal.fill" : "info.circle")
                        .foregroundStyle(device.isVerified ? model.desktopPreferences.style.accent : Color.secondary)
                    if model.running && !inventory.isStale() { Text(["ACTIVE": "设备在线", "INACTIVE": "设备离线", "UNKNOWN": "连接待确认"][device.state] ?? "连接待确认").foregroundStyle(.secondary) }
                }.font(.callout)
                if device.isVerified && device.layoutId != nil {
                    KeyboardIllustration().frame(maxWidth: 370).padding(.vertical, 4)
                }
                Text(device.reason).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if model.selectedDeviceKey == device.key {
                    HStack {
                        Label("已选择", systemImage: "checkmark.circle.fill").foregroundStyle(model.desktopPreferences.style.accent)
                        Text(model.keyboardStatusMessage).font(.callout).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack {
                        Button("配置联动") { model.route = .rules }.buttonStyle(.borderedProminent)
                        Button("灯效工作室") { model.route = .studio }.buttonStyle(.bordered)
                    }.controlSize(.large)
                } else {
                    Button("选择此设备") { model.selectDevice(device) }.buttonStyle(.borderedProminent).controlSize(.large)
                        .disabled(!model.canSelectDevice(device))
                    if model.selectedDeviceKey != nil {
                        Text(model.isDirectKeyboard ? "切换直连键盘会关闭联动，请确认新设备后再开启。" : "切换时先释放当前设备，再尝试接管所选设备。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if device.isVerified, !device.capabilities.isEmpty {
                    Divider()
                    Text("适配能力").font(.headline)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), alignment: .leading)], alignment: .leading, spacing: 12) {
                        ForEach(device.capabilities, id: \.self) { capability in
                            Label(capabilityLabel(capability), systemImage: "checkmark.circle").font(.callout).foregroundStyle(model.desktopPreferences.style.accent)
                        }
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private func capabilityLabel(_ value: String) -> String {
        ["quota": "额度显示", "quotaBar": "额度显示", "quota-keys": "额度功能键", "logo": "Logo 提醒", "keypad": "任务状态区域", "numpad": "数字小键盘", "gkeys": "G 键灯光", "g-keys": "G 键灯光", "per-key-rgb": "逐键灯光", "perKeyRGB": "逐键灯光", "ambient": "非功能区灯效", "reactive": "输入响应", "temporary-viewer": "临时接管与恢复", "temporary-hid": "临时灯效控制", "idle-policy": "空闲省电"][value] ?? value
    }
}

private struct WorkbenchDeviceContext: View {
    @ObservedObject var model: PulseModel
    private var status: String {
        if !model.running || model.changingProvider || model.lighting ||
            (model.keyboardStatusCurrent && model.snapshot.keyboard.status == "error") {
            return model.keyboardStatusMessage
        }
        return model.deviceReady ? model.keyboardStatusMessage : "可浏览设计 · 等待可用设备"
    }
    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "keyboard").foregroundStyle(model.desktopPreferences.style.accent)
            Text(model.selectedDevice?.name ?? (model.selectedDeviceKey != nil ? "所选设备暂不可用" : "尚未选择设备")).font(.callout.weight(.medium))
            Text(status)
                .font(.caption).foregroundStyle(.secondary).lineLimit(2).help(status)
            Spacer()
            if model.lighting && !model.deviceReady {
                Button("关闭联动") { model.saveLighting(false) }.controlSize(.small)
            }
            Button("设备管理") { model.route = .devices }.buttonStyle(.plain).foregroundStyle(model.desktopPreferences.style.accent)
        }.padding(12).background(workbenchSurface, in: RoundedRectangle(cornerRadius: 9))
    }
}

private struct WorkbenchRulesPage: View {
    @ObservedObject var model: PulseModel
    @State private var showBrightness = false
    private let rules: [(String, String, String)] = [
        ("额度变化", "功能键额度条", "用灯光长度显示剩余额度"),
        ("任务运行", "任务状态区域", "按运行数量切换动效"),
        ("轮次结束", "任务状态区域", "绿光提示本轮回复结束"),
        ("失败或中断", "任务状态区域", "提醒需要关注"),
        ("额度重置 / 低额度", "Logo 提醒区", "区分重置提示与额度不足")
    ]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                WorkbenchHeader(title: "联动规则")
                WorkbenchDeviceContext(model: model)
                if model.isDirectKeyboard {
                    Label("直连临时控制灯光。非功能区默认暗，开启底光或灯效后可调整。发送帧仅表示指令已确认，实际颜色以键盘为准。",
                          systemImage: "info.circle").font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if model.selectedDevice?.isVerified == true, model.selectedDevice?.layoutId != nil {
                    LightingPanel(model: model).padding(20).background(workbenchSurface, in: RoundedRectangle(cornerRadius: 12))
                    DisclosureGroup(model.isDirectKeyboard ? "亮度与颜色" : "亮度与省电", isExpanded: $showBrightness) {
                        LightSettingsSheet(model: model, embedded: true).padding(.top, 18)
                    }.padding(20).background(workbenchSurface, in: RoundedRectangle(cornerRadius: 12))
                } else {
                    WorkbenchEmptyState(title: model.selectedDeviceKey == nil ? "选择设备后配置联动" : "等待所选键盘连接", detail: model.isDirectKeyboard ? "退出 G HUB，按 Shift 唤醒 G913 后重新查找。" : "请连接兼容键盘并打开 G HUB。", symbol: "keyboard")
                    HStack {
                        Button("选择设备") { model.route = .devices }.buttonStyle(.borderedProminent)
                        Button("浏览灯效") { model.route = .studio }.buttonStyle(.bordered)
                    }.frame(maxWidth: .infinity)
                }
                DisclosureGroup("状态与灯光对应") {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(rules, id: \.0) { trigger, zone, effect in
                            HStack(spacing: 14) {
                                Text(trigger).font(.callout.weight(.medium)).frame(width: 130, alignment: .leading)
                                Image(systemName: "arrow.right").font(.caption).foregroundStyle(.tertiary)
                                Text(zone).font(.callout).frame(width: 120, alignment: .leading)
                                Text(effect).font(.callout).foregroundStyle(.secondary)
                                Spacer(minLength: 0)
                            }.padding(.vertical, 13)
                            if trigger != rules.last?.0 { Divider() }
                        }
                    }.padding(.top, 8)
                }.padding(20).background(workbenchSurface, in: RoundedRectangle(cornerRadius: 12))
            }.padding(28)
        }
    }
}

func workbenchDate(_ timestamp: Double, includeYear: Bool = false) -> String {
    guard timestamp.isFinite, timestamp > 0 else { return "尚未更新" }
    let date = Date(timeIntervalSince1970: timestamp)
    if includeYear { return date.formatted(.dateTime.locale(Locale(identifier:"zh_CN")).year().month().day().hour().minute()) }
    if Calendar.current.isDateInToday(date) { return "今天 \(date.formatted(.dateTime.locale(Locale(identifier:"zh_CN")).hour().minute()))" }
    return date.formatted(.dateTime.locale(Locale(identifier:"zh_CN")).month().day().hour().minute())
}
