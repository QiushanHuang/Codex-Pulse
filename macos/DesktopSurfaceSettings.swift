import AppKit
import SwiftUI

extension PulseModel {
    func precisionBinding(for surface: QuotaSurface) -> Binding<QuotaPrecision> {
        Binding(get: { self.desktopPreferences.precision(for: surface) },
                set: { self.saveDesktopSettings([surface.rawValue: $0.rawValue]) })
    }
}

struct QuotaPrecisionPicker: View {
    @ObservedObject var model: PulseModel
    let surface: QuotaSurface
    var label: String? = nil
    var body: some View {
        let heading = label ?? surface.title
        HStack(spacing: 12) {
            Text(heading).lineLimit(1).minimumScaleFactor(0.85).frame(width: PulseL10n.english ? 108 : 85, alignment: .leading)
            Picker(heading, selection: model.precisionBinding(for: surface)) {
                ForEach(QuotaPrecision.allCases) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented).labelsHidden().accessibilityLabel(L(surface.title + "的额度小数位", surface.title + " quota decimals"))
                .frame(maxWidth: .infinity)
            let example = model.desktopPreferences.precision(for: surface).percent(74.26)
            Text(example).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                .frame(width: 62, alignment: .trailing).accessibilityLabel(L("示例 ", "Example ") + example)
        }.help(L("以 74.26% 为例。自动模式最多显示两位小数，整数不补零。", "The preview uses 74.26%. Auto shows up to two decimal places and omits trailing zeros."))
    }
}

enum DesktopSettingsTab: String, CaseIterable, Identifiable {
    case sticky = "便签", sidebar = "侧边栏", material = "材质与圆环", position = "位置与显示器"
    var id: Self { self }
    var title: String {
        switch self {
        case .sticky: return L("便签", "Sticky")
        case .sidebar: return L("侧边栏", "Sidebar")
        case .material: return L("材质与圆环", "Material & Ring")
        case .position: return L("位置与显示器", "Position & Display")
        }
    }
}

