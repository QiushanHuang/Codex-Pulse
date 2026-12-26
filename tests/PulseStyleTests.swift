import Foundation

@main struct PulseStyleTests {
    static func main() throws {
        let defaults = DesktopPreferences()
        precondition(defaults.style == PulseStyle())
        precondition(defaults.style.layout == .balanced && defaults.style.queueLimit == 6)
        precondition(defaults.style.automaticQueue)
        precondition(!PulseStyle(["queueLimit":6]).automaticQueue)
        let customQueue = PulseStyle(["queueLimit":5, "automaticQueue":true])
        precondition(customQueue.automaticQueue && PulseStyle(customQueue.dictionary) == customQueue)
        precondition(defaults.style.material == .liquid && defaults.style.palette == .mint)
        precondition(StickySize.strip.contentSize.height < StickySize.mini.contentSize.height)
        precondition(PulseMotion.natural.effective(reduceMotion: true, lowPower: false) == .still)
        precondition(PulseMotion.subtle.effective(reduceMotion: false, lowPower: true) == .still)
        precondition(PulseMotion.natural.effective(reduceMotion: false, lowPower: false) == .natural)
        let override = PulseStyle(["pauseWhenLowPower": false])
        precondition(override.effectiveMotion(reduceMotion: false, lowPower: true) == .natural)
        precondition(override.effectiveMotion(reduceMotion: true, lowPower: true) == .still)
        precondition(PulseStyle(override.dictionary) == override)
        let damaged = PulseStyle(["palette": "bad", "glassTintAmount": Double.nan, "cardRadius": 300,
                                  "queueLimit": -3, "accentHex": "red", "companionHex": "#00aAf0"])
        precondition(damaged.palette == .mint && damaged.tintAmount == defaults.style.tintAmount)
        precondition(damaged.cornerRadius == 26 && damaged.queueLimit == 3)
        precondition(damaged.customAccent == nil && damaged.customCompanion == "#00AAF0")
        for palette in PulsePalette.allCases {
            let style = PulseStyle(["palette": palette.rawValue])
            precondition(style.palette == palette && PulseStyle(style.dictionary) == style)
            for ink in [style.accentInk, style.companionInk] {
                precondition(1.05 / (AdaptiveInk.luminance(ink.light) + 0.05) >= 4.5)
                precondition((AdaptiveInk.luminance(ink.dark) + 0.05) / (AdaptiveInk.luminance(0x2A3035) + 0.05) >= 4.5)
            }
        }
        for hex in ["#000000", "#FFFFFF", "#808080", "#FF0011", "#00FF00", "#0000FF"] {
            let ink = AdaptiveInk(hex: hex)!
            precondition(AdaptiveInk.luminance(ink.light) <= 0.125 && AdaptiveInk.luminance(ink.dark) >= 0.46)
        }
        let protected: [String: Any] = ["sidebarEnabled": true, "stickyPinned": true, "antigravityEnabled": true, "pauseWhenLowPower": false,
            "placementScreenID": "external", "sidebarPosition": 0.12, "quotaGraceMinutes": 3.0, "sidebarShowTasks": false]
        for recipe in PulseRecipe.allCases {
            precondition(Set(protected.keys).isDisjoint(with: recipe.settings.keys))
            let prefs = DesktopPreferences(protected.merging(recipe.settings) { _, new in new })
            precondition(prefs.sidebarEnabled && prefs.antigravityEnabled && prefs.placementScreenID == "external")
            precondition(prefs.sidebarPosition == 0.12 && prefs.quotaGraceMinutes == 3 && !prefs.sidebarContent.shows(.tasks))
            // Applying a look merges appearance keys into the destination's
            // window settings. Power policy belongs to the destination.
            let look = SavedLook(name: recipe.title, preferences: prefs)
            let values = look.appearance.appearanceValues
            precondition(Set(protected.keys).isDisjoint(with: values.keys))
            for pause in [false, true] {
                var destination = protected
                destination["pauseWhenLowPower"] = pause
                let restored = DesktopPreferences(destination.merging(values) { _, new in new })
                precondition(restored.style.pauseWhenLowPower == pause)
                let expected = DesktopPreferences(destination.merging(recipe.settings) { _, new in new })
                precondition(restored == expected, "Restoring a saved look must preserve unrelated settings")
            }
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pulse-look-tests-" + UUID().uuidString)
        let store = PulseConfigurationStore(directory: dir)
        _ = try store.update { config in
            config["unknown"] = "keep"
            config["windowSettings"] = protected
            config["selectedDeviceKey"] = "test-device"
        }
        let look = SavedLook(name: "  我的组合 ", preferences: DesktopPreferences(PulseRecipe.tide.settings))
        let first = try store.saveLook(look, replacing: nil)
        precondition(SavedLook.read(first["savedLooks"]) == [look] && look.name == "我的组合")
        do { _ = try store.saveLook(look, replacing: nil); preconditionFailure("duplicate name") } catch LookSaveError.duplicate {}
        let changed = SavedLook(name: look.name, preferences: DesktopPreferences(PulseRecipe.dusk.settings), id: look.id)
        let second = try store.saveLook(changed, replacing: look.id)
        precondition(SavedLook.read(second["savedLooks"]) == [changed])
        precondition(second["unknown"] as? String == "keep" && second["selectedDeviceKey"] as? String == "test-device")
        for i in 1..<SavedLook.limit { _ = try store.saveLook(SavedLook(name: "样式 \(i)", preferences: defaults), replacing: nil) }
        do { _ = try store.saveLook(SavedLook(name: "额外", preferences: defaults), replacing: nil); preconditionFailure("overflow") }
        catch LookSaveError.full {}
        _ = try store.update { $0["savedLooks"] = ["future": true] }
        let retained = try Data(contentsOf: store.file)
        do { _ = try store.saveLook(look, replacing: nil); preconditionFailure("malformed list") } catch PulseConfigurationStore.Failure.invalid {}
        let after = try Data(contentsOf: store.file)
        precondition(after == retained)
        print("PASS: adaptive colors, layout recipes, motion fallbacks, local look persistence, conflicts and unrelated settings")
    }
}
