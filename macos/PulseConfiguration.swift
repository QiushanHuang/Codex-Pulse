import Foundation
import Darwin
import CoreFoundation

enum KeyboardProvider: String, CaseIterable, Identifiable {
    case ghub, hidpp
    var id: Self { self }
    var title: String { self == .ghub ? "G HUB" : L("LIGHTSPEED 直连", "LIGHTSPEED Direct") }

    func accepts(_ key: String) -> Bool {
        let prefix = rawValue + ":"
        return key.hasPrefix(prefix) && !key.dropFirst(prefix.count).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

struct KeyboardSelection: Equatable {
    let provider: KeyboardProvider
    let key: String?

    static func read(_ config: [String: Any]) throws -> Self {
        let provider: KeyboardProvider
        if let raw = config["keyboardProvider"] {
            guard let id = raw as? String, let value = KeyboardProvider(rawValue: id) else {
                throw PulseConfigurationStore.Failure.invalid
            }
            provider = value
        } else { provider = .ghub }
        let raw = config["selectedDeviceKey"]
        if raw == nil || raw is NSNull { return Self(provider: provider, key: nil) }
        guard let key = raw as? String, provider.accepts(key) else { throw PulseConfigurationStore.Failure.invalid }
        return Self(provider: provider, key: key)
    }
}

struct PulseConfigurationStore {
    let directory:URL
    var file:URL {directory.appendingPathComponent("config.json")}
    enum Failure:LocalizedError {
        case invalid, newerVersion, lock, keyboardChanged
        var errorDescription:String? {
            switch self {
            case .invalid:return L("设置文件无法读取，已保留原文件。请在诊断中检查后重试。", "Couldn’t read settings. The original file is intact. Check Diagnostics and try again.")
            case .newerVersion:return L("设置来自更新版本，当前版本不会覆盖它。", "A newer version created these settings. Pulse won’t overwrite them.")
            case .lock:return L("暂时无法保存设置，请稍后重试。", "Couldn’t save settings. Try again shortly.")
            case .keyboardChanged:return L("键盘或连接方式已变化，请重新确认设备后再操作。", "The keyboard or connection has changed. Confirm the device and try again.")
            }
        }
    }
    func read() throws -> [String:Any] {
        guard FileManager.default.fileExists(atPath:file.path) else {return [:]}
        guard let data=try? Data(contentsOf:file),let value=(try? JSONSerialization.jsonObject(with:data)) as? [String:Any] else {throw Failure.invalid}
        if let raw=value["schemaVersion"] {
            guard let number=raw as? NSNumber,CFGetTypeID(number) != CFBooleanGetTypeID(),number.doubleValue==Double(number.intValue),number.intValue>=1 else {throw Failure.invalid}
            if number.intValue>2 {throw Failure.newerVersion}
        }
        if let raw=value["windowSettings"] {
            guard let settings=raw as? [String:Any] else {throw Failure.invalid}
            for key in ["stickyPinned","sidebarEnabled","sidebarAutoHide","sidebarShowQuota","sidebarShowReset","sidebarShowConsumption","sidebarShowSummary","sidebarShowTasks","sidebarShowTrend"] {
                if let value=settings[key] {
                    guard let number=value as? NSNumber,CFGetTypeID(number)==CFBooleanGetTypeID() else {throw Failure.invalid}
                }
            }
            for key in ["stickySize","sidebarSide","sidebarScreenID","sidebarStyle","sidebarBadge","miniClickAction"] {
                if let value=settings[key],!(value is String) {throw Failure.invalid}
            }
            for key in ["sidebarPosition","miniDiameter"] {
                if let value=settings[key] {
                    guard let number=value as? NSNumber,CFGetTypeID(number) != CFBooleanGetTypeID(),number.doubleValue.isFinite else {throw Failure.invalid}
                }
            }
            if let value=settings["sidebarTaskLimit"] {
                guard let number=value as? NSNumber,CFGetTypeID(number) != CFBooleanGetTypeID(),number.doubleValue.isFinite,number.doubleValue==Double(number.intValue) else {throw Failure.invalid}
            }
        }
        if let profiles=value["deviceProfiles"],!(profiles is [String:Any]) {throw Failure.invalid}
        if let profiles=value["deviceProfiles"] as? [String:Any] {
            for (_,raw) in profiles {
                guard let profile=raw as? [String:Any] else {throw Failure.invalid}
                if let settings=profile["lightSettings"],!(settings is [String:Any]) {throw Failure.invalid}
            }
        }
        if let settings=value["lightSettings"],!(settings is [String:Any]) {throw Failure.invalid}
        if let selected=value["selectedDeviceKey"],!(selected is NSNull),!(selected is String) {throw Failure.invalid}
        return value
    }
    private func locked<T>(_ action:() throws -> T) throws ->T {
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        let fd=Darwin.open(directory.appendingPathComponent("config.lock").path,O_CREAT|O_RDWR,0o600)
        guard fd>=0 else {throw Failure.lock}
        defer {Darwin.close(fd)}
        guard flock(fd,LOCK_EX)==0 else {throw Failure.lock}
        defer {_=flock(fd,LOCK_UN)}
        return try action()
    }
    private func write(_ config:[String:Any]) throws {
        let data=try JSONSerialization.data(withJSONObject:config,options:[.sortedKeys])
        try data.write(to:file,options:.atomic)
        try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:file.path)
    }
    @discardableResult func update(_ change:(inout [String:Any]) throws ->Void) throws ->[String:Any] {
        try locked {
            var config=try read();try change(&config);try write(config);return config
        }
    }
    @discardableResult func migrate(legacySignature:String?) throws ->[String:Any] {
        try locked {
            var config=try read()
            if config["schemaVersion"] as? Int == 2 {return config}
            if FileManager.default.fileExists(atPath:file.path) {
                let backup=directory.appendingPathComponent("config-before-v2-\(UUID().uuidString).json")
                try FileManager.default.copyItem(at:file,to:backup)
                try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:backup.path)
            }
            config["schemaVersion"]=2
            config["appearance"]=config["appearance"] as? String ?? "system"
            var profiles=config["deviceProfiles"] as? [String:Any] ?? [:]
            if let signature=legacySignature,!signature.isEmpty,config["keyboardProvider"] == nil {
                let key="ghub:"+signature
                config["selectedDeviceKey"]=key
                profiles[key]=["lightSettings":config["lightSettings"] as? [String:Any] ?? [:]]
            }
            config["deviceProfiles"]=profiles
            try write(config);return config
        }
    }
    @discardableResult func saveStickyPinned(_ pinned:Bool) throws ->[String:Any] {
        try saveWindowSettings(["stickyPinned":pinned])
    }
    @discardableResult func saveWindowSettings(_ changes:[String:Any]) throws ->[String:Any] {
        try update {config in
            var preferences=config["windowSettings"] as? [String:Any] ?? [:]
            preferences.merge(changes){_,new in new}
            config["windowSettings"]=preferences
        }
    }
    // Check the selection inside the same lock as the write. A delayed color
    // edit, preview, or enable action must never retarget another keyboard.
    @discardableResult func updateKeyboard(expected: KeyboardSelection?,
        _ change: (inout [String: Any], KeyboardSelection) throws -> Void) throws -> [String: Any] {
        try update {config in
            let current = try KeyboardSelection.read(config)
            if let expected, current != expected { throw Failure.keyboardChanged }
            try change(&config, current)
        }
    }