struct DesktopSurfaceSettings:View {
    @ObservedObject var model:PulseModel
    @Environment(\.openWindow) private var openWindow
    @State private var detailWidth=376.0
    @State private var detailHeight=570.0
    @State private var confirmingAppearanceReset=false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private var preferences:DesktopPreferences {model.desktopPreferences}
    private var placementDisplayID:String {
        let ids=NSScreen.screens.map{SidebarController.screenID($0)}
        if ids.contains(preferences.placementScreenID) {return preferences.placementScreenID}
        if ids.contains(preferences.sidebarScreenID) {return preferences.sidebarScreenID}
        return NSScreen.main.map{SidebarController.screenID($0)} ?? ids.first ?? ""
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker(L("桌面选项", "Desktop options"), selection: $model.desktopTab) {
                ForEach(DesktopSettingsTab.allCases) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented).labelsHidden().accessibilityLabel(L("桌面选项", "Desktop options"))
            if model.desktopTab == .material { LookPreview(preferences: preferences) }
            VStack(alignment: .leading, spacing: 17) {
                switch model.desktopTab {
                case .sticky: sticky
                case .sidebar: sidebar
                case .material: material
                case .position: placement
                }
            }.workbenchCard(inset: 18)
        }
        .onChange(of: model.desktopTab) { _, _ in model.flushDesktopSettings() }
        .onDisappear { model.flushDesktopSettings() }
        .onAppear {syncDetailSize()}
        .onChange(of:preferences.sidebarDetailWidth) {_,_ in syncDetailSize()}
        .onChange(of:preferences.sidebarDetailHeight) {_,_ in syncDetailSize()}
        .confirmationDialog(L("恢复默认材质？", "Reset desktop materials?"),isPresented:$confirmingAppearanceReset) {
            Button(L("恢复默认材质", "Reset materials"),role:.destructive) {
                var values=GlassPreset.crystal.configuration;values["outerRingColor"]=NSNull();values["innerRingColor"]=NSNull()
                values["miniRingLowWarning"]=true
                values["glassBackgroundTone"]=GlassBackgroundTone.system.rawValue
                values["sidebarStyle"]="glass"
                model.applyLook(values)
            }
            Button(L("取消", "Cancel"),role:.cancel) {}
        } message: {Text(L("便签与侧边栏将恢复清透玻璃和默认环色，保留工作台配色与布局。", "Restore clear glass and default ring colors for the sticky and sidebar. Workbench colors and layout will stay as they are."))}
    }
    private func syncDetailSize() {
        detailWidth=preferences.sidebarDetailWidth ?? 376
        detailHeight=preferences.sidebarDetailHeight ?? Double(preferences.sidebarContent.preferredHeight(
            quotaCount:model.snapshot.windows.count, taskCount:model.snapshot.tasks.count,
            antigravityGroups:preferences.antigravityEnabled ? max(2,model.snapshot.antigravity?.groups.count ?? 0):0))
    }


    @ViewBuilder private var sticky: some View {
        HStack {
            Text(L("便签", "Sticky card")).font(.headline)
            Spacer()
            Button(L("打开便签", "Open Sticky Card")){model.presentWindow("sticky",using:{openWindow(id:$0)})}.buttonStyle(.borderedProminent)
        }
        StickyExample(preferences: preferences)
        QuotaPrecisionPicker(model: model, surface: .sticky, label: L("额度小数位", "Quota decimals"))
        Picker(L("便签形态", "Style"),selection:Binding(get:{preferences.stickySize},set:{model.setStickySize($0)})) {
            ForEach(StickySize.allCases) {Text($0.title).tag($0)}
        }.pickerStyle(.segmented)
        Text("\(Int(preferences.stickyContentSize.width)) × \(Int(preferences.stickyContentSize.height)) · \(preferences.stickySize.detail)")
            .font(.caption).foregroundStyle(.secondary)
        if preferences.stickySize == .mini {
            HStack {
                Text(L("圆环直径", "Ring diameter")).font(.callout)
                Slider(value:Binding(get:{preferences.miniDiameter},set:{model.previewDesktopSettings(["miniDiameter":MiniRingSizing.normalized($0)])}),in:MiniRingSizing.range,step:1,onEditingChanged:finish).accessibilityLabel(L("圆环直径", "Ring diameter"))
                Text("\(Int(preferences.miniDiameter))").monospacedDigit().frame(width:30,alignment:.trailing)
                Button(L("重置", "Reset")){model.setMiniDiameter(96)}
            }
        }
        if preferences.stickySize == .mini {
            Picker(L("单击圆环临时展开", "On ring click"),selection:Binding(get:{preferences.miniClickAction},set:{model.setMiniClickAction($0)})) {
                ForEach(MiniRingClickAction.allCases) {Text($0.title).tag($0)}
            }.pickerStyle(.segmented)
                .help(L("再次单击、点击外部、拖动圆环或按 Esc 收起浮层。", "Click again, click outside, drag the ring or press Esc to close the panel."))
        }
        Toggle(L("便签置顶", "Keep sticky on top"),isOn:Binding(get:{model.stickyPinned},set:{model.setStickyPinned($0)}))
        Divider()
        Button(L("调整便签位置…", "Position sticky…")) { model.desktopTab = .position }
    }

    @ViewBuilder private var sidebar: some View {
        HStack {
            Toggle(L("启用屏幕侧边栏", "Show screen sidebar"),isOn:Binding(get:{preferences.sidebarEnabled},set:{model.saveDesktopSettings(["sidebarEnabled":$0])}))
                .font(.headline)
            PulseInfo(title:L("屏幕侧边栏", "Screen sidebar"),message:L("单击打开用量面板。鼠标停在屏幕边缘可展开用量条，移到某项查看对应额度。拖入屏幕会变成迷你圆环，拖回边缘可重新停靠。按 Esc 收起单击面板。快捷键 ⌘⇧B。", "Hover over the screen edge to reveal the sidebar, then hover over a source for details. Click to open the panel and press Esc to close it. Drag onto the desktop to detach the mini ring, or back to an edge to dock. Toggle with ⌘⇧B."))
        }
        QuotaPrecisionPicker(model: model, surface: .sidebar, label: L("额度小数位", "Quota decimals"))
        VStack(alignment:.leading,spacing:16) {
            Picker(L("单击展开", "On click"),selection:Binding(get:{preferences.sidebarLayout},set:{model.saveDesktopSettings([SidebarLayout.clickPreferenceKey:$0.rawValue])})) {
                ForEach(SidebarLayout.allCases) {Text($0.title).tag($0)}
            }.pickerStyle(.segmented).controlSize(PulseL10n.english ? .small : .regular)
            Picker(L("收起时额度指示", "Edge indicator"),selection:Binding(get:{preferences.sidebarHandleStyle},set:{model.saveDesktopSettings(["sidebarHandleStyle":$0.rawValue])})) {
                ForEach(SidebarHandleStyle.allCases) {Text($0.title).tag($0)}
            }.pickerStyle(.segmented)
            HStack {
                ColorPicker(L("指示灯颜色", "Indicator color"),selection:Binding(get:{RingPalette.color(preferences.sidebarHandleColor,fallback:preferences.style.accent)},set:{model.previewDesktopSettings(["sidebarHandleColor":RingPalette.hex($0)])}),supportsOpacity:false)
                Button(L("跟随主色", "Use accent")) { model.saveDesktopSettings(["sidebarHandleColor": NSNull()]) }
                    .disabled(preferences.sidebarHandleColor == nil)
            }
            if preferences.sidebarHandleStyle != .bar {
                Text(L("每段代表 25%，由下往上依次点亮。", "Each segment shows 25% of your quota, filling from the bottom up.")).font(.caption).foregroundStyle(.secondary)
            }
            Picker(L("停靠位置", "Dock side"),selection:Binding(get:{preferences.sidebarSide},set:{model.saveDesktopSettings(["sidebarSide":$0.rawValue])})) {
                ForEach(SidebarSide.allCases) {Text($0.title).tag($0)}
            }.pickerStyle(.segmented)
            Toggle(L("跟随系统主屏幕", "Follow the main display"),isOn:Binding(get:{preferences.sidebarFollowPrimary},set:{model.saveDesktopSettings(["sidebarFollowPrimary":$0])}))
                .help(L("系统主屏幕变化时，侧边栏和展开面板一起移动。拖到其他显示器停靠会切换为固定显示器。", "The sidebar and panel follow your main display. Docking on another screen pins them to that display."))
            Picker(L("固定显示器", "Pin to display"),selection:Binding(get:{preferences.sidebarScreenID},set:{model.saveDesktopSettings(["sidebarScreenID":$0])})) {
                Text(L("当前显示器", "Current display")).tag("")
                ForEach(NSScreen.screens,id:\.self) {screen in
                    Text(screen.localizedName).tag(SidebarController.screenID(screen))
                }
                if !preferences.sidebarScreenID.isEmpty,!NSScreen.screens.contains(where:{SidebarController.screenID($0)==preferences.sidebarScreenID}) {
                    Text(L("已断开的显示器（暂用当前屏幕）", "Display disconnected (using current screen)")).tag(preferences.sidebarScreenID)
                }
            }.disabled(preferences.sidebarFollowPrimary)
            Picker(L("显示方式", "Visibility"),selection:Binding(get:{preferences.sidebarAutoHide},set:{model.saveDesktopSettings(["sidebarAutoHide":$0])})) {
                Text(L("自动隐藏", "Auto-hide")).tag(true)
                Text(L("始终显示用量条", "Always show sidebar")).tag(false)
            }.pickerStyle(.segmented)
            VStack(alignment:.leading,spacing:8) {
                Text(L("垂直位置", "Vertical position")).font(.callout)
                HStack {
                    Text(L("下", "Bottom")).font(.caption).foregroundStyle(.secondary)
                    Slider(value: Binding(get: { preferences.sidebarPosition },
                        set: { model.previewDesktopSettings(["sidebarPosition": $0]) }),
                        in: 0...1, onEditingChanged: finish).accessibilityLabel(L("侧边栏垂直位置", "Sidebar vertical position"))
                    Text(L("上", "Top")).font(.caption).foregroundStyle(.secondary)
                    Button(L("居中", "Center")){model.saveDesktopSettings(["sidebarPosition":0.5])}
                }
            }
            if preferences.sidebarLayout == .detail {
                Divider()
                HStack {
                    Text(L("展开面板尺寸", "Expanded panel size")).font(.headline)
                    PulseInfo(title:L("面板尺寸", "Panel size"),message:L("也可拖动面板边缘或边角调整。宽 300–960 点，高 200–1200 点；实际大小不超过所在显示器。", "Drag an edge or corner to resize. Width ranges from 300 to 960 pt and height from 200 to 1,200 pt, within the available screen area."))
                }
                HStack(spacing:PulseL10n.english ? 7 : 10) {
                    Text(L("宽", "Width"))
                    TextField(L("面板宽度", "Panel width"),value:$detailWidth,format:.number.precision(.fractionLength(0))).textFieldStyle(.roundedBorder).accessibilityLabel(L("面板宽度", "Panel width")).frame(width:72)
                    Text(L("高", "Height"))
                    TextField(L("面板高度", "Panel height"),value:$detailHeight,format:.number.precision(.fractionLength(0))).textFieldStyle(.roundedBorder).accessibilityLabel(L("面板高度", "Panel height")).frame(width:72)
                    Text(L("点", "pt")).foregroundStyle(.secondary)
                    Spacer(minLength:0)
                    Button(L("应用尺寸", "Apply size")) {
                        model.saveDesktopSettings(["sidebarDetailWidth":SidebarDetailSizing.normalized(detailWidth,in:SidebarDetailSizing.widthRange) ?? 376,"sidebarDetailHeight":SidebarDetailSizing.normalized(detailHeight,in:SidebarDetailSizing.heightRange) ?? 570])
                    }
                    Button(L("恢复自适应", "Auto size")) {model.saveDesktopSettings(["sidebarDetailWidth":NSNull(),"sidebarDetailHeight":NSNull()])}
                }
                Divider()
                Text(L("单击面板内容", "Panel content")).font(.headline)
                ForEach(SidebarSection.allCases) {section in
                    Toggle(section.title,isOn:Binding(get:{preferences.sidebarContent.sections.contains(section)},set:{model.saveDesktopSettings([section.key:$0])}))
                        .disabled(section.requiresQuota && !preferences.sidebarContent.shows(.quota))
                }
                Stepper(L("最多显示 \(preferences.sidebarContent.taskLimit) 个任务", "Task limit · \(preferences.sidebarContent.taskLimit)"),value:Binding(get:{preferences.sidebarContent.taskLimit},set:{model.saveDesktopSettings(["sidebarTaskLimit":$0])}),in:1...8)
                    .disabled(!preferences.sidebarContent.shows(.tasks))
            } else {
                Toggle(L("悬停显示重置时间", "Show reset time on hover"),isOn:Binding(
                    get:{preferences.sidebarContent.sections.contains(.reset)},
                    set:{model.saveDesktopSettings([SidebarSection.reset.key:$0])}))
            }
            HStack {
                Spacer()
                Button(L("切换详情面板", "Toggle details")){model.sidebar?.toggleDetails()}.disabled(!preferences.sidebarEnabled)
            }
        }.padding(.top,12)
        if !preferences.sidebarEnabled {
            Label(L("使用 ⌘⇧B 可随时开关侧边栏。", "Press ⌘⇧B to toggle the sidebar."), systemImage: "keyboard").font(.callout).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var material: some View {
        Picker(L("桌面材质", "Desktop material"),selection:Binding(get:{preferences.sidebarStyle},set:{model.saveDesktopSettings(["sidebarStyle":$0.rawValue])})) {
            ForEach(SidebarStyle.allCases) {Text($0.title).tag($0)}
        }.pickerStyle(.segmented)
            .help(L("侧边入口、弹出面板与便签共用此材质。", "The sidebar, panels and sticky share this material."))
        Picker(L("外观预设", "Preset"),selection:Binding(get:{preferences.glassPreset},set:{model.saveDesktopSettings($0.configuration)})) {
            ForEach(GlassPreset.allCases) {Text($0.title).tag($0)}
        }.pickerStyle(.segmented).controlSize(PulseL10n.english ? .small : .regular)
        Picker(L("玻璃质感", "Glass finish"),selection:Binding(get:{preferences.glassMaterial},set:{model.saveDesktopSettings(["glassMaterial":$0.rawValue,"glassPreset":"custom"])})) {
            ForEach(GlassMaterial.allCases) {Text($0.title).tag($0)}
        }.pickerStyle(.segmented).disabled(reduceTransparency || preferences.sidebarStyle == .solid)
        Picker(L("玻璃底色", "Glass tone"),selection:Binding(get:{preferences.glassBackgroundTone},set:{
            model.saveDesktopSettings(["glassBackgroundTone":$0.rawValue])
        })) {
            ForEach(GlassBackgroundTone.allCases) {Text($0.title).tag($0)}
        }.pickerStyle(.segmented).disabled(reduceTransparency || preferences.sidebarStyle == .solid)
        HStack {
            Text(L("玻璃透明度", "Transparency"))
            Slider(value:Binding(get:{preferences.glassTransparency},set:{model.previewDesktopSettings(["glassTransparency":$0,"glassPreset":"custom"])}),in:0...1,step:0.05,onEditingChanged:finish)
                .accessibilityLabel(L("玻璃透明度", "Transparency"))
            Text("\(Int((preferences.glassTransparency*100).rounded()))%").monospacedDigit().frame(width:44,alignment:.trailing)
        }.disabled(reduceTransparency || preferences.sidebarStyle == .solid)
            .help(L("调整玻璃的透底强度。清透材质保留基础染色，让文字在亮背景上可读。", "Adjust how much of the background shows through. Clear glass keeps a light tint for readability."))
        if reduceTransparency {
            Text(L("系统已开启减少透明度，当前使用实色背景。", "Reduce Transparency is on. Backgrounds are solid.")).font(.caption).foregroundStyle(.secondary)
        }
        HStack(spacing:24) {
            ColorPicker(L("外环 · 套餐", "Outer ring · Quota"),selection:Binding(get:{RingPalette.color(preferences.outerRingColor,fallback:preferences.style.accent)},set:{model.previewDesktopSettings(["outerRingColor":RingPalette.hex($0),"glassPreset":"custom"])}),supportsOpacity:false)
            ColorPicker(L("内环", "Inner ring"),selection:Binding(get:{RingPalette.color(preferences.innerRingColor,fallback:preferences.style.companion)},set:{model.previewDesktopSettings(["innerRingColor":RingPalette.hex($0),"glassPreset":"custom"])}),supportsOpacity:false)
            Button(L("恢复环色", "Reset ring colors")) {model.saveDesktopSettings(["outerRingColor": NSNull(), "innerRingColor": NSNull(), "glassPreset":"custom"])}
        }
        Divider()
        HStack {
            Text(L("圆环中心", "Ring center")).font(.headline)
            PulseInfo(title:L("圆环中心", "Ring center"),message:L("此选项用于便签。侧边栏的双环分别表示每周与 5 小时额度。", "This controls the sticky ring. The sidebar rings show weekly and five-hour quota."))
        }
        Picker(L("环内显示", "Ring content"),selection:Binding(get:{preferences.ringCenter},set:{model.saveDesktopSettings(["ringCenter":$0.rawValue])})) {
            ForEach(RingCenterContent.allCases) {Text($0.title).tag($0)}
        }.pickerStyle(.segmented)
        QuotaPrecisionPicker(model: model, surface: .sticky, label: L("额度小数位", "Quota decimals"))
        Toggle(L("迷你圆环低额度时标红", "Show low quota in red on the mini ring"),isOn:Binding(get:{preferences.miniRingLowWarning},
            set:{model.saveDesktopSettings(["miniRingLowWarning":$0,"glassPreset":"custom"])}))
        HStack {
            Button(L("工作台配色与动效…", "Workbench colors and motion…")) {model.appearanceTab = .colors;model.settingsCategory = .appearance}
            Spacer()
            if model.previousLook != nil { Button(L("撤销套用", "Undo")) { model.undoLook() } }
            Button(L("恢复默认材质…", "Reset materials…")) {confirmingAppearanceReset=true}
        }
    }

    @ViewBuilder private var placement: some View {
        Picker(L("目标显示器", "Display"),selection:Binding(get:{placementDisplayID},set:{model.saveDesktopSettings(["placementScreenID":$0])})) {
            ForEach(NSScreen.screens,id:\.self) {screen in Text(screen.localizedName).tag(SidebarController.screenID(screen))}
        }
        Picker(L("位置预设", "Placement"),selection:Binding(get:{preferences.positionPreset},set:{model.sidebar?.place($0,on:placementDisplayID)})) {
            ForEach(DesktopPositionPreset.allCases) {Text($0.title).tag($0)}
        }
        HStack {
            Text(L("横向", "X")).frame(width:32,alignment:.leading)
            Slider(value:Binding(get:{preferences.stickyPositionX},set:{model.previewDesktopSettings(["stickyPositionX":$0,"positionPreset":"custom"])}),in:0...1,step:0.01,onEditingChanged:finish).accessibilityLabel(L("自定义便签横向位置", "Horizontal sticky position"))
            Text("\(Int((preferences.stickyPositionX*100).rounded()))%").monospacedDigit().frame(width:44)
        }
        HStack {
            Text(L("纵向", "Y")).frame(width:32,alignment:.leading)
            Slider(value:Binding(get:{preferences.stickyPositionY},set:{model.previewDesktopSettings(["stickyPositionY":$0,"positionPreset":"custom"])}),in:0...1,step:0.01,onEditingChanged:finish).accessibilityLabel(L("自定义便签纵向位置", "Vertical sticky position"))
            Text("\(Int((preferences.stickyPositionY*100).rounded()))%").monospacedDigit().frame(width:44)
        }
        HStack {
            PulseInfo(title:L("自定义位置", "Custom position"),message:L("位置预设立即应用；自定义坐标需点击应用。横向从左到右，纵向从下到上，自动避免越界。", "Presets apply immediately. For a custom position, choose Apply Position. X increases to the right and Y increases upward. The sticky stays on screen."))
            Spacer()
            Button(L("应用便签位置", "Apply Position")) {model.sidebar?.placeCustomSticky(on:placementDisplayID,x:preferences.stickyPositionX,y:preferences.stickyPositionY)}
        }
    }

    private func finish(_ editing: Bool) {
        if !editing { model.flushDesktopSettings() }
    }
}

/// A local example keeps account information out of the appearance picker.
private struct StickyExample: View {
    let preferences: DesktopPreferences
    @Environment(\.colorScheme) private var scheme

    private var example: PulseSnapshot {
        let now = Date().timeIntervalSince1970
        var sample = PulseSnapshot.empty
        sample.generatedAt = now
        sample.quotaAt = now
        sample.quotaError = nil
        sample.credits = PulseCredits(balance: 128.5, unlimited: false)
        sample.resetCredits = 2
        sample.windows = [
            QuotaWindow(id: "short", bucket: "codex", name: "Codex", label: "5 小时", used: 24, remaining: 76,
                        reset: now + 7200, burnRate: 3.1, hoursLeft: 24.5, history: []),
            QuotaWindow(id: "weekly", bucket: "codex", name: "Codex", label: "每周", used: 37.65, remaining: 62.35,
                        reset: now + 86400, burnRate: 2.1, hoursLeft: 29.5,
                        history: [72.0, 71, 68, 68, 66, 62.35].enumerated().map {
                            QuotaPoint(at: now - Double(5 - $0.offset) * 600, remaining: $0.element)
                        })
        ]
        sample.tasks = [PulseTask(id: "preview", title: L("整理工作记录", "Organize work notes"), status: "active", at: now, tokensUsed: 42_800),
                        PulseTask(id: "preview-2", title: L("检查窗口布局", "Check window layout"), status: "completed", at: now, tokensUsed: 125_000)]
        return sample
    }

    var body: some View {
        let size = preferences.stickyContentSize
        let scale = min(1, 250 / size.height)
        let mode = preferences.stickySize
        ZStack {
            LookBackdrop(style: preferences.style)
            StickyCardContent(snapshot: example, size: mode, miniDiameter: preferences.miniDiameter)
                .frame(width: size.width, height: size.height)
                .desktopAppearance(preferences, quota: .sticky)
                .environment(\.colorScheme, preferences.prefersDarkGlass ? .dark : scheme)
                .scaleEffect(scale)
                .frame(width: size.width * scale, height: size.height * scale)
                .allowsHitTesting(false).accessibilityHidden(true)
        }.frame(maxWidth: .infinity).frame(height: max(126, size.height * scale + 32))
            .overlay(alignment: .topLeading) {
                Text(L("示例", "Example")).font(.caption).foregroundStyle(.secondary).padding(12)
            }.accessibilityElement().accessibilityLabel(L(mode.title + "便签预览", mode.menuTitle + " preview"))
    }
}
