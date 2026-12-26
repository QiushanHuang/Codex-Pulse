import SwiftUI
import AppKit

/// One pair of colors has separate light and dark values. Semantic colors
/// (needs attention, error and unavailable) are independent of the palette.
enum PulsePalette: String, CaseIterable, Identifiable {
    case mint, lagoon, indigo, orchid, rose, amber, fern, graphite
    var id: Self { self }
    var title: String {
        switch self {
        case .mint: return L("薄荷", "Mint")
        case .lagoon: return L("海湾", "Lagoon")
        case .indigo: return L("靛蓝", "Indigo")
        case .orchid: return L("紫藤", "Orchid")
        case .rose: return L("玫瑰", "Rose")
        case .amber: return L("琥珀", "Amber")
        case .fern: return L("蕨绿", "Fern")
        case .graphite: return L("石墨", "Graphite")
        }
    }
    var colors: (accent: AdaptiveInk, companion: AdaptiveInk) {
        switch self {
        case .mint: return (.init(0x046E52, 0x4FEFBA), .init(0x6935B9, 0xC9ACFF))
        case .lagoon: return (.init(0x006672, 0x5EE5E5), .init(0x2459AA, 0x99BCFF))
        case .indigo: return (.init(0x344EC0, 0xA4BBFF), .init(0x006D69, 0x69E4CF))
        case .orchid: return (.init(0x7533A1, 0xD7ACFF), .init(0xA12B66, 0xFFACD0))
        case .rose: return (.init(0xA32955, 0xFFA9BF), .init(0x6245A6, 0xC0B0FF))
        case .amber: return (.init(0x8E4609, 0xFFBF75), .init(0x8A386A, 0xF6AEDD))
        case .fern: return (.init(0x3E6621, 0xBCDF79), .init(0x066666, 0x75DFCC))
        case .graphite: return (.init(0x354457, 0xDAE2EE), .init(0x505A6D, 0xACBDD5))
        }
    }
}

struct AdaptiveInk: Equatable {
    let light: Int
    let dark: Int

    init(_ light: Int, _ dark: Int) { self.light = light; self.dark = dark }

    init?(hex: String?) {
        guard let value = DesktopPalette.normalized(hex), let rgb = Int(value.dropFirst(), radix: 16) else { return nil }
        // Keep the chosen hue and move it toward black/white only as far as
        // necessary for the regular text on the workbench's tinted surfaces.
        light = Self.adjust(rgb, dark: false)
        dark = Self.adjust(rgb, dark: true)
    }

    static func channels(_ value: Int) -> (Double, Double, Double) {
        (Double(value >> 16 & 255) / 255, Double(value >> 8 & 255) / 255, Double(value & 255) / 255)
    }

    static func luminance(_ value: Int) -> Double {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let (r, g, b) = channels(value)
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    private static func adjust(_ value: Int, dark: Bool) -> Int {
        let (r, g, b) = channels(value)
        for step in 0...48 {
            let t = Double(step) / 48.0
            func mix(_ c: Double) -> Int { Int(((c * (1 - t) + (dark ? t : 0)) * 255).rounded()) }
            let rgb = (mix(r) << 16) | (mix(g) << 8) | mix(b)
            if dark ? luminance(rgb) >= 0.46 : luminance(rgb) <= 0.125 { return rgb }
        }
        return dark ? 0xFFFFFF : 0x000000
    }

    func resolved(darkMode: Bool) -> NSColor {
        let (r, g, b) = Self.channels(darkMode ? dark : light)
        return NSColor(srgbRed: r, green: g, blue: b, alpha: 1)
    }

    // A new dynamic NSColor on every body pass changes SwiftUI environment
    // identity even when the palette is identical. Bound the cache during drags.
    private static let resolvedColors: NSCache<NSNumber, NSColor> = {
        let cache = NSCache<NSNumber, NSColor>()
        cache.countLimit = 64
        return cache
    }()

    var color: Color {
        let key = NSNumber(value: (light << 24) | dark)
        if let existing = Self.resolvedColors.object(forKey: key) { return Color(nsColor: existing) }
        let result = NSColor(name: nil) { appearance in
            resolved(darkMode: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)
        }
        Self.resolvedColors.setObject(result, forKey: key)
        return Color(nsColor: result)
    }

}

enum OverviewLayout: String, CaseIterable, Identifiable {
    case balanced, quotaFirst, focus
    var id: Self { self }
    var title: String {
        switch self {
        case .balanced: return L("双栏总览", "Balanced")
        case .quotaFirst: return L("额度优先", "Quota First")
        case .focus: return L("任务专注", "Task Focus")
        }
    }
    var symbol: String {
        switch self {
        case .balanced: return "rectangle.split.2x1"
        case .quotaFirst: return "rectangle.topthird.inset.filled"
        case .focus: return "list.bullet.rectangle"
        }
    }
}

enum WorkbenchMaterial: String, CaseIterable, Identifiable {
    case liquid, frosted, solid
    var id: Self { self }
    var title: String { self == .liquid ? L("液态玻璃", "Liquid Glass") : self == .frosted ? L("柔雾", "Frosted") : L("实色", "Solid") }
}

enum PulseMotion: String, CaseIterable, Identifiable {
    case natural, subtle, still
    var id: Self { self }
    var title: String { self == .natural ? L("灵动", "Dynamic") : self == .subtle ? L("轻柔", "Subtle") : L("静止", "Off") }
    func effective(reduceMotion: Bool, lowPower: Bool) -> Self {
        reduceMotion || lowPower ? .still : self
    }
}

struct PulseStyle: Equatable {
    let palette: PulsePalette
    let customAccent: String?
    let customCompanion: String?
    let accentInk: AdaptiveInk
    let companionInk: AdaptiveInk
    let layout: OverviewLayout
    let material: WorkbenchMaterial
    let motion: PulseMotion
    let pauseWhenLowPower: Bool
    let compactRows: Bool
    let iconNavigation: Bool
    let showDevice: Bool
    let showAccount: Bool
    let showTrend: Bool
    let queueLimit: Int
    let automaticQueue: Bool
    let cornerRadius: Double
    let tintAmount: Double

