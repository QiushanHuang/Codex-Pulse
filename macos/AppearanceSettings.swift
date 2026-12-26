import SwiftUI

/// All controls change the same preferences as the live surfaces. The example
/// contains no account information and doesn't start a timer or a preview worker.
struct AppearanceSettings: View {
    @ObservedObject var model: PulseModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pulseLowPower) private var lowPower
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private var tab: AppearanceTab { model.appearanceTab }
    @State private var editingName = ""
    @State private var replacing: SavedLook?
    @State private var showingSave = false
    @State private var confirmingReset = false
    @State private var message: String?
    private var preferences: DesktopPreferences { model.desktopPreferences }
    private var theme: PulseStyle { preferences.style }

    enum AppearanceTab: String, CaseIterable {
        case looks = "组合", colors = "配色与材质", layout = "布局"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            LookPreview(preferences: preferences)
            HStack(spacing: 10) {
                Picker("外观选项", selection: $model.appearanceTab) {
                    ForEach(AppearanceTab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.labelsHidden().pickerStyle(.segmented).fixedSize().accessibilityLabel("外观选项")
                Spacer(minLength: 4)
                if model.previousLook != nil {
                    Button("撤销套用") { model.undoLook(); message = nil }
                        .help("恢复套用组合前的配色、材质、布局和便签形态")
                }
                Button("存为组合…") { beginSave() }.disabled(model.savedLooks.count >= SavedLook.limit)
                    .help(model.savedLooks.count < SavedLook.limit ? "保存当前配色、材质与布局" : "已保存 8 个组合。可从列表中选择替换。")
            }
            switch tab {
            case .looks: looks
            case .colors: colors
            case .layout: layout
            }
            HStack {
                if let message { Text(message).font(.callout).foregroundStyle(theme.accent) }
                Spacer()
                Button("恢复默认外观…") { confirmingReset = true }
            }
        }
        .onChange(of: tab) { _, _ in message = nil; model.flushDesktopSettings() }
        .onChange(of: preferences) { _, _ in message = nil }
        .onDisappear { model.flushDesktopSettings() }
        .sheet(isPresented: $showingSave) { saveSheet }
        .confirmationDialog("恢复默认外观与布局？", isPresented: $confirmingReset) {
            Button("恢复默认外观", role: .destructive) {
                model.applyLook(DesktopPreferences().appearanceValues)
                message = nil
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("配色、材质、总览、便签形态和侧边栏样式将恢复默认。已存组合、窗口位置、显示器和提醒设置会保留。")
        }
    }

    private var looks: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 4) {
                Text("精选组合").font(.headline)
                PulseInfo(title: "套用组合", message: "立即切换工作台配色、材质、布局、便签形态与侧边栏样式。窗口位置、置顶、显示器、数据来源和提醒不变。可撤销上一次套用。")
            }
            HStack(spacing: 10) {
                ForEach(PulseRecipe.allCases) { recipe in
                    let value = DesktopPreferences(recipe.settings)
                    let selected = DesktopPreferences(preferences.appearanceValues) == value
                    Button { model.applyLook(recipe.settings); message = nil } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            LayoutSample(style: value.style).frame(height: 64)
                            HStack {
                                Text(recipe.title).font(.callout.weight(.semibold))
                                Spacer(minLength: 1)
                                if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(value.style.accent) }
                            }
                            Text(value.style.layout.title + " · " + value.stickySize.title)
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }.workbenchCard(inset: 11, accent: value.style.accent, selected: selected)
                    }.buttonStyle(WorkbenchRowButtonStyle())
                        .accessibilityLabel("\(recipe.title)，\(value.style.layout.title)，\(value.stickySize.title)便签")
                        .accessibilityHint("套用配色和布局").accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            HStack {
                Text("我的组合").font(.headline)
                Text("\(model.savedLooks.count) / \(SavedLook.limit)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }.padding(.top, 2)
            if model.savedLooks.isEmpty {
                Button { beginSave() } label: {
                    Label("保存当前外观与布局", systemImage: "plus.circle")
                        .foregroundStyle(theme.accent).frame(maxWidth: .infinity).padding(.vertical, 14)
                        .background(theme.accent.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                }.buttonStyle(WorkbenchRowButtonStyle())
            } else {
                ForEach(model.savedLooks) { look in
                    HStack(spacing: 8) {
                        Button { model.applyLook(look.appearance.appearanceValues); message = nil } label: {
                            HStack(spacing: 12) {
                                Swatch(style: look.appearance.style).frame(width: 34, height: 26)
                                Text(look.name).font(.callout.weight(.semibold)).lineLimit(1)
                                Spacer()
                                Text(look.appearance.style.layout.title).font(.callout).foregroundStyle(.secondary)
                                Image(systemName: "arrow.up.left").foregroundStyle(theme.accent)
                            }.padding(6)
                        }.buttonStyle(WorkbenchRowButtonStyle()).accessibilityHint("套用这个组合")
                        Button("替换…") { beginSave(look) }.accessibilityLabel("用当前外观替换\(look.name)")
                    }
                }
            }
        }
    }

    private var colors: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker("外观", selection: Binding(get: { model.appearance }, set: { model.setAppearance($0) })) {
                ForEach(PulseAppearance.allCases) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented)
            HStack(spacing: 6) {
                ForEach(PulsePalette.allCases) { palette in
                    let selected = palette == theme.palette && !theme.customized
                    Button { model.saveDesktopSettings(theme.selecting(palette)) } label: {
                        VStack(spacing: 6) {
                            Swatch(style: PulseStyle(["palette": palette.rawValue])).frame(width: 42, height: 31)
                            Text(palette.title).font(.callout).foregroundStyle(selected ? theme.accent : .primary)
                        }.frame(maxWidth: .infinity).padding(.vertical, 8)
                            .background(selected ? theme.accent.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 11))
                            .overlay { if selected { RoundedRectangle(cornerRadius: 11).strokeBorder(theme.accent, lineWidth: 1.5) } }
                    }.buttonStyle(WorkbenchRowButtonStyle()).accessibilityLabel(palette.title)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            HStack(spacing: 9) {
                Text("主色").font(.callout)
                LookColorField(title: "主色", color: color("accentHex", raw: theme.customAccent, fallback: theme.accent))
                Text("辅助色").font(.callout)
                LookColorField(title: "辅助色", color: color("companionHex", raw: theme.customCompanion, fallback: theme.companion))
                PulseInfo(title: "自定配色", message: "保留选中的原色，按浅色和深色背景调整文字与图标的明度。独立设置的圆环与侧边指示灯颜色优先。")
                Spacer()
                Button("使用色板原色") { model.saveDesktopSettings(theme.selecting(theme.palette)) }.disabled(!theme.customized)
            }
            Divider()
            Picker("工作台材质", selection: setting("workbenchMaterial", theme.material)) {
                ForEach(WorkbenchMaterial.allCases) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented)
            Picker("交互动效", selection: setting("motion", theme.motion)) {
                ForEach(PulseMotion.allCases) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented)
            HStack {
                Text("玻璃染色")
                Slider(value: slider("glassTintAmount", theme.tintAmount), in: 0...0.50, step: 0.01, onEditingChanged: finish)
                    .accessibilityLabel("玻璃染色强度")
                Text("\(Int((theme.tintAmount * 100).rounded()))%").monospacedDigit().frame(width: 44, alignment: .trailing)
            }.disabled(reduceTransparency || (theme.material == .solid && preferences.sidebarStyle == .solid))
            if reduceTransparency {
                Label("系统已开启减少透明度，当前采用实色背景。", systemImage: "circle.lefthalf.filled").font(.caption).foregroundStyle(.secondary)
            }
            Toggle("低电量模式下暂停附加动效", isOn: toggle("pauseWhenLowPower", theme.pauseWhenLowPower))
                .help("仅影响应用内的玻璃响应与布局过渡。始终遵循系统的减少动态效果设置。")
            if reduceMotion || (lowPower && theme.pauseWhenLowPower) {
                Label(reduceMotion ? "系统已开启减少动态效果，动效偏好将在关闭后生效。" : "低电量模式已暂停附加动效，退出后恢复。",
                      systemImage: "pause.circle").font(.caption).foregroundStyle(.secondary)
            }
            Button("调整便签和侧边栏玻璃…") { model.settingsCategory = .desktop; model.desktopTab = .material }
        }.workbenchCard(inset: 18)
    }

    private var layout: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("总览布局")
                Spacer()
                PulseLayoutControl(layout: theme.layout) { model.saveDesktopSettings(["overviewLayout": $0.rawValue]) }
                Text(theme.layout.title).foregroundStyle(.secondary).frame(width: 68)
            }
            Picker("导航栏", selection: toggle("iconNavigation", theme.iconNavigation)) {
                Text("图标与文字").tag(false)
                Text("仅图标").tag(true)
            }.pickerStyle(.segmented)
            Picker("会话间距", selection: toggle("compactRows", theme.compactRows)) {
                Text("舒展").tag(false)
                Text("紧凑").tag(true)
            }.pickerStyle(.segmented)
            HStack {
                Text("卡片圆角")
                Slider(value: slider("cardRadius", theme.cornerRadius), in: 6...26, step: 1, onEditingChanged: finish)
                    .accessibilityLabel("工作台卡片圆角")
                Text("\(Int(theme.cornerRadius)) 点").monospacedDigit().frame(width: 51, alignment: .trailing)
            }
            Toggle("总览会话随窗口高度展开", isOn: toggle("automaticQueue", theme.automaticQueue))
                .help("展开后可以直接在总览滚动浏览最近 30 个会话。关闭后可自行限制列表长度。")
            if !theme.automaticQueue {
                Stepper("总览最多显示 \(theme.queueLimit) 个会话", value: Binding(get: { theme.queueLimit },
                        set: { model.saveDesktopSettings(["queueLimit": $0]) }), in: 3...12)
            }
            if theme.layout != .focus {
                Divider()
                HStack(spacing: 24) {
                    Toggle("显示额度趋势", isOn: toggle("showTrend", theme.showTrend))
                    Toggle("账号用量", isOn: toggle("showAccount", theme.showAccount))
                    Toggle("键盘状态", isOn: toggle("showDevice", theme.showDevice))
                }
            }
        }.workbenchCard(inset: 18)
    }

    private func beginSave(_ look: SavedLook? = nil) {
        replacing = look
        editingName = look?.name ?? ""
        showingSave = true
        message = nil
    }

    private var saveSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(replacing == nil ? "保存当前组合" : "替换已存组合").font(.title2.weight(.semibold))
            if let replacing {
                Text("将用当前配色、材质和布局覆盖“\(replacing.name)”。旧组合无法恢复。")
                    .fixedSize(horizontal: false, vertical: true)
            }
            TextField("组合名称", text: $editingName).textFieldStyle(.roundedBorder)
                .accessibilityLabel("组合名称").onChange(of: editingName) { _, new in
                    if new.count > 24 { editingName = String(new.prefix(24)) }
                }
            if let error = model.configurationNotice { Text(error).foregroundStyle(workbenchAmber).font(.callout) }
            HStack {
                Spacer()
                Button("取消") { showingSave = false }.keyboardShortcut(.cancelAction)
                Button(replacing == nil ? "保存" : "确认替换", role: replacing == nil ? nil : .destructive) {
                    if model.saveLook(named: editingName, replacing: replacing?.id) {
                        message = "已保存“\(editingName)”"
                        showingSave = false
                    }
                }.disabled(editingName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }.padding(24).frame(width: 370)
    }

    private func toggle(_ key: String, _ value: Bool) -> Binding<Bool> {
        Binding(get: { value }, set: { model.saveDesktopSettings([key: $0]) })
    }
    private func setting<T: RawRepresentable>(_ key: String, _ value: T) -> Binding<T> where T.RawValue == String {
        Binding(get: { value }, set: { model.saveDesktopSettings([key: $0.rawValue]) })
    }
    private func color(_ key: String, raw: String?, fallback: Color) -> Binding<Color> {
        Binding(get: { RingPalette.color(raw, fallback: fallback) }, set: { model.previewDesktopSettings([key: RingPalette.hex($0)]) })
    }
    private func slider(_ key: String, _ value: Double) -> Binding<Double> {
        Binding(get: { value }, set: { model.previewDesktopSettings([key: $0]) })
    }
    private func finish(_ editing: Bool) { if !editing { model.flushDesktopSettings() } }
}

