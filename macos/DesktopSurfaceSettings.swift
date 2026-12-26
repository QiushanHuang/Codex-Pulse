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
            Text(heading).frame(width: 85, alignment: .leading)
            Picker(heading, selection: model.precisionBinding(for: surface)) {
                ForEach(QuotaPrecision.allCases) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented).labelsHidden().accessibilityLabel(surface.title + "的额度小数位")
                .frame(maxWidth: .infinity)
            let example = model.desktopPreferences.precision(for: surface).percent(74.26)
            Text(example).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                .frame(width: 62, alignment: .trailing).accessibilityLabel("示例 " + example)
        }.help("以 74.26% 为例。自动模式最多显示两位小数，整数不补零。")
    }
}

enum DesktopSettingsTab: String, CaseIterable, Identifiable {
    case sticky = "便签", sidebar = "侧边栏", material = "材质与圆环", position = "位置与显示器"
    var id: Self { self }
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
            Picker("桌面选项", selection: $model.desktopTab) {
                ForEach(DesktopSettingsTab.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).labelsHidden().accessibilityLabel("桌面选项")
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
        .confirmationDialog("恢复默认材质？",isPresented:$confirmingAppearanceReset) {
            Button("恢复默认材质",role:.destructive) {
                var values=GlassPreset.crystal.configuration;values["outerRingColor"]=NSNull();values["innerRingColor"]=NSNull()
                values["miniRingLowWarning"]=true
                values["glassBackgroundTone"]=GlassBackgroundTone.system.rawValue
                values["sidebarStyle"]="glass"
                model.applyLook(values)
            }
            Button("取消",role:.cancel) {}
        } message: {Text("便签与侧边栏将恢复清透玻璃和默认环色，保留工作台配色与布局。")}
    }
    private func syncDetailSize() {
        detailWidth=preferences.sidebarDetailWidth ?? 376
        detailHeight=preferences.sidebarDetailHeight ?? Double(preferences.sidebarContent.preferredHeight(
            quotaCount:model.snapshot.windows.count, taskCount:model.snapshot.tasks.count,
            antigravityGroups:preferences.antigravityEnabled ? max(2,model.snapshot.antigravity?.groups.count ?? 0):0))
    }


    @ViewBuilder private var sticky: some View {
        HStack {
            Text("便签").font(.headline)
            Spacer()
            Button("打开便签"){model.presentWindow("sticky",using:{openWindow(id:$0)})}.buttonStyle(.borderedProminent)
        }
        StickyExample(preferences: preferences)
        QuotaPrecisionPicker(model: model, surface: .sticky, label: "额度小数位")
        Picker("便签形态",selection:Binding(get:{preferences.stickySize},set:{model.setStickySize($0)})) {
            ForEach(StickySize.allCases) {Text($0.title).tag($0)}
        }.pickerStyle(.segmented)
        Text("\(Int(preferences.stickyContentSize.width)) × \(Int(preferences.stickyContentSize.height)) · \(preferences.stickySize.detail)")
            .font(.caption).foregroundStyle(.secondary)
        if preferences.stickySize == .mini {
            HStack {
                Text("圆环直径").font(.callout)
                Slider(value:Binding(get:{preferences.miniDiameter},set:{model.previewDesktopSettings(["miniDiameter":MiniRingSizing.normalized($0)])}),in:MiniRingSizing.range,step:1,onEditingChanged:finish).accessibilityLabel("圆环直径")
                Text("\(Int(preferences.miniDiameter))").monospacedDigit().frame(width:30,alignment:.trailing)
                Button("重置"){model.setMiniDiameter(96)}
            }
        }
        if preferences.stickySize == .mini {
            Picker("单击圆环临时展开",selection:Binding(get:{preferences.miniClickAction},set:{model.setMiniClickAction($0)})) {
                ForEach(MiniRingClickAction.allCases) {Text($0.title).tag($0)}
            }.pickerStyle(.segmented)
                .help("再次单击、点击外部、拖动圆环或按 Esc 收起浮层。")
        }
        Toggle("便签置顶",isOn:Binding(get:{model.stickyPinned},set:{model.setStickyPinned($0)}))
        Divider()
        Button("调整便签位置…") { model.desktopTab = .position }
    }