    private func saveProfile(_ settings: [String: Any], for key: String?, in config: inout [String: Any]) {
        guard let key else { return }
        var profiles = config["deviceProfiles"] as? [String: Any] ?? [:]
        var profile = profiles[key] as? [String: Any] ?? [:]
        profile["lightSettings"] = settings
        profiles[key] = profile
        config["deviceProfiles"] = profiles
    }

    /// A saved route remembers the selection and edits made while no device
    /// was selected. The active root fields remain compatible with G HUB builds.
    @discardableResult func switchProvider(_ next: KeyboardProvider, expected: KeyboardSelection,
        pending: [String: Any]? = nil, at: Double = Date().timeIntervalSince1970) throws -> [String: Any] {
        try updateKeyboard(expected: expected) { config, current in
            guard current.provider != next else { throw Failure.keyboardChanged }
            if let raw = config["keyboardProviderProfiles"], !(raw is [String: Any]) { throw Failure.invalid }
            var routes = config["keyboardProviderProfiles"] as? [String: Any] ?? [:]
            for provider in KeyboardProvider.allCases {
                guard let raw = routes[provider.rawValue] else { continue }
                guard let record = raw as? [String: Any] else { throw Failure.invalid }
                if let rawKey = record["selectedDeviceKey"], !(rawKey is NSNull) {
                    guard let key = rawKey as? String, provider.accepts(key) else { throw Failure.invalid }
                }
                if let value = record["lightSettings"], !(value is [String: Any]) { throw Failure.invalid }
            }
            let settings = pending ?? config["lightSettings"] as? [String: Any] ?? [:]
            saveProfile(settings, for: current.key, in: &config)
            var record = routes[current.provider.rawValue] as? [String: Any] ?? [:]
            record["selectedDeviceKey"] = current.key
            record["lightSettings"] = settings
            routes[current.provider.rawValue] = record
            let saved = routes[next.rawValue] as? [String: Any]
            let key = saved?["selectedDeviceKey"] as? String
            let profiles = config["deviceProfiles"] as? [String: Any]
            let profile = key.flatMap { profiles?[$0] as? [String: Any] }
            config["keyboardProviderProfiles"] = routes
            config["keyboardProvider"] = next.rawValue
            config["selectedDeviceKey"] = key
            config["lightSettings"] = profile?["lightSettings"] as? [String: Any]
                ?? saved?["lightSettings"] as? [String: Any] ?? settings
            config["lighting"] = false
            config.removeValue(forKey: "preview")
            config["deviceScanRequest"] = at
        }
    }

