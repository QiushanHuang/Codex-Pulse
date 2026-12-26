import Foundation

@main struct ConfigurationTests {
 static func expect(_ value:Bool,_ message:String){precondition(value,message)}
 static func main() throws {
  let directory=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
  defer {try? FileManager.default.removeItem(at:directory)}
  let file=directory.appendingPathComponent("config.json")
  let legacy:Data=Data(##"{"lighting":true,"lightSettings":{"globalBrightness":0.4,"otherColor":"#AACCFF","ambientPreset":"splash"},"menuBarSettings":{"style":"waveformQuota"},"customFutureField":42}"##.utf8)
  try legacy.write(to:file)
  let store=PulseConfigurationStore(directory:directory)
  let migrated=try store.migrate(legacySignature:"KEYBOARD.g915.serial")
  expect(migrated["schemaVersion"] as? Int == 2,"version migration")
  expect(migrated["selectedDeviceKey"] as? String == "ghub:KEYBOARD.g915.serial","only known recovery identity migrated")
  expect(migrated["lighting"] as? Bool == true,"toggle preserved")
  let profiles=migrated["deviceProfiles"] as! [String:[String:Any]]
  expect((profiles["ghub:KEYBOARD.g915.serial"]?["lightSettings"] as? [String:Any])?["otherColor"] as? String == "#AACCFF","legacy settings preserved")
  let backups=try FileManager.default.contentsOfDirectory(at:directory,includingPropertiesForKeys:nil).filter{$0.lastPathComponent.hasPrefix("config-before-v2-")}
  expect(backups.count==1,"single original backup")
  expect(try Data(contentsOf:backups[0]) == legacy,"backup preserves original bytes")
  _=try store.migrate(legacySignature:"other")
  expect(try store.read()["selectedDeviceKey"] as? String == "ghub:KEYBOARD.g915.serial","migration idempotent")
  _=try store.selectDevice("ghub:second",defaults:["otherColor":"#112233"])
  _=try store.saveLightSettings(["otherColor":"#445566"])
  _=try store.selectDevice("ghub:KEYBOARD.g915.serial",defaults:[:])
  let restored=try store.read()
  expect((restored["lightSettings"] as? [String:Any])?["otherColor"] as? String == "#AACCFF","per-device settings round trip")
  expect(restored["customFutureField"] as? Int == 42,"unknown fields retained")
  try checkProviderSwitch(store)
  let current=try Data(contentsOf:file)
  try Data("{broken".utf8).write(to:file)
  do {_=try store.update{$0["lighting"]=false};preconditionFailure("invalid JSON must reject writes")} catch {}
  expect(try Data(contentsOf:file) == Data("{broken".utf8),"invalid file left intact")
  try Data(#"{"schemaVersion":99,"lighting":true}"#.utf8).write(to:file)
  do {_=try store.update{$0["lighting"]=false};preconditionFailure("future schema must reject writes")} catch {}
  let damagedProfile=Data(#"{"schemaVersion":2,"selectedDeviceKey":"ghub:a","deviceProfiles":{"ghub:a":"damaged"}}"#.utf8)
  try damagedProfile.write(to:file)
  var rejected=false
  do {_=try store.saveLightSettings(["globalBrightness":1])} catch {rejected=true}
  expect(rejected,"damaged device profile must reject write")
  expect(try Data(contentsOf:file)==damagedProfile,"damaged profile original preserved")
  try current.write(to:file)
  _=try store.update{$0["appearance"]="light"}
  expect(try store.read()["appearance"] as? String == "light","appearance persists")
  for damaged in [#"{"sidebarEnabled":"yes"}"#, #"{"sidebarAutoHide":1}"#, #"{"stickySize":12}"#, #"{"sidebarSide":false}"#, #"{"sidebarPosition":"middle"}"#, #"{"sidebarScreenID":12}"#, #"{"sidebarStyle":false}"#, #"{"sidebarBadge":4}"#, #"{"sidebarShowQuota":"yes"}"#, #"{"sidebarShowReset":1}"#, #"{"sidebarShowConsumption":null}"#, #"{"sidebarShowSummary":12}"#, #"{"sidebarShowTasks":"no"}"#, #"{"sidebarShowTrend":0}"#, #"{"sidebarTaskLimit":true}"#, #"{"sidebarTaskLimit":2.5}"#] {
   let bytes=Data((#"{"schemaVersion":2,"windowSettings":"#+damaged+"}").utf8)
   try bytes.write(to:file)
   var rejected=false
   do {_=try store.update{$0["appearance"]="dark"}}catch{rejected=true}
   expect(rejected,"malformed desktop preferences must reject writes: \(damaged)")
   expect(try Data(contentsOf:file)==bytes,"malformed desktop preferences must be retained")
  }
  print("PASS: config migration/backup, idempotence, profile roundtrip, unknown fields, corruption/future-schema safety, appearance")
  for value in ["true", "\"small\""] {
   let bytes=Data(("{\"schemaVersion\":2,\"windowSettings\":{\"miniDiameter\":"+value+"}}").utf8)
   try bytes.write(to:file)
   var rejected=false
   do {_=try store.update{$0["appearance"]="dark"}}catch{rejected=true}
   expect(rejected,"invalid custom ring diameter must not be silently overwritten")
   expect(try Data(contentsOf:file)==bytes,"damaged ring preference retained")
  }
 }

 private static func checkProviderSwitch(_ store: PulseConfigurationStore) throws {
  let ghub = KeyboardSelection(provider: .ghub, key: "ghub:KEYBOARD.g915.serial")
  let firstDirect = KeyboardSelection(provider: .hidpp, key: nil)
  let direct = KeyboardSelection(provider: .hidpp, key: "hidpp:test-device")
  let before = try store.read()
  expect(try KeyboardSelection.read(before) == ghub, "legacy configuration defaults to G HUB")
  _ = try store.update { $0["preview"] = ["scene": "running"] }
  let switched = try store.switchProvider(.hidpp, expected: ghub, pending: ["globalBrightness": 0.35], at: 10)
  expect(try KeyboardSelection.read(switched) == firstDirect, "direct selection requires explicit user action")
  expect(switched["lighting"] as? Bool == false && switched["preview"] == nil, "switch disables lights and clears preview")
  expect(switched["deviceScanRequest"] as? Double == 10, "new provider requires fresh inventory")
  expect((switched["lightSettings"] as? [String:Any])?["globalBrightness"] as? Double == 0.35, "first direct selection inherits the latest edits")
  _ = try store.saveLightSettings(["globalBrightness": 0.25], expected: firstDirect)
  _ = try store.switchProvider(.ghub, expected: firstDirect, at: 11)
  let pending = try store.switchProvider(.hidpp, expected: ghub, at: 12)
  expect((pending["lightSettings"] as? [String:Any])?["globalBrightness"] as? Double == 0.25, "offline direct edits persist before selection")
  _ = try store.selectDevice(direct.key!, defaults: [:], expected: firstDirect)
  _ = try store.saveLightSettings(["globalBrightness": 0.85], expected: direct)
  _ = try store.update { $0["lighting"] = true; $0["preview"] = ["scene": "running"] }
  let returned = try store.switchProvider(.ghub, expected: direct, at: 13)
  expect(try KeyboardSelection.read(returned) == ghub, "G HUB selection restored")
  expect((returned["lightSettings"] as? [String:Any])?["globalBrightness"] as? Double == 0.35, "G HUB edits isolated")
  expect(returned["customFutureField"] as? Int == 42 && returned["lighting"] as? Bool == false && returned["preview"] == nil, "only lighting context changes")
  let resumed = try store.switchProvider(.hidpp, expected: ghub, at: 14)
  expect(try KeyboardSelection.read(resumed) == direct, "previous direct keyboard restored")
  expect((resumed["lightSettings"] as? [String:Any])?["globalBrightness"] as? Double == 0.85 && resumed["lighting"] as? Bool == false, "restored direct settings do not arm lights")
  let priorBytes = try Data(contentsOf: store.file)
  do { _ = try store.selectDevice(ghub.key!, defaults: [:]); preconditionFailure("wrong prefix") } catch {}
  do { _ = try store.selectDevice("hidpp:", defaults: [:]); preconditionFailure("empty key") } catch {}
  do { _ = try store.saveLightSettings(["globalBrightness": 0.1], expected: ghub); preconditionFailure("stale write") } catch {}
  do { _ = try store.switchProvider(.ghub, expected: firstDirect, at: 15); preconditionFailure("stale switch") } catch {}
  expect(try Data(contentsOf: store.file) == priorBytes, "failed writes retain the entire previous configuration")
  for invalid in [#"{"keyboardProvider":"unknown"}"#, #"{"keyboardProvider":"hidpp","selectedDeviceKey":"ghub:x"}"#,
                  #"{"keyboardProviderProfiles":{"hidpp":{"selectedDeviceKey":"ghub:x"}}}"#,
                  #"{"keyboardProviderProfiles":{"ghub":{"lightSettings":"not-an-object"}}}"#] {
   let data = Data(invalid.utf8)
   try data.write(to: store.file)
   do { _ = try store.switchProvider(.ghub, expected: direct, at: 15); preconditionFailure("invalid saved route") } catch {}
   expect(try Data(contentsOf: store.file) == data, "invalid provider records must not be rewritten")
  }
  try priorBytes.write(to: store.file)
 }
}