    @ViewBuilder private var sidebar: some View {
        HStack {
            Toggle("启用屏幕侧边栏",isOn:Binding(get:{preferences.sidebarEnabled},set:{model.saveDesktopSettings(["sidebarEnabled":$0])}))
                .font(.headline)
            PulseInfo(title:"屏幕侧边栏",message:"单击打开用量面板。鼠标停在屏幕边缘可展开用量条，移到某项查看对应额度。拖入屏幕会变成迷你圆环，拖回边缘可重新停靠。按 Esc 收起单击面板。快捷键 ⌘⇧B。")
        }
        QuotaPrecisionPicker(model: model, surface: .sidebar, label: "额度小数位")
        VStack(alignment:.leading,spacing:16) {
            Picker("单击展开",selection:Binding(get:{preferences.sidebarLayout},set:{model.saveDesktopSettings([SidebarLayout.clickPreferenceKey:$0.rawValue])})) {
                ForEach(SidebarLayout.allCases) {Text($0.title).tag($0)}
            }.pickerStyle(.segmented)
            Picker("收起时额度指示",selection:Binding(get:{preferences.sidebarHandleStyle},set:{model.saveDesktopSettings(["sidebarHandleStyle":$0.rawValue])})) {
                ForEach(SidebarHandleStyle.allCases) {Text($0.title).tag($0)}
            }.pickerStyle(.segmented)
            HStack {
                ColorPicker("指示灯颜色",selection:Binding(get:{RingPalette.color(preferences.sidebarHandleColor,fallback:preferences.style.accent)},set:{model.previewDesktopSettings(["sidebarHandleColor":RingPalette.hex($0)])}),supportsOpacity:false)
                Button("跟随主色") { model.saveDesktopSettings(["sidebarHandleColor": NSNull()]) }
                    .disabled(preferences.sidebarHandleColor == nil)
            }
            if preferences.sidebarHandleStyle != .bar {
                Text("每段代表 25%，由下往上依次点亮。").font(.caption).foregroundStyle(.secondary)
            }
            Picker("停靠位置",selection:Binding(get:{preferences.sidebarSide},set:{model.saveDesktopSettings(["sidebarSide":$0.rawValue])})) {
                ForEach(SidebarSide.allCases) {Text($0.title).tag($0)}
            }.pickerStyle(.segmented)
            Toggle("跟随系统主屏幕",isOn:Binding(get:{preferences.sidebarFollowPrimary},set:{model.saveDesktopSettings(["sidebarFollowPrimary":$0])}))
                .help("系统主屏幕变化时，侧边栏和展开面板一起移动。拖到其他显示器停靠会切换为固定显示器。")
            Picker("固定显示器",selection:Binding(get:{preferences.sidebarScreenID},set:{model.saveDesktopSettings(["sidebarScreenID":$0])})) {
                Text("当前显示器").tag("")
                ForEach(NSScreen.screens,id:\.self) {screen in
                    Text(screen.localizedName).tag(SidebarController.screenID(screen))
                }
                if !preferences.sidebarScreenID.isEmpty,!NSScreen.screens.contains(where:{SidebarController.screenID($0)==preferences.sidebarScreenID}) {
                    Text("已断开的显示器（暂用当前屏幕）").tag(preferences.sidebarScreenID)
                }
            }.disabled(preferences.sidebarFollowPrimary)
            Picker("显示方式",selection:Binding(get:{preferences.sidebarAutoHide},set:{model.saveDesktopSettings(["sidebarAutoHide":$0])})) {
                Text("自动隐藏").tag(true)
                Text("始终显示用量条").tag(false)
            }.pickerStyle(.segmented)
            VStack(alignment:.leading,spacing:8) {
                Text("垂直位置").font(.callout)
                HStack {
                    Text("下").font(.caption).foregroundStyle(.secondary)
                    Slider(value: Binding(get: { preferences.sidebarPosition },
                        set: { model.previewDesktopSettings(["sidebarPosition": $0]) }),
                        in: 0...1, onEditingChanged: finish).accessibilityLabel("侧边栏垂直位置")
                    Text("上").font(.caption).foregroundStyle(.secondary)
                    Button("居中"){model.saveDesktopSettings(["sidebarPosition":0.5])}
                }
            }
            if preferences.sidebarLayout == .detail {
                Divider()
                HStack {
                    Text("展开面板尺寸").font(.headline)
                    PulseInfo(title:"面板尺寸",message:"也可拖动面板边缘或边角调整。宽 300–960 点，高 200–1200 点；实际大小不超过所在显示器。")
                }
                HStack(spacing:10) {
                    Text("宽")
                    TextField("面板宽度",value:$detailWidth,format:.number.precision(.fractionLength(0))).textFieldStyle(.roundedBorder).accessibilityLabel("面板宽度").frame(width:72)
                    Text("高")
                    TextField("面板高度",value:$detailHeight,format:.number.precision(.fractionLength(0))).textFieldStyle(.roundedBorder).accessibilityLabel("面板高度").frame(width:72)
                    Text("点").foregroundStyle(.secondary)
                    Spacer(minLength:0)
                    Button("应用尺寸") {
                        model.saveDesktopSettings(["sidebarDetailWidth":SidebarDetailSizing.normalized(detailWidth,in:SidebarDetailSizing.widthRange) ?? 376,"sidebarDetailHeight":SidebarDetailSizing.normalized(detailHeight,in:SidebarDetailSizing.heightRange) ?? 570])
                    }
                    Button("恢复自适应") {model.saveDesktopSettings(["sidebarDetailWidth":NSNull(),"sidebarDetailHeight":NSNull()])}
                }
                Divider()
                Text("单击面板内容").font(.headline)
                ForEach(SidebarSection.allCases) {section in
                    Toggle(section.title,isOn:Binding(get:{preferences.sidebarContent.sections.contains(section)},set:{model.saveDesktopSettings([section.key:$0])}))
                        .disabled(section.requiresQuota && !preferences.sidebarContent.shows(.quota))
                }
                Stepper("最多显示 \(preferences.sidebarContent.taskLimit) 个任务",value:Binding(get:{preferences.sidebarContent.taskLimit},set:{model.saveDesktopSettings(["sidebarTaskLimit":$0])}),in:1...8)
                    .disabled(!preferences.sidebarContent.shows(.tasks))
            } else {
                Toggle("悬停显示重置时间",isOn:Binding(
                    get:{preferences.sidebarContent.sections.contains(.reset)},
                    set:{model.saveDesktopSettings([SidebarSection.reset.key:$0])}))
            }
            HStack {
                Spacer()
                Button("切换详情面板"){model.sidebar?.toggleDetails()}.disabled(!preferences.sidebarEnabled)
            }
        }.padding(.top,12)
        if !preferences.sidebarEnabled {
            Label("使用 ⌘⇧B 可随时开关侧边栏。", systemImage: "keyboard").font(.callout).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var material: some View {
        Picker("桌面材质",selection:Binding(get:{preferences.sidebarStyle},set:{model.saveDesktopSettings(["sidebarStyle":$0.rawValue])})) {
            ForEach(SidebarStyle.allCases) {Text($0.title).tag($0)}
        }.pickerStyle(.segmented)
            .help("侧边入口、弹出面板与便签共用此材质。")
        Picker("外观预设",selection:Binding(get:{preferences.glassPreset},set:{model.saveDesktopSettings($0.configuration)})) {
            ForEach(GlassPreset.allCases) {Text($0.title).tag($0)}
        }.pickerStyle(.segmented)
        Picker("玻璃质感",selection:Binding(get:{preferences.glassMaterial},set:{model.saveDesktopSettings(["glassMaterial":$0.rawValue,"glassPreset":"custom"])})) {
            ForEach(GlassMaterial.allCases) {Text($0.title).tag($0)}
        }.pickerStyle(.segmented).disabled(reduceTransparency || preferences.sidebarStyle == .solid)
        Picker("玻璃底色",selection:Binding(get:{preferences.glassBackgroundTone},set:{
            model.saveDesktopSettings(["glassBackgroundTone":$0.rawValue])
        })) {
            ForEach(GlassBackgroundTone.allCases) {Text($0.title).tag($0)}
        }.pickerStyle(.segmented).disabled(reduceTransparency || preferences.sidebarStyle == .solid)
        HStack {
            Text("玻璃透明度")
            Slider(value:Binding(get:{preferences.glassTransparency},set:{model.previewDesktopSettings(["glassTransparency":$0,"glassPreset":"custom"])}),in:0...1,step:0.05,onEditingChanged:finish)
                .accessibilityLabel("玻璃透明度")
            Text("\(Int((preferences.glassTransparency*100).rounded()))%").monospacedDigit().frame(width:44,alignment:.trailing)
        }.disabled(reduceTransparency || preferences.sidebarStyle == .solid)
            .help("调整玻璃的透底强度。清透材质保留基础染色，让文字在亮背景上可读。")
        if reduceTransparency {
            Text("系统已开启减少透明度，当前使用实色背景。").font(.caption).foregroundStyle(.secondary)
        }
        HStack(spacing:24) {
            ColorPicker("外环 · 套餐",selection:Binding(get:{RingPalette.color(preferences.outerRingColor,fallback:preferences.style.accent)},set:{model.previewDesktopSettings(["outerRingColor":RingPalette.hex($0),"glassPreset":"custom"])}),supportsOpacity:false)
            ColorPicker("内环",selection:Binding(get:{RingPalette.color(preferences.innerRingColor,fallback:preferences.style.companion)},set:{model.previewDesktopSettings(["innerRingColor":RingPalette.hex($0),"glassPreset":"custom"])}),supportsOpacity:false)
            Button("恢复环色") {model.saveDesktopSettings(["outerRingColor": NSNull(), "innerRingColor": NSNull(), "glassPreset":"custom"])}
        }
        Divider()
        HStack {
            Text("圆环中心").font(.headline)
            PulseInfo(title:"圆环中心",message:"此选项用于便签。侧边栏的双环分别表示每周与 5 小时额度。")
        }
        Picker("环内显示",selection:Binding(get:{preferences.ringCenter},set:{model.saveDesktopSettings(["ringCenter":$0.rawValue])})) {
            ForEach(RingCenterContent.allCases) {Text($0.title).tag($0)}
        }.pickerStyle(.segmented)
        QuotaPrecisionPicker(model: model, surface: .sticky, label: "额度小数位")
        Toggle("迷你圆环低额度时标红",isOn:Binding(get:{preferences.miniRingLowWarning},
            set:{model.saveDesktopSettings(["miniRingLowWarning":$0,"glassPreset":"custom"])}))
        HStack {
            Button("工作台配色与动效…") {model.appearanceTab = .colors;model.settingsCategory = .appearance}
            Spacer()
            if model.previousLook != nil { Button("撤销套用") { model.undoLook() } }
            Button("恢复默认材质…") {confirmingAppearanceReset=true}
        }
    }

    @ViewBuilder private var placement: some View {
        Picker("目标显示器",selection:Binding(get:{placementDisplayID},set:{model.saveDesktopSettings(["placementScreenID":$0])})) {
            ForEach(NSScreen.screens,id:\.self) {screen in Text(screen.localizedName).tag(SidebarController.screenID(screen))}
        }
        Picker("位置预设",selection:Binding(get:{preferences.positionPreset},set:{model.sidebar?.place($0,on:placementDisplayID)})) {
            ForEach(DesktopPositionPreset.allCases) {Text($0.title).tag($0)}
        }
        HStack {
            Text("横向").frame(width:32,alignment:.leading)
            Slider(value:Binding(get:{preferences.stickyPositionX},set:{model.previewDesktopSettings(["stickyPositionX":$0,"positionPreset":"custom"])}),in:0...1,step:0.01,onEditingChanged:finish).accessibilityLabel("自定义便签横向位置")
            Text("\(Int((preferences.stickyPositionX*100).rounded()))%").monospacedDigit().frame(width:44)
        }
        HStack {
            Text("纵向").frame(width:32,alignment:.leading)
            Slider(value:Binding(get:{preferences.stickyPositionY},set:{model.previewDesktopSettings(["stickyPositionY":$0,"positionPreset":"custom"])}),in:0...1,step:0.01,onEditingChanged:finish).accessibilityLabel("自定义便签纵向位置")
            Text("\(Int((preferences.stickyPositionY*100).rounded()))%").monospacedDigit().frame(width:44)
        }
        HStack {
            PulseInfo(title:"自定义位置",message:"位置预设立即应用；自定义坐标需点击应用。横向从左到右，纵向从下到上，自动避免越界。")
            Spacer()
            Button("应用便签位置") {model.sidebar?.placeCustomSticky(on:placementDisplayID,x:preferences.stickyPositionX,y:preferences.stickyPositionY)}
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
        sample.tasks = [PulseTask(id: "preview", title: "整理工作记录", status: "active", at: now, tokensUsed: 42_800),
                        PulseTask(id: "preview-2", title: "检查窗口布局", status: "completed", at: now, tokensUsed: 125_000)]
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
                Text("示例").font(.caption).foregroundStyle(.secondary).padding(12)
            }.accessibilityElement().accessibilityLabel(mode.title + "便签预览")
    }
}