    init(_ values: [String: Any] = [:]) {
        func number(_ key: String, _ fallback: Double, _ range: ClosedRange<Double>) -> Double {
            guard let n = values[key] as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), n.doubleValue.isFinite else { return fallback }
            return min(range.upperBound, max(range.lowerBound, n.doubleValue))
        }
        palette = PulsePalette(rawValue: values["palette"] as? String ?? "") ?? .mint
        customAccent = DesktopPalette.normalized(values["accentHex"])
        customCompanion = DesktopPalette.normalized(values["companionHex"])
        accentInk = AdaptiveInk(hex: customAccent) ?? palette.colors.accent
        companionInk = AdaptiveInk(hex: customCompanion) ?? palette.colors.companion
        layout = OverviewLayout(rawValue: values["overviewLayout"] as? String ?? "") ?? .balanced
        material = WorkbenchMaterial(rawValue: values["workbenchMaterial"] as? String ?? "") ?? .liquid
        motion = PulseMotion(rawValue: values["motion"] as? String ?? "") ?? .natural
        pauseWhenLowPower = values["pauseWhenLowPower"] as? Bool ?? true
        compactRows = values["compactRows"] as? Bool ?? false
        iconNavigation = values["iconNavigation"] as? Bool ?? false
        showDevice = values["showDevice"] as? Bool ?? true
        showAccount = values["showAccount"] as? Bool ?? true
        showTrend = values["showTrend"] as? Bool ?? true
        queueLimit = Int(number("queueLimit", 6, 3...12).rounded())
        // Retain an explicitly saved limit in older looks. New users can scroll all sessions.
        automaticQueue = values["automaticQueue"] as? Bool ?? (values["queueLimit"] == nil)
        cornerRadius = number("cardRadius", 18, 6...26)
        tintAmount = number("glassTintAmount", 0.12, 0...0.5)
    }

    var accent: Color { accentInk.color }
    var companion: Color { companionInk.color }
    var customized: Bool { customAccent != nil || customCompanion != nil }
    var rowSpacing: CGFloat { compactRows ? 5 : 9 }
    func effectiveMotion(reduceMotion: Bool, lowPower: Bool) -> PulseMotion {
        motion.effective(reduceMotion: reduceMotion, lowPower: pauseWhenLowPower && lowPower)
    }
    var dictionary: [String: Any] {
        ["palette": palette.rawValue, "accentHex": customAccent as Any? ?? NSNull(),
         "companionHex": customCompanion as Any? ?? NSNull(), "overviewLayout": layout.rawValue,
         "workbenchMaterial": material.rawValue, "motion": motion.rawValue, "compactRows": compactRows,
         "iconNavigation": iconNavigation, "showDevice": showDevice, "showAccount": showAccount,
         "showTrend": showTrend, "queueLimit": queueLimit, "automaticQueue": automaticQueue, "cardRadius": cornerRadius,
         "glassTintAmount": tintAmount, "pauseWhenLowPower":pauseWhenLowPower]
    }

    func selecting(_ palette: PulsePalette) -> [String: Any] {
        ["palette": palette.rawValue, "accentHex": NSNull(), "companionHex": NSNull()]
    }
}

private struct PulseLowPowerKey: EnvironmentKey { static let defaultValue = ProcessInfo.processInfo.isLowPowerModeEnabled }
private struct PulseStyleKey: EnvironmentKey { static let defaultValue = PulseStyle() }
extension EnvironmentValues {
    var pulseLowPower: Bool {
        get { self[PulseLowPowerKey.self] }
        set { self[PulseLowPowerKey.self] = newValue }
    }
    var pulseStyle: PulseStyle {
        get { self[PulseStyleKey.self] }
        set { self[PulseStyleKey.self] = newValue }
    }
}

