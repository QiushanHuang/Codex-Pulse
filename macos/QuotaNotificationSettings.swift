import SwiftUI
import Security
import Combine

struct QuotaNotificationPreferences:Codable,Equatable {
    var enabled=false, fiveHour=true, weekly=true, manual=true
    var channel="push", smtpHost="", smtpPort="465", smtpTLS="ssl", smtpUser="", sender="", recipient=""
    init(_ values:[String:Any]=[:]) {
        enabled=values["enabled"] as? Bool ?? false
        fiveHour=values["fiveHour"] as? Bool ?? true
        weekly=values["weekly"] as? Bool ?? true
        manual=values["manual"] as? Bool ?? true
        channel=values["channel"] as? String == "email" ? "email":"push"
        smtpHost=values["smtpHost"] as? String ?? ""
        smtpPort=values["smtpPort"] as? String ?? "465"
        smtpTLS=values["smtpTLS"] as? String == "starttls" ? "starttls":"ssl"
        smtpUser=values["smtpUser"] as? String ?? ""
        sender=values["sender"] as? String ?? ""
        recipient=values["recipient"] as? String ?? ""
    }
    var dictionary:[String:Any] {(try? JSONSerialization.jsonObject(with:JSONEncoder().encode(self))) as? [String:Any] ?? [:]}
    func validate(_ secret:[String:String]) throws {
        if channel == "push" {
            guard let value=secret["pushURL"],let url=URLComponents(string:value),url.scheme=="https",
                  let host=url.host,!host.isEmpty,url.user==nil,url.password==nil,url.query==nil,url.fragment==nil,
                  !url.path.trimmingCharacters(in:CharacterSet(charactersIn:"/")).isEmpty else {
                throw QuotaCredentialStore.Failure.message(L("请填写完整 HTTPS Bark 推送地址（含设备密钥）。", "Enter the full HTTPS Bark URL, including your device key."))
            }
        } else {
            guard !smtpHost.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
                  let port=Int(smtpPort),(1...65535).contains(port),sender.contains("@"),recipient.contains("@"),
                  !sender.contains("\n"),!recipient.contains("\n"),!sender.contains("\r"),!recipient.contains("\r"),
                  !(secret["smtpPassword"] ?? "").isEmpty else {
                throw QuotaCredentialStore.Failure.message(L("请填写 SMTP 主机、有效端口、发件和收件邮箱及授权码。", "Enter the SMTP host, a valid port, sender and recipient addresses, and an app password."))
            }
        }
    }
}

enum QuotaCredentialStore {
    static let service="com.qiushan.codexpulse.remote-notifications"
    enum Failure:LocalizedError {
        case keychain(OSStatus), message(String)
        var errorDescription:String? {
            switch self {
            case .keychain(let code):return L("无法访问通知钥匙串（\(code)），请检查权限后重试。", "Couldn’t access the notification credentials in Keychain (\(code)). Check permissions and try again.")
            case .message(let value):return value
            }
        }
    }
    static var query:[String:Any] {[
        kSecClass as String:kSecClassGenericPassword,
        kSecAttrService as String:service,kSecAttrAccount as String:"quota"
    ]}
    static func read() throws -> [String:String] {
        var request=query
        request[kSecReturnData as String]=true
        request[kSecMatchLimit as String]=kSecMatchLimitOne
        var result:CFTypeRef?
        let code=SecItemCopyMatching(request as CFDictionary,&result)
        if code==errSecItemNotFound {return [:]}
        guard code==errSecSuccess else {throw Failure.keychain(code)}
        guard let data=result as? Data,let values=try JSONSerialization.jsonObject(with:data) as? [String:String] else {
            throw Failure.message(L("通知钥匙串数据无法读取。", "Couldn’t read the notification credentials from Keychain."))
        }
        return values
    }
    static func write(_ values:[String:String]) throws {
        let data=try JSONSerialization.data(withJSONObject:values)
        let code=SecItemUpdate(query as CFDictionary,[kSecValueData as String:data] as CFDictionary)
        if code==errSecItemNotFound {
            var request=query
            request[kSecValueData as String]=data
            request[kSecAttrAccessible as String]=kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let added=SecItemAdd(request as CFDictionary,nil)
            guard added==errSecSuccess else {throw Failure.keychain(added)}
        } else if code != errSecSuccess {throw Failure.keychain(code)}
    }
}