private struct LookColorField: View {
    let title: String
    @Binding var color: Color
    @State private var hex = ""
    @State private var invalid = false
    @FocusState private var editing: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 7) {
            ColorPicker(title, selection: $color, supportsOpacity: false).labelsHidden()
                .accessibilityLabel(title)
            TextField("#RRGGBB", text: $hex)
                .font(.system(.callout, design: .monospaced)).frame(width: 83)
                .textFieldStyle(.roundedBorder).focused($editing)
                .accessibilityLabel(title + "十六进制颜色")
                .onSubmit { commit() }
                .onExitCommand { restore(); editing = false }
                .overlay {
                    if invalid { RoundedRectangle(cornerRadius: 6).strokeBorder(.red).allowsHitTesting(false) }
                }.help(invalid ? "请输入 6 位十六进制颜色，例如 #318AC4。按 Esc 恢复。" : title + " · #RRGGBB")
        }.onAppear { restore() }
            .onChange(of: color) { _, _ in if !editing { restore() } }
            .onChange(of: scheme) { _, _ in if !editing { restore() } }
            .onChange(of: editing) { _, value in if !value { commit(); if invalid { restore() } } }
    }
    private func restore() { hex = RingPalette.hex(color); invalid = false }
    private func commit() {
        let text = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = DesktopPalette.normalized(text.first == "#" ? text : "#" + text) else {
            invalid = true
            return
        }
        invalid = false
        hex = value
        if value != RingPalette.hex(color) { color = RingPalette.color(value, fallback: color) }
    }
}

