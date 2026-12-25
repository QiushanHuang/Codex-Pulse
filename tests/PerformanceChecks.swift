import AppKit
import Combine
import Foundation

#if PULSE_DESKTOP_PREVIEW
/// Counts invalidations and measures work done on the main thread. Never opens the production store.
@MainActor enum PerformanceChecks {
    static func run() throws {
        let directory = PulsePaths.data
        let store = PulseConfigurationStore(directory: directory)
        _ = try store.migrate(legacySignature: nil)
        _ = try store.saveWindowSettings(["stickySize": "mini", "miniDiameter": 96])
        var snapshot = WorkbenchChecks.sample()
        let file = directory.appendingPathComponent("snapshot.json")
        func writeSample() throws {
            try JSONEncoder().encode(snapshot).write(to: file, options: .atomic)
        }
        try writeSample()
        let model = PulseModel(startMonitoring: false, configurationDirectory: directory)
        precondition(model.snapshot.tasks.count == snapshot.tasks.count)
        let now = Date(timeIntervalSince1970: snapshot.generatedAt)
        var publications = 0
        let subscriber = model.objectWillChange.sink { publications += 1 }
        defer { subscriber.cancel() }

        // Warm up Foundation, AppKit, and the file cache before taking measurements.
        model.refresh()
        publications = 0
        measure("unchanged_refresh_100") {
            for _ in 0..<100 { model.refresh() }
            return model.snapshot.tasks.count
        }
        print("unchanged_refresh_publications \(publications)")
        publications = 0
        for _ in 0..<30 {
            snapshot.generatedAt += 0.001
            try writeSample()
            model.refresh()
            precondition(model.snapshot.generatedAt == snapshot.generatedAt)
        }
        print("heartbeat_publications \(publications)")
        let usage = snapshot.usage
        measure("account_56days_x100") {
            var result = 0
            for _ in 0..<100 {
                result += UsagePeriod.daily.rows(usage: usage, now: now)[0].tokens ?? 0
                result += UsagePeriod.weekly.rows(usage: usage, now: now)[0].tokens ?? 0
                result += SidebarTokenTotals(usage: usage, now: now).tokens(for: .month) ?? 0
            }
            return result
        }
        let keys = (0..<110).map(String.init)
        let frame = (0..<110).map { $0 * 150_000 }
        let data: [String: Any] = ["active": true, "startedAt": 1, "frameSeconds": 0.15,
                                    "keys": keys, "frames": [frame, Array(frame.reversed())]]
        let plan = try JSONDecoder().decode(LightingPreviewData.self, from: JSONSerialization.data(withJSONObject: data))
        measure("keyboard_110keys_x1000") {
            var sum = 0.0
            for frame in 0..<1_000 {
                let time = 1.0 + Double(frame) / 15
                for key in keys { sum += plan.rgb(key, at: time).0 }
            }
            return Int(sum.rounded())
        }
        // Count file replacements, not calls to save. Each completed atomic write changes the inode.
        func inode() throws -> UInt64 {
            let attributes = try FileManager.default.attributesOfItem(atPath: store.file.path)
            return (attributes[.systemFileNumber] as! NSNumber).uint64Value
        }
        var previous = try inode(), replacements = 0
        publications = 0
        for value in 41...160 {
            model.previewDesktopSettings(["miniDiameter": Double(value)])
            precondition(model.desktopPreferences.miniDiameter == Double(value))
            let id = try inode()
            if id != previous { replacements += 1; previous = id }
        }
        model.flushDesktopSettings()
        if try inode() != previous { replacements += 1 }
        let saved = try store.read()["windowSettings"] as? [String: Any]
        precondition(saved?["miniDiameter"] as? Int == 160)
        print("slider_120_samples_replacements \(replacements) publications \(publications)")
    }

    private static func measure(_ name: String, _ run: () -> Int) {
        let check = run()
        let results = (0..<5).map { _ -> Double in
            let start = ProcessInfo.processInfo.systemUptime
            let actual = run()
            precondition(actual == check)
            return (ProcessInfo.processInfo.systemUptime - start) * 1000
        }.sorted()
        print("\(name) median_ms \(String(format: "%.3f", results[2])) checksum \(check)")
    }
}
#endif