struct QuotaNotificationSettings:View {
    @ObservedObject var model:PulseModel
    @State private var preferences=QuotaNotificationPreferences()
    @State private var pushURL=""
    @State private var password=""
    @State private var notice:String?
    @State private var lastDelivery: (date: Date, message: String)?
    @State private var busy=false
    @State private var testChild:Process?
    @State private var visible = false
    @State private var lastStatus: PulseFileStamp?
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text(L("额度重置通知", "Quota reset notifications")).font(.headline)
                PulseInfo(title:L("额度重置通知", "Quota reset notifications"),message:L("地址密钥和邮箱授权码存入 macOS 钥匙串。Mac 联网且 Pulse 监控运行时发送；首次开启不补发旧事件。外部重置根据重置券减少及额度提前恢复识别，仅额度回升不会通知。", "Device keys and email passwords are stored in macOS Keychain. Alerts require an online Mac with Pulse monitoring active. Past events are skipped when you first enable alerts. External resets trigger an alert only when the voucher count drops and quota recovers early."))
            }
            Toggle(L("额度重置后通知手机", "Notify my phone when quota resets"),isOn:$preferences.enabled)
            Picker(L("接收方式", "Delivery method"),selection:$preferences.channel) {
                Text(L("手机推送 · Bark", "Bark push")).tag("push")
                Text(L("邮件 · SMTP", "SMTP email")).tag("email")
            }.pickerStyle(.segmented)
            HStack {
                Toggle(L("5 小时自然重置", "Scheduled 5-hour reset"),isOn:$preferences.fiveHour)
                Toggle(L("每周自然重置", "Scheduled weekly reset"),isOn:$preferences.weekly)
            }
            Toggle(L("使用重置券后通知（含 Tibo 等外部入口）", "Voucher redemptions, including resets through Tibo or other services"),isOn:$preferences.manual)
            if preferences.channel == "push" {
                LabeledContent(L("Bark 地址", "Bark URL")) {
                    SecureField(L("完整 HTTPS 地址；留空保留已保存地址", "Full HTTPS URL. Leave blank to keep the saved URL."),text:$pushURL)
                        .accessibilityLabel(L("Bark 推送地址", "Bark push URL"))
                        .help(L("从 Bark 复制含设备密钥的完整 HTTPS 地址，也可使用自建服务。", "Copy the full HTTPS URL with the device key from Bark. Self-hosted servers are supported."))
                }
            } else {
                LabeledContent(L("SMTP 主机", "SMTP host")) {
                    TextField(L("例如 smtp.example.com", "e.g. smtp.example.com"),text:$preferences.smtpHost).accessibilityLabel(L("SMTP 主机", "SMTP host"))
                }
                HStack {
                    LabeledContent(L("端口", "Port")) {
                        TextField(L("端口", "Port"),text:$preferences.smtpPort).accessibilityLabel(L("SMTP 端口", "SMTP port")).frame(width:100)
                    }
                    Picker(L("加密", "Encryption"),selection:$preferences.smtpTLS) {
                        Text("SSL / TLS").tag("ssl");Text("STARTTLS").tag("starttls")
                    }.onChange(of:preferences.smtpTLS) {_,value in preferences.smtpPort=value=="ssl" ? "465":"587"}
                }
                LabeledContent(L("登录用户名", "Username")) {
                    TextField(L("留空使用发件邮箱", "Leave blank to use the sender address"),text:$preferences.smtpUser).accessibilityLabel(L("SMTP 登录用户名", "SMTP username"))
                }
                LabeledContent(L("发件邮箱", "Sender email")) {
                    TextField(L("发件邮箱", "Sender email"),text:$preferences.sender).accessibilityLabel(L("发件邮箱", "Sender email"))
                }
                LabeledContent(L("收件邮箱", "Recipient email")) {
                    TextField(L("收件邮箱", "Recipient email"),text:$preferences.recipient).accessibilityLabel(L("收件邮箱", "Recipient email"))
                }
                LabeledContent(L("邮箱授权码", "App password")) {
                    SecureField(L("留空保留已保存值", "Leave blank to keep the saved password"),text:$password).accessibilityLabel(L("邮箱授权码或应用专用密码", "Email authorization code or app password"))
                }
            }
            HStack {
                Button(L("保存设置", "Save settings")) {save()}.buttonStyle(.borderedProminent)
                Button(L("保存并发送测试", "Save and send test")) {if save(testing:true) {test()}}
                if busy {ProgressView().controlSize(.small)}
            }.disabled(busy || model.isPreview)
            if let notice {Text(PulseL10n.message(notice)).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)}
            if let lastDelivery {
                let date = lastDelivery.date.formatted(.dateTime.locale(PulseL10n.locale).year().month().day().hour().minute())
                let message = PulseL10n.message(lastDelivery.message)
                Text(L("最近发送（\(date)）：\(message)", "Last delivery · \(date) · \(message)"))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.textFieldStyle(.roundedBorder)
        .onAppear { preferences = model.quotaNotificationPreferences }
        .background(PreviewVisibility { visible = $0 })
        .task(id: visible && (model.quotaNotificationPreferences.enabled || busy)) {
            guard visible else { return }
            refreshStatus()
            guard model.quotaNotificationPreferences.enabled || busy else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(5), tolerance: .milliseconds(500)) } catch { return }
                refreshStatus()
            }
        }
        .onChange(of: visible) { _, shown in if shown { refreshStatus() } }
    }
    @discardableResult private func save(testing:Bool=false)->Bool {
        guard !model.isPreview else { return false }
        do {
            // Disabling must remain possible when credentials are inaccessible.
            if preferences.enabled || testing || !pushURL.isEmpty || !password.isEmpty {
                var secret=try QuotaCredentialStore.read()
                let url=pushURL.trimmingCharacters(in:.whitespacesAndNewlines)
                if !url.isEmpty {secret["pushURL"]=url}
                if !password.isEmpty {secret["smtpPassword"]=password}
                if preferences.enabled || testing {try preferences.validate(secret)}
                if !url.isEmpty || !password.isEmpty {try QuotaCredentialStore.write(secret)}
            }
            var values=preferences.dictionary
            values["revision"]=UUID().uuidString
            guard model.saveQuotaNotificationSettings(values) else {notice=model.configurationNotice;return false}
            pushURL="";password=""
            notice=preferences.enabled ? L("已保存，等待下一次服务确认的额度重置。", "Saved. Waiting for the next confirmed quota reset."):L("已保存，自动通知已关闭。", "Saved. Automatic notifications are off.")
            return true
        } catch {notice=error.localizedDescription;return false}
    }
    private func refreshStatus() {
        let file=PulsePaths.data.appendingPathComponent("remote-notification-status.json")
        let stamp = PulseFileStamp(file)
        guard stamp != lastStatus else { return }
        guard stamp != nil else { lastStatus = nil; lastDelivery = nil; return }
        guard let data=try? Data(contentsOf:file),let value=(try? JSONSerialization.jsonObject(with:data)) as? [String:Any],
              let message=value["message"] as? String else{return}
        lastStatus = stamp
        let at=value["at"] as? Double ?? 0
        lastDelivery = (Date(timeIntervalSince1970: at), message)
    }
    private func test() {
        guard !busy,let resources=Bundle.main.resourceURL,
              let python=Bundle.main.infoDictionary?["PulsePython"] as? String else {notice=L("无法找到通知测试运行环境。", "Notification test runtime unavailable.");return}
        busy=true;notice=L("正在测试发送…首次访问通知钥匙串时，macOS 可能请求授权。", "Sending a test… macOS may ask for permission to access Keychain the first time.")
        let child=Process(),output=Pipe()
        child.environment = PulseLanguage.workerEnvironment
        child.executableURL=PulseRuntimePaths.resolve(python,resources:resources)
        child.currentDirectoryURL=resources.appendingPathComponent("backend")
        child.arguments=["-B","-m","codex_pulse.remote_notifications","--data-dir",PulsePaths.data.path,"--test"]
        child.standardOutput=output;child.standardError=FileHandle.nullDevice
        child.terminationHandler={_ in
            let data=output.fileHandleForReading.readDataToEndOfFile()
            let result=(try? JSONSerialization.jsonObject(with:data)) as? [String:Any]
            let message = result?["message"] as? String
            Task { @MainActor in
                busy = false
                notice = message ?? L("测试未取得结果，请检查钥匙串权限和网络。", "No test result. Check Keychain access and your connection.")
                testChild = nil
            }
        }
        testChild=child
        do {try child.run()} catch {busy=false;testChild=nil;notice=L("无法启动通知测试。", "Couldn’t start the notification test.")}
    }
}