struct PulsePowerEnvironment: ViewModifier {
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    func body(content: Content) -> some View {
        content.environment(\.pulseLowPower, lowPower)
            .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
                lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
    }
}

/// The curated recipes only affect appearance and layout. Never change the
/// chosen device, start the sidebar, move a window, or overwrite notifications.
enum PulseRecipe: String, CaseIterable, Identifiable {
    case dew, tide, dusk, graphite
    var id: Self { self }
    var title: String {
        switch self {
        case .dew: return L("晨露", "Dew")
        case .tide: return L("潮汐", "Tide")
        case .dusk: return L("暮霞", "Dusk")
        case .graphite: return L("墨迹", "Ink")
        }
    }
    var settings: [String: Any] {
        var values = DesktopPreferences().appearanceValues
        let changes: [String: Any]
        switch self {
        case .dew:
            changes = ["palette": "mint", "glassTintAmount": 0.08, "stickySize": "mini",
                       "miniClickAction": "compact", "ringCenter": "percentage", SidebarLayout.clickPreferenceKey: "vertical"]
        case .tide:
            changes = ["palette": "lagoon", "overviewLayout": "quotaFirst", "glassTintAmount": 0.28,
                       "stickySize": "strip", "glassBackgroundTone": "dark", SidebarLayout.clickPreferenceKey: "horizontal"]
        case .dusk:
            changes = ["palette": "rose", "glassPreset": "soft", "workbenchMaterial": "frosted",
                       "glassMaterial": "regular", "glassTransparency": 0.75, "glassTintAmount": 0.36,
                       "sidebarHandleStyle": "dots", "stickySize": "compact", "motion": "subtle"]
        case .graphite:
            changes = ["palette": "graphite", "overviewLayout": "focus", "workbenchMaterial": "solid",
                       "compactRows": true, "cardRadius": 10, "motion": "still", "sidebarStyle": "solid",
                       "stickySize": "strip", "sidebarHandleStyle": "segments", SidebarLayout.clickPreferenceKey: "bars"]
        }
        values.merge(changes) { _, new in new }
        return values
    }
}

extension DesktopPreferences {
    var appearanceValues: [String: Any] {
        var values = style.dictionary
        // A color recipe must never override the user’s low-power policy.
        values.removeValue(forKey: "pauseWhenLowPower")
        values.merge(["glassTransparency": glassTransparency, "glassPreset": glassPreset.rawValue,
                      "glassMaterial": glassMaterial.rawValue, "glassBackgroundTone": glassBackgroundTone.rawValue,
                      "outerRingColor": outerRingColor as Any? ?? NSNull(), "innerRingColor": innerRingColor as Any? ?? NSNull(),
                      "sidebarHandleColor": sidebarHandleColor as Any? ?? NSNull(), "sidebarHandleStyle": sidebarHandleStyle.rawValue,
                      "miniRingLowWarning": miniRingLowWarning, "ringCenter": ringCenter.rawValue,
                      "stickySize": stickySize.rawValue, "miniDiameter": miniDiameter, "miniClickAction": miniClickAction.rawValue,
                      SidebarLayout.clickPreferenceKey: sidebarLayout.rawValue, "sidebarStyle": sidebarStyle.rawValue]) { _, new in new }
        return values
    }
}

struct SavedLook: Identifiable, Equatable {
    let id: String
    let name: String
    let appearance: DesktopPreferences
    static let limit = 8

    init(name: String, preferences: DesktopPreferences, id: String = UUID().uuidString) {
        self.id = id
        self.name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24))
        self.appearance = DesktopPreferences(preferences.appearanceValues)
    }

    var dictionary: [String: Any] { ["id": id, "name": name, "values": appearance.appearanceValues] }

    static func read(_ raw: Any?) -> [SavedLook] {
        var seen = Set<String>()
        return ((raw as? [[String: Any]]) ?? []).compactMap { item -> SavedLook? in
            guard let id = item["id"] as? String, UUID(uuidString: id) != nil,
                  let name = item["name"] as? String, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let values = item["values"] as? [String: Any], seen.insert(id).inserted else { return nil }
            return SavedLook(name: name, preferences: DesktopPreferences(values), id: id)
        }
    }
}

enum LookSaveError: LocalizedError {
    case full, changed, duplicate
    var errorDescription: String? {
        switch self {
        case .full: return L("已保存 8 个组合。请选择一个已有组合再替换。", "All 8 slots are full. Choose a saved look to replace.")
        case .changed: return L("组合列表已变化。请重新选择要替换的组合。", "Your saved looks have changed. Choose a look to replace again.")
        case .duplicate: return L("该名称已被使用。请换一个名称，或选择同名组合进行替换。", "This name is taken. Use a different name or replace the existing look.")
        }
    }
}
