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
    @State private var savedName: String?
    private var preferences: DesktopPreferences { model.desktopPreferences }
    private var theme: PulseStyle { preferences.style }

    enum AppearanceTab: String, CaseIterable {
        case looks = "组合", colors = "配色与材质", layout = "布局"
        var title: String {
            switch self {
            case .looks: return L("组合", "Looks")
            case .colors: return L("配色与材质", "Colors & Materials")
            case .layout: return L("布局", "Layout")
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            LookPreview(preferences: preferences)
            HStack(spacing: 10) {
                Picker(L("外观选项", "Appearance options"), selection: $model.appearanceTab) {
                    ForEach(AppearanceTab.allCases, id: \.self) { Text($0.title).tag($0) }
                }.labelsHidden().pickerStyle(.segmented).controlSize(PulseL10n.english ? .small : .regular)
                    .fixedSize().accessibilityLabel(L("外观选项", "Appearance options"))
                Spacer(minLength: 4)
                if model.previousLook != nil {
                    Button(L("撤销套用", "Undo")) { model.undoLook(); savedName = nil }
                        .help(L("恢复套用组合前的配色、材质、布局和便签形态", "Restore the colors, materials, layout and sticky style from before the last look"))
                }
                Button(L("存为组合…", "Save look…")) { beginSave() }.disabled(model.savedLooks.count >= SavedLook.limit)
                    .help(model.savedLooks.count < SavedLook.limit ? L("保存当前配色、材质与布局", "Save current colors, materials and layout") : L("已保存 8 个组合。可从列表中选择替换。", "All 8 slots are full. Choose a look in the list to replace."))
            }
            switch tab {
            case .looks: looks
            case .colors: colors
            case .layout: layout
            }
            HStack {
                if let savedName {
                    Text(L("已保存“\(savedName)”", "Saved “\(savedName)”")).font(.callout).foregroundStyle(theme.accent)
                }
                Spacer()
                Button(L("恢复默认外观…", "Reset appearance…")) { confirmingReset = true }
            }
        }
        .onChange(of: tab) { _, _ in savedName = nil; model.flushDesktopSettings() }
        .onChange(of: preferences) { _, _ in savedName = nil }
        .onDisappear { model.flushDesktopSettings() }
        .sheet(isPresented: $showingSave) { saveSheet }
        .confirmationDialog(L("恢复默认外观与布局？", "Reset appearance and layout?"), isPresented: $confirmingReset) {
            Button(L("恢复默认外观", "Reset appearance"), role: .destructive) {
                model.applyLook(DesktopPreferences().appearanceValues)
                savedName = nil
            }
            Button(L("取消", "Cancel"), role: .cancel) {}
        } message: {
            Text(L("配色、材质、总览、便签形态和侧边栏样式将恢复默认。已存组合、窗口位置、显示器和提醒设置会保留。", "Reset colors, materials, Overview, sticky and sidebar styles. Saved looks, window positions, displays and reminders will stay as they are."))
        }
    }

    private var looks: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 4) {
                Text(L("精选组合", "Featured looks")).font(.headline)
                PulseInfo(title: L("套用组合", "Apply a look"), message: L("立即切换工作台配色、材质、布局、便签形态与侧边栏样式。窗口位置、置顶、显示器、数据来源和提醒不变。可撤销上一次套用。", "A look changes workbench colors, materials, layout, sticky style and sidebar style immediately. Positions, pinning, displays, data sources and reminders stay the same. You can undo the last change."))
            }
            HStack(spacing: 10) {
                ForEach(PulseRecipe.allCases) { recipe in
                    let value = DesktopPreferences(recipe.settings)
                    let selected = DesktopPreferences(preferences.appearanceValues) == value
                    Button { model.applyLook(recipe.settings); savedName = nil } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            LayoutSample(style: value.style).frame(height: 64)
                            HStack {
                                Text(recipe.title).font(.callout.weight(.semibold))
                                Spacer(minLength: 1)
                                if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(value.style.accent) }
                            }
                            Text(value.style.layout.title + " · " + value.stickySize.title)
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.72)
                        }.workbenchCard(inset: 11, accent: value.style.accent, selected: selected)
                    }.buttonStyle(WorkbenchRowButtonStyle())
                        .accessibilityLabel(L("\(recipe.title)，\(value.style.layout.title)，\(value.stickySize.title)便签",
                                              "\(recipe.title), \(value.style.layout.title), \(value.stickySize.menuTitle)"))
                        .accessibilityHint(L("套用配色和布局", "Apply colors and layout")).accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            HStack {
                Text(L("我的组合", "My looks")).font(.headline)
                Text("\(model.savedLooks.count) / \(SavedLook.limit)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }.padding(.top, 2)
            if model.savedLooks.isEmpty {
                Button { beginSave() } label: {
                    Label(L("保存当前外观与布局", "Save current appearance and layout"), systemImage: "plus.circle")
                        .foregroundStyle(theme.accent).frame(maxWidth: .infinity).padding(.vertical, 14)
                        .background(theme.accent.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                }.buttonStyle(WorkbenchRowButtonStyle())
            } else {
                ForEach(model.savedLooks) { look in
                    HStack(spacing: 8) {
                        Button { model.applyLook(look.appearance.appearanceValues); savedName = nil } label: {
                            HStack(spacing: 12) {
                                Swatch(style: look.appearance.style).frame(width: 34, height: 26)
                                Text(look.name).font(.callout.weight(.semibold)).lineLimit(1)
                                Spacer()
                                Text(look.appearance.style.layout.title).font(.callout).foregroundStyle(.secondary)
                                Image(systemName: "arrow.up.left").foregroundStyle(theme.accent)
                            }.padding(6)
                        }.buttonStyle(WorkbenchRowButtonStyle()).accessibilityHint(L("套用这个组合", "Apply this look"))
                        Button(L("替换…", "Replace…")) { beginSave(look) }.accessibilityLabel(L("用当前外观替换\(look.name)", "Replace \(look.name) with the current look"))
                    }
                }
            }
        }
    }

    private var colors: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker(L("外观", "Appearance"), selection: Binding(get: { model.appearance }, set: { model.setAppearance($0) })) {
                ForEach(PulseAppearance.allCases) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented)
            HStack(spacing: 6) {
                ForEach(PulsePalette.allCases) { palette in
                    let selected = palette == theme.palette && !theme.customized
                    Button { model.saveDesktopSettings(theme.selecting(palette)) } label: {
                        VStack(spacing: 6) {
                            Swatch(style: PulseStyle(["palette": palette.rawValue])).frame(width: 42, height: 31)
                            Text(palette.title).font(.callout).foregroundStyle(selected ? theme.accent : .primary)
                                .lineLimit(1).minimumScaleFactor(0.8)
                        }.frame(maxWidth: .infinity).padding(.vertical, 8)
                            .background(selected ? theme.accent.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 11))
                            .overlay { if selected { RoundedRectangle(cornerRadius: 11).strokeBorder(theme.accent, lineWidth: 1.5) } }
                    }.buttonStyle(WorkbenchRowButtonStyle()).accessibilityLabel(palette.title)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            HStack(spacing: PulseL10n.english ? 5 : 9) {
                Text(L("主色", "Accent")).font(.callout)
                LookColorField(title: L("主色", "Accent"), color: color("accentHex", raw: theme.customAccent, fallback: theme.accent))
                Text(L("辅助色", "Secondary")).font(.callout)
                LookColorField(title: L("辅助色", "Secondary"), color: color("companionHex", raw: theme.customCompanion, fallback: theme.companion))
                PulseInfo(title: L("自定配色", "Custom colors"), message: L("保留选中的原色，按浅色和深色背景调整文字与图标的明度。独立设置的圆环与侧边指示灯颜色优先。", "Pulse adjusts text and icon brightness for light and dark backgrounds while keeping your chosen colors. Custom ring and sidebar indicator colors take priority."))
                Spacer()
                Button(L("使用色板原色", "Reset")) { model.saveDesktopSettings(theme.selecting(theme.palette)) }.disabled(!theme.customized)
                    .help(L("使用色板原色", "Reset to the palette colors"))
            }
            Divider()
            Picker(L("工作台材质", "Workbench material"), selection: setting("workbenchMaterial", theme.material)) {
                ForEach(WorkbenchMaterial.allCases) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented)
            Picker(L("交互动效", "Motion"), selection: setting("motion", theme.motion)) {
                ForEach(PulseMotion.allCases) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented)
            HStack {
                Text(L("玻璃染色", "Glass tint"))
                Slider(value: slider("glassTintAmount", theme.tintAmount), in: 0...0.50, step: 0.01, onEditingChanged: finish)
                    .accessibilityLabel(L("玻璃染色强度", "Glass tint strength"))
                Text("\(Int((theme.tintAmount * 100).rounded()))%").monospacedDigit().frame(width: 44, alignment: .trailing)
            }.disabled(reduceTransparency || (theme.material == .solid && preferences.sidebarStyle == .solid))
            if reduceTransparency {
                Label(L("系统已开启减少透明度，当前采用实色背景。", "Reduce Transparency is on. Backgrounds are solid."), systemImage: "circle.lefthalf.filled").font(.caption).foregroundStyle(.secondary)
            }
            Toggle(L("低电量模式下暂停附加动效", "Pause extra effects in Low Power Mode"), isOn: toggle("pauseWhenLowPower", theme.pauseWhenLowPower))
                .help(L("仅影响应用内的玻璃响应与布局过渡。始终遵循系统的减少动态效果设置。", "Applies only to glass interactions and layout transitions. Reduce Motion always takes priority."))
            if reduceMotion || (lowPower && theme.pauseWhenLowPower) {
                Label(reduceMotion ? L("系统已开启减少动态效果，动效偏好将在关闭后生效。", "Reduce Motion is on. Your motion preference will take effect when you turn it off.") : L("低电量模式已暂停附加动效，退出后恢复。", "Extra effects will resume when Low Power Mode ends."),
                      systemImage: "pause.circle").font(.caption).foregroundStyle(.secondary)
            }
            Button(L("调整便签和侧边栏玻璃…", "Adjust sticky and sidebar glass…")) { model.settingsCategory = .desktop; model.desktopTab = .material }
        }.workbenchCard(inset: 18)
    }

    private var layout: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(L("总览布局", "Overview layout"))
                Spacer()
                PulseLayoutControl(layout: theme.layout) { model.saveDesktopSettings(["overviewLayout": $0.rawValue]) }
                Text(theme.layout.title).foregroundStyle(.secondary).lineLimit(1)
                    .frame(width: PulseL10n.english ? 88 : 68)
            }
            Picker(L("导航栏", "Navigation"), selection: toggle("iconNavigation", theme.iconNavigation)) {
                Text(L("图标与文字", "Icons and text")).tag(false)
                Text(L("仅图标", "Icons only")).tag(true)
            }.pickerStyle(.segmented)
            Picker(L("会话间距", "Session spacing"), selection: toggle("compactRows", theme.compactRows)) {
                Text(L("舒展", "Roomy")).tag(false)
                Text(L("紧凑", "Compact")).tag(true)
            }.pickerStyle(.segmented)
            HStack {
                Text(L("卡片圆角", "Corner radius"))
                Slider(value: slider("cardRadius", theme.cornerRadius), in: 6...26, step: 1, onEditingChanged: finish)
                    .accessibilityLabel(L("工作台卡片圆角", "Workbench card corner radius"))
                Text(L("\(Int(theme.cornerRadius)) 点", "\(Int(theme.cornerRadius)) pt")).monospacedDigit().frame(width: 51, alignment: .trailing)
            }
            Toggle(L("总览会话随窗口高度展开", "Fit the session list to the window"), isOn: toggle("automaticQueue", theme.automaticQueue))
                .help(L("展开后可以直接在总览滚动浏览最近 30 个会话。关闭后可自行限制列表长度。", "Scroll through the latest 30 sessions in Overview. Turn this off to set your own limit."))
            if !theme.automaticQueue {
                Stepper(L("总览最多显示 \(theme.queueLimit) 个会话", "Show up to \(theme.queueLimit) sessions in Overview"), value: Binding(get: { theme.queueLimit },
                        set: { model.saveDesktopSettings(["queueLimit": $0]) }), in: 3...12)
            }
            if theme.layout != .focus {
                Divider()
                HStack(spacing: 24) {
                    Toggle(L("显示额度趋势", "Quota trend"), isOn: toggle("showTrend", theme.showTrend))
                    Toggle(L("账号用量", "Account usage"), isOn: toggle("showAccount", theme.showAccount))
                    Toggle(L("键盘状态", "Keyboard status"), isOn: toggle("showDevice", theme.showDevice))
                }
            }
        }.workbenchCard(inset: 18)
    }

    private func beginSave(_ look: SavedLook? = nil) {
        replacing = look
        editingName = look?.name ?? ""
        showingSave = true
        savedName = nil
    }

    private var saveSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(replacing == nil ? L("保存当前组合", "Save current look") : L("替换已存组合", "Replace saved look")).font(.title2.weight(.semibold))
            if let replacing {
                Text(L("将用当前配色、材质和布局覆盖“\(replacing.name)”。旧组合无法恢复。", "Your current colors, materials and layout will replace “\(replacing.name)”. This can’t be undone."))
                    .fixedSize(horizontal: false, vertical: true)
            }
            TextField(L("组合名称", "Look name"), text: $editingName).textFieldStyle(.roundedBorder)
                .accessibilityLabel(L("组合名称", "Look name")).onChange(of: editingName) { _, new in
                    if new.count > 24 { editingName = String(new.prefix(24)) }
                }
            if let error = model.configurationNotice { Text(PulseL10n.message(error)).foregroundStyle(workbenchAmber).font(.callout) }
            HStack {
                Spacer()
                Button(L("取消", "Cancel")) { showingSave = false }.keyboardShortcut(.cancelAction)
                Button(replacing == nil ? L("保存", "Save") : L("确认替换", "Replace"), role: replacing == nil ? nil : .destructive) {
                    if model.saveLook(named: editingName, replacing: replacing?.id) {
                        savedName = editingName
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
                .accessibilityLabel(L(title + "十六进制颜色", title + " hex color"))
                .onSubmit { commit() }
                .onExitCommand { restore(); editing = false }
                .overlay {
                    if invalid { RoundedRectangle(cornerRadius: 6).strokeBorder(.red).allowsHitTesting(false) }
                }.help(invalid ? L("请输入 6 位十六进制颜色，例如 #318AC4。按 Esc 恢复。", "Enter a six-digit hex color, such as #318AC4. Press Esc to revert.") : title + " · #RRGGBB")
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
                Text(theme.customized ? L("自定配色", "Custom colors") : theme.palette.title).font(.title2.weight(.semibold))
                Text("\(theme.layout.title) · \(theme.material.title)").font(.callout).foregroundStyle(.secondary)
                Label(L("拖动示例圆环", "Drag the sample ring"), systemImage: "arrow.left.and.right").font(.caption).foregroundStyle(.secondary)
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
        MiniRingInteraction(summary: L("示例额度", "Sample quota"), remaining: 62.35, credits: PulseCredits(balance: 128.5, unlimited: false),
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
