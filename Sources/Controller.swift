import AppKit

final class Controller {
    let settings = SettingsManager()
    let diagnostics = Diagnostics()
    let hid = HIDDeviceManager()
    private var selector = ReportSelector()
    private var parser = HIDReportParser()
    private let injector = EventInjector()
    private let desktop = DesktopActions()
    private var machine = TouchStateMachine()
    private var timer: Timer?
    private var scrollTimer: Timer?
    private var permissionTimer: Timer?
    private var blocked = false
    private var touching = false
    private var now: Double { ProcessInfo.processInfo.systemUptime }

    init() {
        desktop.status = { [weak self] message in
            self?.diagnostics.swipeStatus = message
            self?.diagnostics.log(message)
        }
        hid.feature = diagnostics.log
        hid.changed = { [weak self] value in
            guard let self else { return }
            self.cancel()
            self.selector = ReportSelector(profile:self.settings.profile)
            self.diagnostics.status = value
            self.diagnostics.log(value)
        }
        hid.input = { [weak self] bytes in self?.report(bytes) }
    }

    enum Permission: String {
        case input = "Privacy_ListenEvent"
        case accessibility = "Privacy_Accessibility"
    }

    func openSettings(_ permission: Permission) {
        switch permission {
        case .input:
            if !CGPreflightListenEventAccess() { _ = CGRequestListenEventAccess() }
        case .accessibility:
            if !AXIsProcessTrusted() {
                _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt":true] as CFDictionary)
            }
        }
        let workspace = NSWorkspace.shared
        for pane in ["com.apple.settings.PrivacySecurity.extension", "com.apple.preference.security"] {
            if let url = URL(string:"x-apple.systempreferences:\(pane)?\(permission.rawValue)"),
               workspace.open(url) {
                diagnostics.log("Settings · " + permission.rawValue)
                return
            }
        }
        diagnostics.status = "Open System Settings → Privacy & Security"
    }

    func refresh() {
        permissionTimer?.invalidate()
        cancel()
        hid.stop()
        settings.refresh()
        parser = HIDReportParser(profile:settings.profile)
        diagnostics.resetSamples()
        diagnostics.refreshLogin()
        diagnostics.listen = CGPreflightListenEventAccess()
        diagnostics.access = AXIsProcessTrusted()
        diagnostics.log("listen=\(diagnostics.listen) ax=\(diagnostics.access) display=\(String(describing:settings.mapper?.bounds)) enabled=\(settings.enabled)")
        if !diagnostics.listen || !diagnostics.access {
            permissionTimer = Timer.scheduledTimer(withTimeInterval:2,repeats:true) { [weak self] _ in
                guard let self else { return }
                if self.diagnostics.listen != CGPreflightListenEventAccess() || self.diagnostics.access != AXIsProcessTrusted() {
                    self.refresh()
                }
            }
            permissionTimer?.tolerance = 0.5
        }
        diagnostics.standby = !NSRunningApplication.runningApplications(withBundleIdentifier:SettingsManager.previousID).isEmpty
        if diagnostics.standby {
            diagnostics.status = "Standby · J1Touch is running"
            diagnostics.log("Standby · HID closed")
            return
        }
        guard settings.mapper != nil else { diagnostics.status = "Choose an external display with mirroring off"; return }
        guard diagnostics.listen else { diagnostics.status = "Allow Input Monitoring"; return }
        hid.start(settings.profile)
    }

    func stop() {
        permissionTimer?.invalidate()
        cancel()
        hid.stop()
    }

    func cancel() {
        timer?.invalidate()
        scrollTimer?.invalidate()
        scrollTimer = nil
        desktop.cancel()
        injector.send(machine.cancel())
        blocked = touching
    }

    private func report(_ bytes: [UInt8]) {
        guard let mapper = settings.mapper else { return }
        let time = now
        let points = parser.parse(bytes)?.mapValues(mapper.map)
        diagnostics.record(bytes,profile:settings.profile,points,time)
        let wasMouse = !selector.digitizer
        guard selector.accepts(bytes[0], contacts:points) else { return }
        if wasMouse && selector.digitizer && touching { cancel() }
        guard let points else { cancel(); blocked = true; return }
        touching = !points.isEmpty
        if blocked { blocked = touching; return }
        guard settings.enabled, diagnostics.access else { return }
        if machine.phase == .idle {
            guard touching else { return }
            guard AXIsProcessTrusted() else { refresh(); return }
            machine.hold = settings.hold
            machine.interval = NSEvent.doubleClickInterval
            machine.maxGain = settings.scrollGain
            machine.inertia = settings.scrollInertia
            machine.zoom = settings.zoom
        }
        let old = machine.phase
        inject(machine.update(points,at:time))
        if machine.coasting {
            startMomentum()
        } else {
            scrollTimer?.invalidate()
            scrollTimer = nil
        }
        if machine.phase != .pending {
            timer?.invalidate()
        } else if old != .pending {
            let timer = Timer(timeInterval:machine.hold+0.01,repeats:false) { [weak self] _ in
                guard let self else { return }
                self.inject(self.machine.tick(self.now))
            }
            self.timer = timer
            RunLoop.main.add(timer,forMode:.common)
        }
    }

    private func startMomentum() {
        guard scrollTimer == nil else { return }
        let target = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let timer = Timer(timeInterval:1.0/60, repeats:true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            guard self.settings.enabled, self.settings.scrollInertia,
                  NSWorkspace.shared.frontmostApplication?.processIdentifier == target else {
                self.cancel()
                return
            }
            self.inject(self.machine.advanceScroll(at:self.now))
            if !self.machine.coasting {
                timer.invalidate()
                self.scrollTimer = nil
            }
        }
        scrollTimer = timer
        RunLoop.main.add(timer,forMode:.common)
    }

    private func inject(_ actions: [Action]) {
        if !actions.isEmpty { diagnostics.log(String(describing:actions)) }
        if case let .swipe(count,direction,point) = actions.first {
            let action = settings.swipes[count,direction]
            desktop.perform(action, at:point, label:"\(count) fingers · \(direction.rawValue) · \(action.rawValue)")
        } else {
            injector.send(actions)
        }
    }
}
