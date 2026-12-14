import AppKit
import ServiceManagement

final class Diagnostics: ObservableObject {
    @Published var standby = false
    @Published var status = "Starting"
    @Published var swipeStatus = ""
    @Published var sample = "Waiting for touch"
    @Published var listen = false
    @Published var access = false
    @Published var login = false
    @Published var loginError = ""
    private let trace = CommandLine.arguments.contains("--trace")
    private let deadline = ProcessInfo.processInfo.systemUptime + 900
    private var count = 0
    private var mouse = 0
    private var lastCount = -1
    private var lastTime = 0.0

    func log(_ value: String) {
        guard trace, ProcessInfo.processInfo.systemUptime < deadline else { return }
        print(value)
        fflush(stdout)
    }

    func resetSamples() {
        count = 0
        mouse = 0
        lastCount = -1
        lastTime = 0
        sample = "Waiting for touch"
    }

    func record(_ bytes: [UInt8], profile: TouchProfile, _ points: Contacts?, _ now: Double) {
        if bytes.first == profile.mouseID { mouse += 1 }
        else { count += 1 }
        let n = points?.count ?? -1
        guard n != lastCount || now-lastTime > 0.12 else { return }
        lastCount = n
        lastTime = now
        let position = points?.first.map { " → \(Int($0.value.x)), \(Int($0.value.y))" } ?? ""
        sample = "Touch \(count) · Mouse \(mouse) · \(n < 0 ? "—" : String(n)) contacts" + position
        if trace { log(sample + " " + bytes.map { String(format:"%02x",$0) }.joined()) }
    }

    func setLogin(_ on: Bool) {
        loginError = ""
        do {
            if on { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch { loginError = error.localizedDescription }
        refreshLogin()
    }

    func refreshLogin() {
        let state = SMAppService.mainApp.status
        login = state == .enabled
        if state == .requiresApproval { loginError = "Allow the app in System Settings → General → Login Items." }
    }
}