    @discardableResult func saveLightSettings(_ settings:[String:Any], expected: KeyboardSelection? = nil) throws ->[String:Any] {
        try updateKeyboard(expected: expected) { config, current in
            config["lightSettings"]=settings
            saveProfile(settings, for: current.key, in: &config)
        }
    }
    @discardableResult func selectDevice(_ key:String,defaults:[String:Any], expected: KeyboardSelection? = nil,
                                         pending: [String: Any]? = nil) throws ->[String:Any] {
        try updateKeyboard(expected: expected) { config, current in
            guard current.provider.accepts(key) else { throw Failure.invalid }
            let prior = pending ?? config["lightSettings"] as? [String: Any] ?? defaults
            saveProfile(prior, for: current.key, in: &config)
            let profiles = config["deviceProfiles"] as? [String: Any]
            let profile = profiles?[key] as? [String: Any]
            let settings = profile?["lightSettings"] as? [String: Any] ?? (current.key == nil ? prior : defaults)
            saveProfile(settings, for: key, in: &config)
            config["selectedDeviceKey"] = key
            config["lightSettings"] = settings
            if current.provider == .hidpp { config["lighting"] = false }
            config.removeValue(forKey:"preview")
        }
    }
}

extension PulseConfigurationStore {
    func saveLook(_ look: SavedLook, replacing id: String?) throws -> [String: Any] {
        try locked {
            var config = try read()
            var values = config["savedLooks"] as? [[String:Any]] ?? []
            if config["savedLooks"] != nil && !(config["savedLooks"] is [[String:Any]]) { throw Failure.invalid }
            let looks = SavedLook.read(values)
            guard looks.count == values.count, !look.name.isEmpty else { throw Failure.invalid }
            guard !looks.contains(where: { $0.id != id && $0.name == look.name }) else { throw LookSaveError.duplicate }
            if let id {
                guard let index = looks.firstIndex(where: { $0.id == id }), id == look.id else { throw LookSaveError.changed }
                values[index] = look.dictionary
            } else {
                guard values.count < SavedLook.limit else { throw LookSaveError.full }
                values.append(look.dictionary)
            }
            config["savedLooks"] = values
            try write(config)
            return config
        }
    }
}