private struct Swatch: View {
    let style: PulseStyle
    var body: some View {
        HStack(spacing: -9) {
            Circle().fill(style.accent)
            Circle().fill(style.companion).overlay { Circle().strokeBorder(Color(nsColor: .windowBackgroundColor), lineWidth: 1.5) }
        }.accessibilityHidden(true)
    }
}

struct LookBackdrop: View {
    let style: PulseStyle
    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                LinearGradient(colors: [style.accent.opacity(0.13), style.companion.opacity(0.18)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Ellipse().fill(style.accent.opacity(0.28))
                    .frame(width: size.width * 0.52, height: size.height)
                    .rotationEffect(.degrees(-26)).position(x: size.width * 0.76, y: size.height * 0.95)
                Ellipse().fill(style.companion.opacity(0.22)).frame(width: size.width * 0.34, height: size.height * 1.5)
                    .position(x: size.width, y: 0)
            }.frame(width: size.width, height: size.height)
        }.clipShape(RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous))
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct LookPreview: View {
    let preferences: DesktopPreferences
    private var theme: PulseStyle { preferences.style }
    @Environment(\.colorScheme) private var scheme
    @State private var position: CGFloat = 1

    var body: some View {
        HStack(spacing: 22) {
            VStack(alignment: .leading, spacing: 7) {
                Text(theme.customized ? "自定配色" : theme.palette.title).font(.title2.weight(.semibold))
                Text("\(theme.layout.title) · \(theme.material.title)").font(.callout).foregroundStyle(.secondary)
                Label("拖动示例圆环", systemImage: "arrow.left.and.right").font(.caption).foregroundStyle(.secondary)
            }.frame(minWidth: 138, alignment: .leading)
            GeometryReader { proxy in
                let travel = max(1, proxy.size.width - 94)
                let x = position * travel
                ZStack(alignment: .leading) {
                    LayoutSample(style: theme).frame(width: min(182, proxy.size.width * 0.53), height: 94)
                        .padding(.leading, 8).accessibilityHidden(true)
                    ring(travel: travel).offset(x: x)
                }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }.frame(height: 100)
        }.padding(.horizontal, 24).padding(.vertical, 16)
            .background { LookBackdrop(style: theme) }
    }

    private func ring(travel: CGFloat) -> some View {
        MiniRingInteraction(summary: "示例额度", remaining: 62.35, credits: PulseCredits(balance: 128.5, unlimited: false),
                            center: preferences.ringCenter, resetCredits: 2, warnsInRed: preferences.miniRingLowWarning,
                            samplePosition: RingSamplePosition(fraction: position, travel: travel) { position = $0 },
                            makeMenu: { NSMenu() })
            .frame(width: 94, height: 94).desktopAppearance(preferences, quota: .sticky)
            .environment(\.colorScheme, preferences.prefersDarkGlass ? .dark : scheme)
    }
}

