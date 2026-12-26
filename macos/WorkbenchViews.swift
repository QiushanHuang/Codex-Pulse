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
                    WorkbenchNotice(message: PulseL10n.message(notice), symbol: "exclamationmark.triangle")
                        .padding(.horizontal, 26).padding(.top, 16)
                }
                if let error = model.error {
                    HStack {
                        WorkbenchNotice(message: PulseL10n.message(error), symbol: "exclamationmark.circle")
                        if !model.running { Button(L("重新启动监控", "Restart monitoring")) { model.start() } }
                        Button { model.error = nil } label: { Image(systemName: "xmark.circle") }
                            .buttonStyle(.plain).accessibilityLabel(L("关闭错误提示", "Dismiss error"))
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
                    .help(icons ? L("展开导航", "Expand navigation") : L("收起导航", "Collapse navigation")).accessibilityLabel(icons ? L("展开导航", "Expand navigation") : L("收起导航", "Collapse navigation"))
                    .keyboardShortcut("s", modifiers: [.command, .control])
            }.frame(maxWidth: .infinity).padding(.horizontal, icons ? 0 : 5).padding(.top, 18).padding(.bottom, 23)
            navigationGroup(L("工作台", "Workbench"), routes: [.overview, .tasks, .quota])
            Divider().padding(.horizontal, 9).padding(.vertical, 17)
            navigationGroup(L("键盘联动", "Keyboard lighting"), routes: [.devices, .rules, .studio])
            Spacer(minLength: 14)
            VStack(alignment: .leading, spacing: 2) {
                utilityButton(L("便签模式", "Sticky Card"), symbol: "rectangle.on.rectangle") {
                    model.presentWindow("sticky", using: { openWindow(id: $0) })
                }
                utilityButton(state.sidebarEnabled ? L("关闭屏幕侧边栏", "Hide Sidebar") : L("屏幕侧边栏", "Sidebar"),
                              symbol: state.sidebarEnabled ? "sidebar.right.fill" : "sidebar.right") {
                    model.toggleSidebar()
                }
                utilityButton(L("外观与布局", "Appearance & Layout"), symbol: "paintpalette") {
                    model.settingsCategory = .appearance
                    openWindow(id: "settings")
                }
                utilityButton(L("设置", "Settings"), symbol: "gearshape") { openWindow(id: "settings") }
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
                if !icons { Text(title).lineLimit(1).minimumScaleFactor(0.82); Spacer(minLength: 0) }
            }.font(.system(size: 13, weight: .medium)).frame(maxWidth: .infinity, minHeight: 34)
                .padding(.horizontal, icons ? 0 : 10)
        }.buttonStyle(WorkbenchRowButtonStyle()).accessibilityLabel(title).help(title)
    }

    private var monitorStatus: some View {
        let status = !state.running ? L("监控已暂停", "Monitoring paused") : state.stale ? L("等待同步", "Waiting for sync") : L("监控运行中", "Monitoring")
        let updated = state.minute > 0 ? workbenchDate(state.minute * 60) : L("等待首次数据", "Waiting for data")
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
                        Text(status).font(.callout.weight(.medium)).lineLimit(1).minimumScaleFactor(0.87)
                        Text(updated).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            .lineLimit(1).minimumScaleFactor(0.84)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
                }
            }.frame(maxWidth: .infinity, minHeight: 43).padding(.horizontal, icons ? 0 : 10)
        }.buttonStyle(WorkbenchRowButtonStyle()).accessibilityLabel(L("\(status)，\(updated)", "\(status), \(updated)"))
            .accessibilityHint(L("打开后台监控设置", "Open monitoring settings")).help(L("\(status) · \(updated) · 打开后台监控设置", "\(status) · \(updated) · Open monitoring settings"))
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
                                .lineLimit(1).minimumScaleFactor(0.87)
                            Spacer(minLength: 0)
                            if attention > 0 {
                                Text("\(attention)").font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(workbenchAmber).padding(.horizontal, 7).padding(.vertical, 2)
                                    .background(workbenchAmber.opacity(0.12), in: Capsule())
                                    .help(L("\(attention) 个任务需要关注", "Needs attention: \(attention)"))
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
                    .accessibilityLabel(route.title).accessibilityValue(attention > 0 ? L("\(attention) 项需要关注", "Needs attention: \(attention)") : "")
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
        if inventory.isStale() && !inventory.devices.isEmpty { return L("设备状态待更新，请重新查找。", "Device status is out of date. Scan again.") }
        if inventory.status != "ready" && inventory.at > 0 { return PulseL10n.message(inventory.message) }
        if model.selectedDeviceKey != nil && model.selectedDevice == nil {
            return L("已保留原键盘的选择。重新连接后请刷新设备列表。", "Your previous keyboard is still selected. Scan again after reconnecting it.")
        }
        return model.deviceScanNotice.map(PulseL10n.message)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
                WorkbenchHeader(title: L("设备", "Devices"), info: L("一次只能联动一台键盘。两种连接方式分别记住设备和灯效，切换后需要手动开启联动。", "Pulse controls one keyboard at a time. Each connection mode remembers its own device and effects. Turn lighting back on after switching modes."))
                Button { model.rescanDevices() } label: {
                    Label(model.deviceScanAt == nil ? L("查找设备", "Scan for Devices") : L("正在查找…", "Scanning…"), systemImage: "arrow.clockwise")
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
                    Label(L("监控暂停，无法查找设备。", "Resume monitoring to scan for devices."), systemImage: "pause.circle").foregroundStyle(.secondary)
                    Spacer()
                    Button(L("启动监控", "Start monitoring")) { model.start() }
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
                            Text(L("发现的设备（\(inventory.devices.count)）", "Devices found (\(inventory.devices.count))")).font(.caption).foregroundStyle(.secondary)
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
                Picker(L("连接方式", "Connection"), selection: Binding(get: { model.keyboardProvider }, set: { model.setKeyboardProvider($0) })) {
                    ForEach(KeyboardProvider.allCases) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented).fixedSize().disabled(model.changingProvider || model.directSampleBusy)
                    .help(L("切换会关闭联动，分别保留两种连接方式的设备和灯效。", "Switching turns off lighting. Each mode keeps its device and effects."))
                PulseInfo(title: L("连接方式", "Connection"), message: L("LIGHTSPEED 直连仅支持配套接收器上的完整布局 G913。退出 G HUB 后再启用直连。直连临时接管灯效，关闭时归还控制权，不写入板载配置。实机发送帧来自已确认的指令，实际颜色以键盘为准。", "Direct mode requires a full-size G913 and its matched LIGHTSPEED receiver. Quit G HUB first. Pulse controls the lights temporarily and releases them when you turn linking off. Onboard profiles stay unchanged. The preview shows acknowledged commands. Check the keyboard for actual colors."))
                Spacer(minLength: 8)
                Toggle(L("键盘联动", "Keyboard lighting"), isOn: Binding(get: { model.lighting }, set: { model.saveLighting($0) }))
                    .toggleStyle(.switch).disabled(!model.lighting && !model.deviceReady)
                    .help(model.lighting ? L("关闭联动并归还灯光控制权", "Turn off lighting and release control") : L("先选择一台在线且布局匹配的键盘", "Select a connected keyboard with a matching layout first"))
            }
            if model.directSampleBusy {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(model.keyboardStatusMessage).font(.callout).foregroundStyle(.secondary)
                }
            } else if model.changingProvider {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(L("正在切换连接方式…", "Switching connection modes…")).font(.callout).foregroundStyle(.secondary)
                }
            } else if model.lighting {
                Text(L("切换连接方式会关闭联动，设备和灯效分别保存。", "Switching turns off lighting. Each mode remembers its own device and effects."))
                    .font(.callout).foregroundStyle(.secondary)
            } else if model.isDirectKeyboard && model.selectedDeviceKey != nil {
                HStack(spacing: 12) {
                    Button(L("试灯 2 秒", "Test lights for 2s")) { model.sampleDirect() }.disabled(!model.canSampleDirect)
                    Text(model.selectedDevice == nil ? L("唤醒已选的 G913 后点“查找设备”，即可试灯。", "Wake the selected G913 and scan for devices to test its lights.") : L("F1–F10 薄荷绿，数字小键盘紫色。2 秒后自动归还灯光控制权。", "F1–F10 turn mint and the number pad purple. The keyboard regains control after two seconds."))
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            } else if model.isDirectKeyboard {
                Text(L("请退出 G HUB，接入 G913 的接收器并唤醒键盘。选中设备后开启联动。", "Quit G HUB, plug in the G913 receiver and wake the keyboard. Select the keyboard to enable lighting."))
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private var noDevices: some View {
        ScrollView {
            VStack(spacing: 14) {
                KeyboardIllustration().frame(maxWidth: 340).padding(.bottom, 4)
                Text(model.deviceScanAt == nil ? L("还没有发现键盘", "No keyboard found") : L("正在查找键盘…", "Looking for keyboards…")).font(.title2.weight(.semibold))
                Text(model.isDirectKeyboard ? L("确认已选择 LIGHTSPEED 模式，按 Shift 唤醒后再查找。", "Switch to LIGHTSPEED, press Shift to wake the keyboard and scan again.") : L("连接兼容键盘并打开 Logitech G HUB。", "Connect a supported keyboard and open Logitech G HUB."))
                    .foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button(L("离线设计灯效", "Design effects offline")) { model.route = .studio }.buttonStyle(.bordered).controlSize(.large)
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
                    if model.selectedDeviceKey == device.key { Text(L("已选择", "Selected")).font(.caption2).foregroundStyle(.secondary) }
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
                    Text(model.isDirectKeyboard ? L("LIGHTSPEED 直连", "LIGHTSPEED Direct") : "\(device.connection) · G HUB").foregroundStyle(.secondary)
                }
                HStack(spacing: 12) {
                    Label(device.supportLabel, systemImage: device.isVerified ? "checkmark.seal.fill" : "info.circle")
                        .foregroundStyle(device.isVerified ? model.desktopPreferences.style.accent : Color.secondary)
                    if model.running && !inventory.isStale() { Text(["ACTIVE": L("设备在线", "Online"), "INACTIVE": L("设备离线", "Offline"), "UNKNOWN": L("连接待确认", "Connection unknown")][device.state] ?? L("连接待确认", "Connection unknown")).foregroundStyle(.secondary) }
                }.font(.callout)
                if device.isVerified && device.layoutId != nil {
                    KeyboardIllustration().frame(maxWidth: 370).padding(.vertical, 4)
                }
                Text(PulseL10n.message(device.reason)).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if model.selectedDeviceKey == device.key {
                    HStack {
                        Label(L("已选择", "Selected"), systemImage: "checkmark.circle.fill").foregroundStyle(model.desktopPreferences.style.accent)
                        Text(model.keyboardStatusMessage).font(.callout).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack {
                        Button(L("配置联动", "Lighting Rules")) { model.route = .rules }.buttonStyle(.borderedProminent)
                        Button(L("灯效工作室", "Lighting Studio")) { model.route = .studio }.buttonStyle(.bordered)
                    }.controlSize(.large)
                } else {
                    Button(L("选择此设备", "Select this device")) { model.selectDevice(device) }.buttonStyle(.borderedProminent).controlSize(.large)
                        .disabled(!model.canSelectDevice(device))
                    if model.selectedDeviceKey != nil {
                        Text(model.isDirectKeyboard ? L("切换直连键盘会关闭联动，请确认新设备后再开启。", "Switching keyboards turns off lighting. Confirm the new keyboard before turning it back on.") : L("切换时先释放当前设备，再尝试接管所选设备。", "Pulse releases the current device before connecting to the selected one."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if device.isVerified, !device.capabilities.isEmpty {
                    Divider()
                    Text(L("适配能力", "Supported features")).font(.headline)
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
        switch value {
        case "quota", "quotaBar": return L("额度显示", "Quota display")
        case "quota-keys": return L("额度功能键", "Quota on F-keys")
        case "logo": return L("Logo 提醒", "Logo alerts")
        case "keypad": return L("任务状态区域", "Task status")
        case "numpad": return L("数字小键盘", "Number pad")
        case "gkeys", "g-keys": return L("G 键灯光", "G-key lighting")
        case "per-key-rgb", "perKeyRGB": return L("逐键灯光", "Per-key lighting")
        case "ambient": return L("非功能区灯效", "Ambient effects")
        case "reactive": return L("输入响应", "Typing effects")
        case "temporary-viewer": return L("临时接管与恢复", "Temporary control")
        case "temporary-hid": return L("临时灯效控制", "Temporary lighting")
        case "idle-policy": return L("空闲省电", "Idle power saving")
        default: return value
        }
    }
}

private struct WorkbenchDeviceContext: View {
    @ObservedObject var model: PulseModel
    private var status: String {
        if !model.running || model.changingProvider || model.lighting ||
            (model.keyboardStatusCurrent && model.snapshot.keyboard.status == "error") {
            return model.keyboardStatusMessage
        }
        return model.deviceReady ? model.keyboardStatusMessage : L("可浏览设计 · 等待可用设备", "Preview available · Waiting for a device")
    }
    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "keyboard").foregroundStyle(model.desktopPreferences.style.accent)
            Text(model.selectedDevice?.name ?? (model.selectedDeviceKey != nil ? L("所选设备暂不可用", "Device unavailable") : L("尚未选择设备", "No device selected"))).font(.callout.weight(.medium))
            Text(status)
                .font(.caption).foregroundStyle(.secondary).lineLimit(2).help(status)
            Spacer()
            if model.lighting && !model.deviceReady {
                Button(L("关闭联动", "Turn off lighting")) { model.saveLighting(false) }.controlSize(.small)
            }
            Button(L("设备管理", "Manage devices")) { model.route = .devices }.buttonStyle(.plain).foregroundStyle(model.desktopPreferences.style.accent)
        }.padding(12).background(workbenchSurface, in: RoundedRectangle(cornerRadius: 9))
    }
}

private struct WorkbenchRulesPage: View {
    @ObservedObject var model: PulseModel
    @State private var showBrightness = false
    private var rules: [(String, String, String)] { [
        (L("额度变化", "Quota change"), L("功能键额度条", "Function keys"), L("用灯光长度显示剩余额度", "The lit portion shows your remaining quota.")),
        (L("任务运行", "Running tasks"), L("任务状态区域", "Task status"), L("按运行数量切换动效", "The effect changes with the number of active tasks.")),
        (L("轮次结束", "Turn ended"), L("任务状态区域", "Task status"), L("绿光提示本轮回复结束", "Green signals the end of a reply.")),
        (L("失败或中断", "Failure or interruption"), L("任务状态区域", "Task status"), L("提醒需要关注", "The lights signal that a task needs attention.")),
        (L("额度重置 / 低额度", "Reset or low quota"), L("Logo 提醒区", "Logo"), L("区分重置提示与额度不足", "Reset and low quota use different signals."))
    ] }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                WorkbenchHeader(title: L("联动规则", "Lighting Rules"))
                WorkbenchDeviceContext(model: model)
                if model.isDirectKeyboard {
                    Label(L("直连临时控制灯光。非功能区默认暗，开启底光或灯效后可调整。发送帧仅表示指令已确认，实际颜色以键盘为准。", "Direct mode controls lighting temporarily. Other keys stay dark until you enable a background or effect. The preview shows acknowledged frames. Check the keyboard for actual colors."),
                          systemImage: "info.circle").font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if model.selectedDevice?.isVerified == true, model.selectedDevice?.layoutId != nil {
                    LightingPanel(model: model).padding(20).background(workbenchSurface, in: RoundedRectangle(cornerRadius: 12))
                    DisclosureGroup(model.isDirectKeyboard ? L("亮度与颜色", "Brightness & Color") : L("亮度与省电", "Brightness & Power"), isExpanded: $showBrightness) {
                        LightSettingsSheet(model: model, embedded: true).padding(.top, 18)
                    }.padding(20).background(workbenchSurface, in: RoundedRectangle(cornerRadius: 12))
                } else {
                    WorkbenchEmptyState(title: model.selectedDeviceKey == nil ? L("选择设备后配置联动", "Choose a device to set up lighting") : L("等待所选键盘连接", "Waiting for the selected keyboard"), detail: model.isDirectKeyboard ? L("退出 G HUB，按 Shift 唤醒 G913 后重新查找。", "Quit G HUB, wake the G913 with Shift and scan again.") : L("请连接兼容键盘并打开 G HUB。", "Connect a supported keyboard and open G HUB."), symbol: "keyboard")
                    HStack {
                        Button(L("选择设备", "Choose a device")) { model.route = .devices }.buttonStyle(.borderedProminent)
                        Button(L("浏览灯效", "Browse effects")) { model.route = .studio }.buttonStyle(.bordered)
                    }.frame(maxWidth: .infinity)
                }
                DisclosureGroup(L("状态与灯光对应", "Lighting by status")) {
                    VStack(alignment: .leading, spacing: 0) {
                        let entries = rules
                        ForEach(entries.indices, id: \.self) { index in
                            let (trigger, zone, effect) = entries[index]
                            HStack(spacing: 14) {
                                Text(trigger).font(.callout.weight(.medium)).frame(width: 130, alignment: .leading)
                                Image(systemName: "arrow.right").font(.caption).foregroundStyle(.tertiary)
                                Text(zone).font(.callout).frame(width: 120, alignment: .leading)
                                Text(effect).font(.callout).foregroundStyle(.secondary)
                                Spacer(minLength: 0)
                            }.padding(.vertical, 13)
                            if index != entries.indices.last { Divider() }
                        }
                    }.padding(.top, 8)
                }.padding(20).background(workbenchSurface, in: RoundedRectangle(cornerRadius: 12))
            }.padding(28)
        }
    }
}

func workbenchDate(_ timestamp: Double, includeYear: Bool = false) -> String {
    guard timestamp.isFinite, timestamp > 0 else { return L("尚未更新", "No updates yet") }
    let date = Date(timeIntervalSince1970: timestamp)
    if includeYear { return date.formatted(.dateTime.locale(PulseL10n.locale).year().month().day().hour().minute()) }
    if Calendar.current.isDateInToday(date) { return L("今天 ", "Today ") + date.formatted(.dateTime.locale(PulseL10n.locale).hour().minute()) }
    return date.formatted(.dateTime.locale(PulseL10n.locale).month().day().hour().minute())
}
