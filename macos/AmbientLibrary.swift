import SwiftUI

struct AmbientLibraryPage: View {
    @ObservedObject var model: PulseModel
    let onBack: () -> Void
    @State private var category = "all"
    @State private var query = ""
    @FocusState private var searchFocused: Bool
    @State private var previewSource = "design"
    @State private var pagination = PresetPagination(itemCount: 0, pageSize: 3)
    @State private var locateAfterFiltering = false
    @State private var pendingPreset: AmbientPreset?
    @State private var confirmingPreset = false
    @State private var restoringPreset = false
    private let catalog = AmbientCatalog.shared
    private var groups: [(String, String)] { AmbientCatalog.categories }
    private var current: AmbientPreset? { catalog.presets.first { $0.id == model.preferences.ambientPreset } }
    private var currentIsCustomized: Bool {
        guard let current else { return true }
        return model.preferences.ambientPalette != current.palette || model.preferences.ambientProfile != current.profile ||
            abs(model.preferences.ambientPeriod - current.period) > 0.0001 || !model.preferences.ambientZones.isEmpty
    }
    private var filtered: [AmbientPreset] { catalog.filtered(category: category, query: query) }
    private var visiblePresets: [AmbientPreset] {
        let items = filtered
        return pagination.visibleRange.compactMap { items.indices.contains($0) ? items[$0] : nil }
    }
    private func select(_ preset: AmbientPreset) {
        model.selectPreset(preset)
        if let index = filtered.firstIndex(where: { $0.id == preset.id }) { pagination.reveal(index: index) }
    }
    private func requestSelection(_ preset: AmbientPreset) {
        guard preset.id != model.preferences.ambientPreset else { return }
        if currentIsCustomized {
            pendingPreset = preset
            restoringPreset = false
            confirmingPreset = true
        } else {
            select(preset)
        }
    }
    private func color(_ hex: String) -> Color {
        let value = UInt32(hex.dropFirst(), radix: 16) ?? 0
        return Color(red: Double((value >> 16) & 255) / 255, green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255)
    }
    var body: some View {
        GeometryReader { geometry in
            let browserWidth = min(310, max(280, geometry.size.width * 0.29))
            let editorWidth = max(300, geometry.size.width - 48 - browserWidth - 20)
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Button(action: onBack) { Label(L("联动规则", "Lighting Rules"), systemImage: "chevron.left") }.buttonStyle(.plain)
                    Spacer()
                    Text(model.deviceReady && model.lighting && model.preferences.ambientEnabled ? L("更改自动保存 · 等待设备应用", "Saved automatically · Pending on keyboard") : L("离线设计 · 保存到当前配置", "Offline design · Saved to current profile"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                HStack(alignment: .center) {
                    Text(L("灯效工作室", "Lighting Studio")).font(.title.bold())
                    Spacer()
                    Toggle(L("应用非功能区灯效", "Ambient lighting"), isOn: Binding(get: { model.preferences.ambientEnabled }, set: { model.setPreference(\.ambientEnabled, $0) }))
                        .toggleStyle(.switch).fixedSize()
                }
                HStack(alignment: .top, spacing: 20) {
                    presetBrowser.frame(width: browserWidth)
                    editor(previewWidth: max(250, editorWidth - 32)).frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                }.frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .confirmationDialog(restoringPreset ? L("恢复此预设？", "Restore this preset?") : L("切换灯效预设？", "Switch lighting presets?"), isPresented: $confirmingPreset) {
            Button(restoringPreset ? L("恢复预设", "Restore preset") : L("切换预设", "Switch preset"), role: .destructive) {
                if let pendingPreset { select(pendingPreset) }
                pendingPreset = nil
            }
            Button(L("取消", "Cancel"), role: .cancel) { pendingPreset = nil }
        } message: {
            Text(L("当前的色板、亮度布局、时长和分区调整将被预设值替换，无法自动恢复。", "This replaces your palette, brightness layout, timing, and zone adjustments with the preset defaults. You can’t undo this change."))
        }
    }

    private var presetBrowser: some View {
        GeometryReader { geometry in
            let pageSize = PresetPagination.pageSize(availableHeight: geometry.size.height - 180)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(L("预设", "Presets")).font(.headline)
                    Text("\(filtered.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    Spacer()
                    Button { locateCurrent() } label: { Label(L("定位当前", "Show current"), systemImage: "scope") }
                        .buttonStyle(.plain).font(.caption).foregroundStyle(model.desktopPreferences.style.accent).disabled(current == nil)
                        .help(current.map { L("定位当前预设：\($0.name)", "Show current preset (\($0.name))") } ?? L("当前预设不可用", "Current preset unavailable"))
                }.frame(height: 20)
                HStack(spacing: 7) {
                    Button { searchFocused = true } label: { Image(systemName: "magnifyingglass") }
                        .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel(L("搜索预设", "Search presets"))
                        .keyboardShortcut("f", modifiers: .command).help(L("搜索预设  ⌘F", "Search presets  ⌘F"))
                    TextField(L("查找名称、颜色或效果", "Search name, color, or effect"), text: $query).textFieldStyle(.plain)
                        .focused($searchFocused).onExitCommand { if query.isEmpty { searchFocused = false } else { query = "" } }
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.plain).accessibilityLabel(L("清除预设搜索", "Clear preset search")).foregroundStyle(.secondary)
                    }
                }.font(.callout).padding(.horizontal, 9).frame(height: 32)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
                Picker(L("分类", "Category"), selection: $category) {
                    ForEach(groups, id: \.0) { id, title in Text(title).tag(id) }
                }.pickerStyle(.menu).frame(height: 24)
                if filtered.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "magnifyingglass").font(.title2).foregroundStyle(.secondary)
                        Text(L("没有匹配的预设", "No matching presets")).font(.callout)
                        Button(L("清除筛选", "Clear filters")) { query = ""; category = "all" }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 8) {
                        ForEach(visiblePresets) { preset in presetRow(preset) }
                    }
                    Spacer(minLength: 0)
                }
                pager.frame(height: 30)
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).workbenchCard(inset: 12)
                .onAppear {
                    pagination.update(itemCount: filtered.count, pageSize: pageSize)
                    revealCurrentIndex()
                }
                .onChange(of: pageSize) { _, size in pagination.update(itemCount: filtered.count, pageSize: size) }
                .onChange(of: [category, query]) { _, _ in
                    pagination.update(itemCount: filtered.count, pageSize: pageSize, resetPage: true)
                    if locateAfterFiltering { revealCurrentIndex(); locateAfterFiltering = false }
                }
        }
    }

    private var pager: some View {
        HStack(spacing: 8) {
            Button { pagination.previous() } label: { Image(systemName: "chevron.left").frame(width: 22) }
                .disabled(pagination.page == 0).accessibilityLabel(L("上一页预设", "Previous page of presets"))
            Spacer(minLength: 0)
            if pagination.pageCount > 0 {
                Menu {
                    ForEach(0..<pagination.pageCount, id: \.self) { page in
                        Button(L("第 \(page + 1) 页", "Page \(page + 1)")) { pagination.move(to: page) }
                    }
                } label: {
                    Text(L("第 \(pagination.page + 1) / \(pagination.pageCount) 页", "Page \(pagination.page + 1) of \(pagination.pageCount)")).monospacedDigit()
                }.menuStyle(.borderlessButton).fixedSize().accessibilityLabel(L("预设页码，点击跳转", "Choose a preset page"))
            } else { Text(L("0 个结果", "No results")).font(.caption).foregroundStyle(.secondary) }
            Spacer(minLength: 0)
            Button { pagination.next() } label: { Image(systemName: "chevron.right").frame(width: 22) }
                .disabled(pagination.pageCount == 0 || pagination.page >= pagination.pageCount - 1).accessibilityLabel(L("下一页预设", "Next page of presets"))
        }.controlSize(.small)
    }
    private func locateCurrent() {
        if category != "all" || !query.isEmpty {
            locateAfterFiltering = true
            category = "all"
            query = ""
        } else { revealCurrentIndex() }
    }
    private func revealCurrentIndex() {
        if let index = filtered.firstIndex(where: { $0.id == model.preferences.ambientPreset }) { pagination.reveal(index: index) }
    }
    private func presetRow(_ preset: AmbientPreset) -> some View {
        let selected = model.preferences.ambientPreset == preset.id
        return Button { requestSelection(preset) } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(preset.name).font(.callout.weight(.semibold)).lineLimit(1)
                    Spacer(minLength: 0)
                    if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(model.desktopPreferences.style.accent) }
                }
                HStack(spacing: 4) {
                    ForEach(Array((catalog.palettes[preset.palette]?.colors ?? []).enumerated()), id: \.offset) { _, hex in
                        RoundedRectangle(cornerRadius: 2).fill(color(hex)).frame(width: 17, height: 4)
                    }
                    Spacer(minLength: 0)
                    Text(preset.gkeyFocus ? "G1–G5" : groups.first { $0.0 == preset.category }?.1 ?? "")
                        .font(.system(size: 9)).foregroundStyle(.secondary)
                }
            }.padding(.horizontal, 10).frame(maxWidth: .infinity).frame(height: 62)
                .background(selected ? model.desktopPreferences.style.accent.opacity(0.10) : Color.primary.opacity(0.025), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(selected ? model.desktopPreferences.style.accent.opacity(0.65) : Color.primary.opacity(0.07), lineWidth: 1))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(L("\(preset.name)，\(preset.description)", "\(preset.name). \(preset.description)"))
            .accessibilityAddTraits(selected ? .isSelected : [])
            .help(L("\(preset.description)。选择预设会应用其色板、布局、时长和分区设置。", "\(preset.description) Selecting this preset applies its palette, layout, timing, and zone settings."))
    }

    private func editor(previewWidth: CGFloat) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top) {
                        HStack(spacing: 7) {
                            Text(current?.name ?? L("当前灯效", "Current effect")).font(.title3.weight(.semibold))
                            if let current { PulseInfo(title:current.name,message:current.description) }
                        }
                        Spacer(minLength: 8)
                        Button(L("恢复此预设…", "Restore preset…")) {
                            pendingPreset = current
                            restoringPreset = true
                            confirmingPreset = true
                        }.controlSize(.small).disabled(current == nil)
                    }
                    Picker(L("预览来源", "Preview source"), selection: $previewSource) {
                        Text(L("设计预览", "Design")).tag("design")
                        Text(L("实机发送帧", "Sent frames")).tag("live")
                    }.pickerStyle(.segmented)
                    if previewSource == "design" {
                        AmbientDesignPreview(model: model, previewWidth: previewWidth)
                    } else {
                        AmbientKeyboardView(enabled:(model.preferences.ambientEnabled || model.preferences.lowLight.enabled) && model.lightingActive,
                                            expectedDeviceKey:model.selectedDeviceKey,previewWidth:previewWidth)
                    }
                    if !model.lighting && model.deviceReady {
                        Button(L("开启键盘联动", "Enable lighting")) { model.saveLighting(true) }
                    }
                }
                Divider()
                VStack(alignment: .leading, spacing: 17) {
                    AmbientLowLightSettings(model:model)
                    Divider()
                    Text(L("自由组合", "Customize")).font(.headline)
                    AmbientSettingsView(model: model, compactControls: true)
                    Divider()
                    HStack {
                        Text(L("非功能区总亮度", "Ambient brightness"))
                        PulseInfo(title:L("非功能区亮度", "Ambient brightness"),message:L("分区与总亮度相乘；功能区沿用自己的状态灯效。", "Zone brightness is multiplied by the overall brightness. Status keys keep their own lighting effects."))
                        Spacer()
                        Text("\(model.preferences.otherBrightness * 100, specifier: "%.0f")%").monospacedDigit()
                    }
                    Slider(value: Binding(get: { model.preferences.otherBrightness }, set: { model.setPreference(\.otherBrightness, $0) }), in: 0...1, step: 0.01) {
                        Text(L("非功能区总亮度", "Ambient brightness"))
                    }.labelsHidden().accessibilityLabel(L("非功能区总亮度", "Ambient brightness"))
                }
            }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
        }.workbenchCard(inset: 0)
    }
}
