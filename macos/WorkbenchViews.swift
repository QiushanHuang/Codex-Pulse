import SwiftUI
import AppKit

private let workbenchSurface = Color(nsColor: .controlBackgroundColor).opacity(0.72)

struct WorkbenchShell: View {
    @ObservedObject var model: PulseModel
    @State private var taskBrowser = WorkbenchTaskBrowser()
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
            WorkbenchOverview(model: model)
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
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(alignment: .top) {
                WorkbenchHeader(title: "设备", info: "一次联动一台键盘。可发现不代表可控制，仅已验证型号、连接方式和布局可启用联动。")
                if !inventory.devices.isEmpty {
                    scanButton.buttonStyle(.bordered).controlSize(.large)
                }
            }
            if !model.running {
                HStack {
                    Label("监控暂停，无法查找设备。", systemImage: "pause.circle").foregroundStyle(.secondary)
                    Spacer()
                    Button("启动监控") { model.start() }
                }.workbenchCard(inset: 14)
            } else if inventory.isStale() && !inventory.devices.isEmpty {
                WorkbenchNotice(message: "设备列表尚未刷新。请查找设备，连接与接管状态以新发现结果为准。", symbol: "clock")
            } else if inventory.status != "ready" && inventory.at > 0 {
                WorkbenchNotice(message: inventory.message, symbol: "exclamationmark.triangle")
            }
            if let selected = model.selectedDeviceKey, !inventory.devices.contains(where: { $0.key == selected }) {
                WorkbenchNotice(message: "所选设备暂不可用，已保留选择。重新连接后可恢复；不会自动切换到另一台键盘。", symbol: "keyboard")
            }
            if let message = model.deviceScanNotice {
                Text(message).font(.callout).foregroundStyle(.secondary).accessibilityLabel("查找设备，" + message)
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
    }
    private var scanButton: some View {
        Button { model.rescanDevices() } label: {
            Label(model.deviceScanAt == nil ? "查找设备" : "正在查找…", systemImage: "arrow.clockwise")
        }.disabled(!model.running || model.deviceScanAt != nil)
    }

    private var noDevices: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 0)
            VStack(spacing: 15) {
                KeyboardIllustration().frame(maxWidth: 386).padding(.bottom, 8)
                Text("还没有发现键盘").font(.title2.weight(.semibold))
                Text("连接兼容键盘并打开 Logitech G HUB。")
                    .foregroundStyle(.secondary).multilineTextAlignment(.center)
                HStack(spacing: 10) {
                    scanButton.buttonStyle(.borderedProminent)
                    Button("离线设计灯效") { model.route = .studio }.buttonStyle(.bordered)
                }.controlSize(.large)
            }.frame(maxWidth: .infinity).padding(.vertical, 28)
                .workbenchCard(accent: model.desktopPreferences.style.accent)
                .frame(maxWidth: 610)
            Spacer(minLength: 12)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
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
                    Text("\(device.connection) · \(device.provider.uppercased())").foregroundStyle(.secondary)
                }
                HStack(spacing: 12) {
                    Label(device.supportLabel, systemImage: device.isVerified ? "checkmark.seal.fill" : "info.circle")
                        .foregroundStyle(device.isVerified ? model.desktopPreferences.style.accent : Color.secondary)
                    if model.running && !inventory.isStale() { Text(["ACTIVE": "设备在线", "INACTIVE": "设备离线", "UNKNOWN": "连接待确认"][device.state] ?? "连接待确认").foregroundStyle(.secondary) }
                }.font(.callout)
                if device.isVerified && device.layoutId != nil {
                    KeyboardIllustration().frame(maxWidth: 420).padding(.vertical, 10)
                }
                Text(device.reason).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if device.isVerified, !device.capabilities.isEmpty {
                    Divider()
                    Text("适配能力").font(.headline)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), alignment: .leading)], alignment: .leading, spacing: 12) {
                        ForEach(device.capabilities, id: \.self) { capability in
                            Label(capabilityLabel(capability), systemImage: "checkmark.circle").font(.callout).foregroundStyle(model.desktopPreferences.style.accent)
                        }
                    }
                }
                Divider()
                if model.selectedDeviceKey == device.key {
                    Label("已选择此设备", systemImage: "checkmark.circle.fill").foregroundStyle(model.desktopPreferences.style.accent)
                    Text(!model.running || inventory.isStale() ? "等待刷新设备状态" : (model.snapshot.keyboard.status == "error" || (model.lighting && model.snapshot.keyboard.status == "stale")) ? model.snapshot.keyboard.message : inventory.activeKey == device.key ? model.snapshot.keyboard.message : "选择已保存 · \(model.lighting ? "等待联动接管" : "灯光尚未开启")")
                        .font(.callout).foregroundStyle(.secondary)
                    HStack {
                        Button("配置联动") { model.route = .rules }.buttonStyle(.borderedProminent)
                        Button("灯效工作室") { model.route = .studio }.buttonStyle(.bordered)
                    }.controlSize(.large)
                } else {
                    Button("选择此设备") { model.selectDevice(device) }.buttonStyle(.borderedProminent).controlSize(.large)
                        .disabled(!model.running || !device.selectable || !device.isVerified || inventory.isStale() || inventory.status != "ready")
                    Text("切换时先释放当前设备，再尝试接管所选设备。")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private func capabilityLabel(_ value: String) -> String {
        ["quota": "额度显示", "quotaBar": "额度显示", "quota-keys": "额度功能键", "logo": "Logo 提醒", "keypad": "任务状态区域", "numpad": "数字小键盘", "gkeys": "G 键灯光", "g-keys": "G 键灯光", "per-key-rgb": "逐键灯光", "perKeyRGB": "逐键灯光", "ambient": "非功能区灯效", "reactive": "输入响应", "temporary-viewer": "临时接管与恢复", "idle-policy": "空闲省电"][value] ?? value
    }
}

private struct WorkbenchDeviceContext: View {
    @ObservedObject var model: PulseModel
    private var status: String {
        if (model.snapshot.keyboard.status == "error" || (model.lighting && model.snapshot.keyboard.status == "stale")) {return model.snapshot.keyboard.message}
        guard model.deviceReady else { return "可浏览设计 · 等待可用设备" }
        guard model.lighting else { return model.deviceInventory.activeKey != nil ? "正在停止联动 · 等待归还设备":"联动未开启" }
        guard let selected = model.selectedDeviceKey, model.deviceInventory.activeKey == selected else { return "联动已开启 · 等待接管" }
        return model.snapshot.keyboard.message
    }
    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "keyboard").foregroundStyle(model.desktopPreferences.style.accent)
            Text(model.selectedDevice?.name ?? (model.selectedDeviceKey != nil ? "所选设备暂不可用" : "尚未选择设备")).font(.callout.weight(.medium))
            Text(status)
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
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
                if model.selectedDevice?.isVerified == true, model.selectedDevice?.layoutId != nil {
                    LightingPanel(model: model).padding(20).background(workbenchSurface, in: RoundedRectangle(cornerRadius: 12))
                    DisclosureGroup("亮度与省电", isExpanded: $showBrightness) {
                        LightSettingsSheet(model: model, embedded: true).padding(.top, 18)
                    }.padding(20).background(workbenchSurface, in: RoundedRectangle(cornerRadius: 12))
                } else {
                    WorkbenchEmptyState(title: "选择设备后配置联动", detail: "选择已验证的键盘开始配置。", symbol: "keyboard")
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
