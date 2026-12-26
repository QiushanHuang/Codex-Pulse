import Foundation

/// Keep the JSON and device-facing identifiers unchanged. Display properties
/// resolve the language on access so switching languages reuses the catalog.
struct AmbientPreset: Decodable, Identifiable {
    let id, category, effect, palette, profile: String
    let period: Double
    let gkeyFocus: Bool
    fileprivate let sourceName, sourceDescription: String
    private enum CodingKeys: String, CodingKey {
        case id, category, effect, palette, profile, period, gkeyFocus
        case sourceName = "name", sourceDescription = "description"
    }

    var name: String { L(sourceName, englishName) }
    var description: String { L(sourceDescription, englishDescription) }
    fileprivate var englishName: String { LightingCopy.presets[id]?.name ?? sourceName }
    fileprivate var englishDescription: String { LightingCopy.presets[id]?.description ?? sourceDescription }
}

struct AmbientPalette: Decodable {
    fileprivate let sourceName: String
    let colors: [String]
    private enum CodingKeys: String, CodingKey { case sourceName = "name", colors }
    fileprivate var englishName: String { LightingCopy.palettes[sourceName] ?? sourceName }
    var name: String { L(sourceName, englishName) }
}

struct AmbientProfile: Decodable {
    private let sourceName: String
    let values: [String: Double]
    private enum CodingKeys: String, CodingKey { case sourceName = "name", values }
    var name: String { L(sourceName, LightingCopy.profiles[sourceName] ?? sourceName) }
}

struct AmbientZone: Decodable, Identifiable {
    let id: String
    private let sourceName: String
    private enum CodingKeys: String, CodingKey { case id, sourceName = "name" }
    var name: String { L(sourceName, LightingCopy.zones[id] ?? sourceName) }
}

struct AmbientKey: Decodable, Identifiable {
    let id, label, zone: String
    let x, y, w, h: Double
    let `protected`: Bool
}

struct AmbientCatalog: Decodable {
    let presets: [AmbientPreset]
    let palettes: [String: AmbientPalette]
    let profiles: [String: AmbientProfile]
    let zones: [AmbientZone]
    let keys: [AmbientKey]

    static let shared: AmbientCatalog = {
        guard let url = Bundle.main.url(forResource: "ambient-catalog", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let value = try? JSONDecoder().decode(AmbientCatalog.self, from: data) else {
            return AmbientCatalog(presets: [], palettes: [:], profiles: [:], zones: [], keys: [])
        }
        return value
    }()

    static var categories: [(String, String)] {
        [("all", L("全部", "All")), ("gkeys", L("G1–G5 联动", "G1–G5")),
         ("static", L("静态", "Static")), ("loop", L("循环", "Loop")),
         ("zones", L("分区", "Zones")), ("reactive", L("交互", "Reactive"))]
    }

    func filtered(category: String, query: String) -> [AmbientPreset] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return presets.filter { preset in
            let inCategory = category == "all" || (category == "gkeys" ? preset.gkeyFocus : preset.category == category)
            guard inCategory else { return false }
            guard !term.isEmpty else { return true }
            // Search both languages to preserve the current selection and page
            // when the language changes while a search is active.
            let palette = palettes[preset.palette]
            let values = [preset.sourceName, preset.englishName, preset.id, preset.effect,
                          preset.sourceDescription, preset.englishDescription, preset.palette,
                          palette?.sourceName ?? "", palette?.englishName ?? ""]
            return values.contains { $0.localizedCaseInsensitiveContains(term) }
        }
    }
}

