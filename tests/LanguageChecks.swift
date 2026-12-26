import AppKit
import SwiftUI
import Observation

/// Native preview only. Never opens a user profile, changes a device or sends a notification.
@MainActor enum LanguageChecks {
    static func run(in output: URL) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PulseConfigurationStore(directory: root)
        _ = try store.update {
            $0["language"] = "zh-Hans"
            $0["windowSettings"] = ["palette":"indigo", "stickySize":"mini"]
            $0["testSentinel"] = "保留 Custom name"
        }
        let model = PulseModel(startMonitoring: false, configurationDirectory: root)
        model.snapshot = WorkbenchChecks.sample()
        model.running = true
        model.route = .tasks
        let original = model.snapshot
        let prefs = model.desktopPreferences
        let ids = AmbientCatalog.shared.presets.map(\.id)
        let chineseNames = AmbientCatalog.shared.presets.map(\.name)
        func select(_ language: PulseLanguage) {
            let menu = model.statusBar!.makeMenu()
            let options = menu.items.first { $0.identifier?.rawValue == "pulse.language" }!.submenu!.items
            let choice = options.first { $0.representedObject as? String == language.rawValue }!
            precondition(NSApp.sendAction(choice.action!, to: choice.target, from: choice))
            precondition(model.language == language && PulseLanguage.saved(in: root) == language)
            precondition(model.snapshot == original && model.desktopPreferences == prefs && model.route == .tasks)
        }
        let tracker = ChangeFlag()
        let firstTitle = withObservationTracking { WorkbenchRoute.tasks.title } onChange: { tracker.changed = true }
        select(.english)
        precondition(firstTitle == "任务" && tracker.changed && WorkbenchRoute.tasks.title == "Tasks")
        let titles = model.statusBar!.makeMenu().items.map(\.title)
        precondition(titles.contains("Language") && titles.contains("Settings…"))
        precondition(original.tasks.first?.title == model.snapshot.tasks.first?.title)
        precondition(original.primary?.displayLabel == "Weekly" && original.primary?.label == "每周")
        precondition(model.sidebar!.makeContextMenu().items.contains { $0.title.contains("Sidebar") })
        let ambient = AmbientCatalog.shared
        let isEnglish: (String) -> Bool = { !$0.isEmpty && $0.range(of:"[一-鿿]", options:.regularExpression) == nil }
        precondition(ambient.presets.count == 48 && ambient.presets.map(\.id) == ids)
        precondition(ambient.presets.allSatisfy { isEnglish($0.name) && isEnglish($0.description) })
        precondition(ambient.palettes.values.allSatisfy { isEnglish($0.name) })
        precondition(ambient.profiles.values.allSatisfy { isEnglish($0.name) })
        precondition(ambient.zones.allSatisfy { isEnglish($0.name) })
        precondition(ambient.filtered(category:"all",query:chineseNames[0]).contains { $0.id == ids[0] })
        let saved = try store.read()
        precondition(saved["testSentinel"] as? String == "保留 Custom name")
        select(.system)
        precondition(PulseL10n.english == (PulseLanguage.system.resolved(preferred: Locale.preferredLanguages) == .english))
        select(.chinese)
        precondition(ambient.presets.map(\.name) == chineseNames)
        precondition(model.statusBar!.makeMenu().items.contains { $0.title == "设置…" })
        print("PASS: language menu round trip, saved choice, automatic resolution, UI observation, keyboard catalog and preservation")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories:true)
        model.running = false
        let demo = DesktopFixture.model()
        for language in [PulseLanguage.english, .chinese] {
            demo.setLanguage(language)
            let key = language == .english ? "en" : "zh"
            for mode in [ColorScheme.light,.dark] {
                let name = mode == .light ? "light" : "dark"
                demo.setAppearance(mode == .light ? .light : .dark)
                demo.route = .overview
                demo.snapshot = WorkbenchChecks.sample()
                try DesktopSurfaceChecks.render(Dashboard(model:demo).frame(width:1280,height:820),scheme:mode,
                    to:output.appendingPathComponent("overview-\(name)-\(key).png"))
            }
            demo.setAppearance(.dark)
            demo.saveDesktopSettings(["overviewLayout": OverviewLayout.quotaFirst.rawValue])
            try DesktopSurfaceChecks.render(Dashboard(model:demo).frame(width:1120,height:760),scheme:.dark,
                to:output.appendingPathComponent("quota-first-dark-\(key).png"))
            demo.saveDesktopSettings(["overviewLayout": OverviewLayout.balanced.rawValue])
            try DesktopSurfaceChecks.render(QuotaPrecisionPanel(model:demo, close:{}).background(Color(nsColor:.windowBackgroundColor)),
                scheme:.dark, to:output.appendingPathComponent("quota-precision-\(key).png"))
            for variant in [StickySize.mini, .strip] {
                try DesktopSurfaceChecks.render(StickyCardContent(snapshot:demo.snapshot, size:variant)
                    .frame(width:variant.contentSize.width,height:variant.contentSize.height)
                    .desktopAppearance(demo.desktopPreferences, quota:.sticky), scheme:.dark,
                    to:output.appendingPathComponent("sticky-\(variant.rawValue)-dark-\(key).png"))
            }
            for page in WorkbenchRoute.allCases {
                demo.route = page
                demo.snapshot = WorkbenchChecks.sample()
                try DesktopSurfaceChecks.render(Dashboard(model:demo).frame(width:1024,height:640), scheme:.dark,
                    to:output.appendingPathComponent("\(page.rawValue)-\(key).png"))
            }
            for category in SettingsCategory.allCases {
                demo.settingsCategory = category
                try DesktopSurfaceChecks.render(PulseSettings(model:demo).frame(width:920,height:700), scheme:.dark,
                    to:output.appendingPathComponent("settings-\(category.rawValue)-\(key).png"))
            }
            for tab in [DesktopSettingsTab.material, .sidebar, .position] {
                demo.settingsCategory = .desktop
                demo.desktopTab = tab
                try DesktopSurfaceChecks.render(PulseSettings(model:demo).frame(width:830,height:615), scheme:.dark,
                    to:output.appendingPathComponent("desktop-\(tab == .material ? "material" : tab == .sidebar ? "sidebar" : "position")-\(key).png"))
            }
            demo.desktopTab = .sticky
            demo.setAppearance(.light)
            demo.settingsCategory = .appearance
            try DesktopSurfaceChecks.render(PulseSettings(model:demo).frame(width:960,height:740), scheme:.light,
                to:output.appendingPathComponent("appearance-light-\(key).png"))
            demo.route = .studio
            try DesktopSurfaceChecks.render(Dashboard(model:demo).frame(width:1280,height:820), scheme:.light,
                to:output.appendingPathComponent("lighting-studio-light-\(key).png"))
            demo.setAppearance(.dark)
            let cards = VStack(spacing: 16) {
                StickyCardContent(snapshot:demo.snapshot, size:.strip)
                HStack(spacing:16) {
                    StickyCardContent(snapshot:demo.snapshot, size:.mini)
                    StickyCardContent(snapshot:demo.snapshot, size:.compact)
                }
                SidebarDetailContent(snapshot:demo.snapshot, running:true, style:.solid,
                                     content:demo.desktopPreferences.sidebarContent).frame(width:376,height:510)
            }.padding(16).background(Color.black).desktopAppearance(demo.desktopPreferences,quota:.sticky)
            try DesktopSurfaceChecks.render(cards,scheme:.dark,to:output.appendingPathComponent("cards-\(key).png"))
        }
        print("PASS: rendered native English and Chinese workbench, settings, dropdowns and sticky cards")
    }

    private final class ChangeFlag: @unchecked Sendable { var changed = false }
}