private struct LayoutSample: View {
    let style: PulseStyle
    private var radius: CGFloat { min(6, style.cornerRadius / 4) }
    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: radius).fill(style.accent.opacity(0.24))
                    .frame(width: proxy.size.width * (style.iconNavigation ? 0.10 : 0.20))
                VStack(spacing: 4) {
                    if style.layout == .quotaFirst {
                        HStack(spacing: 4) { tile(style.accent); tile(style.companion) }.frame(height: proxy.size.height * 0.26)
                    }
                    HStack(spacing: 4) {
                        VStack(alignment: .leading, spacing: style.compactRows ? 3 : 5) {
                            ForEach(0..<(style.compactRows ? 5 : 4), id: \.self) { index in
                                HStack(spacing: 4) {
                                    Circle().fill(index == 0 ? style.companion : style.accent).frame(width: 5, height: 5)
                                    Capsule().fill(Color.primary.opacity(0.16)).frame(height: 3)
                                }
                            }
                        }.padding(6).frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: radius))
                        if style.layout == .balanced {
                            VStack(spacing: 4) {
                                tile(style.accent)
                                if style.showAccount { tile(style.companion) }
                            }.frame(width: proxy.size.width * 0.28)
                        }
                    }
                }
            }.frame(width: proxy.size.width, height: proxy.size.height)
        }.accessibilityHidden(true)
    }
    private func tile(_ color: Color) -> some View {
        RoundedRectangle(cornerRadius: radius).fill(color.opacity(0.17))
            .overlay { Capsule().fill(color).frame(height: 4).padding(.horizontal, 6) }
    }
}