private enum LightingCopy {
    static let palettes = [
        "琥珀暖白": "Amber White", "冰川蓝": "Glacier Blue", "樱花奶油": "Cherry Blossom",
        "苔绿薄荷": "Moss and Mint", "霓虹紫青": "Neon Violet and Cyan", "落日余晖": "Sunset",
        "深海青蓝": "Deep Ocean", "月光银白": "Moonlight Silver", "低饱和彩虹": "Pastel Rainbow",
        "炉火红橙": "Embers"
    ]
    static let profiles = [
        "均衡": "Balanced", "书写聚焦": "Typing Focus", "深夜低亮": "Late Night",
        "操作突出": "Gaming", "外围强调": "Edge Highlights"
    ]
    static let zones = [
        "gkeys": "G1–G5 macro keys", "letters": "Letters", "numbers": "Number row",
        "modifiers": "Modifiers", "space": "Space bar", "nav": "Navigation",
        "arrows": "Arrow keys", "extras": "Esc / F11–F12"
    ]
    static let presets: [String: (name: String, description: String)] = [
        "warm": ("Warm Desk", "A warm white glow with brighter letter keys."),
        "moon": ("Moonlight Silver", "Cool white light across the keyboard."),
        "sakura": ("Cherry Blossom", "A horizontal gradient from pink to cream."),
        "forest": ("Moss and Mint", "Forest green fades into mint."),
        "ice": ("Glacier", "Blue fades to white from top to bottom."),
        "dusk": ("Twilight", "Warm colors on one side and violet on the other."),
        "ink": ("Midnight Blue", "Dim blue lighting for dark rooms."),
        "pastel": ("Pastel Spectrum", "A soft, stationary rainbow."),
        "breath": ("Amber Breathing", "The keys brighten and dim slowly with a steady glow underneath."),
        "tide": ("Ocean Tide", "A broad two-color wave moves across the keyboard."),
        "aurora": ("Aurora", "Two colors drift diagonally as the light slowly rises and falls."),
        "comet": ("Sunset Comet", "A bright point moves across the keys with a long, fading tail."),
        "rain": ("Emerald Rain", "Light falls down each column at a slightly different time."),
        "orbit": ("Moonlit Ripples", "Rings of light spread out from the center."),
        "stars": ("Violet Stars", "Individual keys twinkle slowly out of sync."),
        "spectrum": ("Pastel Drift", "Soft bands of color move slowly from side to side."),
        "writer": ("Writing Desk", "Warm white letters and deep amber accents."),
        "wasd": ("WASD Focus", "WASD and the arrow keys stand out against a dim background."),
        "hands": ("Left and Right", "A different color for each hand, split down the center."),
        "rows": ("Tiered Rows", "Each row uses a different color."),
        "rim": ("Edge Lights", "Bright colors along the edges and a dim center."),
        "navigation": ("Navigation", "The navigation and arrow keys stand out."),
        "modifiers": ("Shortcuts", "The modifiers and space bar form separate blocks of color."),
        "night": ("Night Shift", "Dim letter keys with slightly brighter arrows."),
        "echo": ("Blue Echo", "Each key lights up when pressed, then slowly fades."),
        "splash": ("Pond Ripples", "Light ripples outward from the pressed key."),
        "cross": ("Cross Beams", "Two beams spread along the row and column of the pressed key."),
        "heat": ("Heat Map", "Repeated typing warms the colors. They cool when you stop."),
        "rowecho": ("Row Echo", "The entire row glows softly when you press a key."),
        "zoneecho": ("Zone Echo", "Each press lights up the surrounding zone."),
        "trail": ("Stardust Trail", "Recently pressed keys leave colorful afterglows."),
        "bloom": ("Bloom", "Each press briefly brightens the keyboard."),
        "g-jewels": ("Five Beacons", "G1–G5 each share a color with their corresponding row."),
        "g-anchor": ("Amber Accent", "Warm G-keys frame a soft white typing area."),
        "g-duet": ("Violet and Cyan", "Violet G-keys and cyan arrows flank a dim typing area."),
        "g-steps": ("Moonlight Steps", "Brightness increases from G1 to G5 and across the matching rows."),
        "g-ladder": ("Five Steps", "G1–G5 light up in sequence as a band of light crosses each row."),
        "g-relay": ("Sunset Relay", "Light travels down the G-keys, then to the right across the keyboard."),
        "g-beacon": ("G3 Ripples", "Rings of light spread from G3 across the keyboard."),
        "g-tide": ("Opposing Tides", "Light moves up the G-keys and down the main keys."),
        "g-braid": ("Woven Ribbons", "Each G-key joins a diagonal ribbon of color on the main keys."),
        "g-rain": ("Rainfall", "Rain moves from the G-keys across the columns to the right."),
        "g-breathe": ("Paired Breathing", "The G-keys brighten and dim, followed by the main keys half a beat later."),
        "g-orbit": ("Perimeter Orbit", "Light circles the G-keys and the outside of the typing area."),
        "g-lane": ("Row Response", "Typing lights up the matching G-key. Click a G-key in the preview to light its row."),
        "g-fan": ("Fan Out", "Soft beams spread between the G-keys and the typing area."),
        "g-echo": ("Five Echoes", "Typing lights up the matching G-key and its neighbors. A simulated G-key lights the main keys."),
        "g-chord": ("Chords", "Both zones glow together, brightest near the key you press.")
    ]
}
