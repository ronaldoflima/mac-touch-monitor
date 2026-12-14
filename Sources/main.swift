import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct Panel: View {
    let controller: Controller
    @ObservedObject var prefs: SettingsManager
    @ObservedObject var info: Diagnostics

    func selectProfile(_ profile: TouchProfile) {
        guard profile != prefs.profile else { return }
        controller.stop()
        prefs.select(profile)
        controller.refresh()
    }

    func importProfile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let file = try FileHandle(forReadingFrom:url)
            defer { try? file.close() }
            guard let data = try file.read(upToCount:65537), data.count <= 65536 else {
                throw CocoaError(.fileReadCorruptFile)
            }
            selectProfile(try TouchProfile.load(data))
        } catch {
            let alert = NSAlert()
            alert.messageText = "Unsupported profile"
            alert.informativeText = "Check the fields and report layout in the README. Your current profile is unchanged."
            alert.runModal()
        }
    }

    func swipePicker(_ count: Int, _ direction: SwipeDirection) -> some View {
        Picker("\(count) fingers \(direction.rawValue)",selection:Binding(
            get: { prefs.swipes[count,direction] },
            set: { prefs.swipes[count,direction] = $0 }
        )) {
            ForEach(SwipeAction.allCases,id:\.self) { Text($0.rawValue).tag($0) }
        }.labelsHidden().frame(maxWidth:.infinity)
    }

    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Image(systemName:"hand.tap.fill").font(.title).foregroundStyle(.tint)
                VStack(alignment:.leading) {
                    Text("Mac Touch Monitor").font(.title2.bold())
                    Text(info.status).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("Enable touch",isOn:$prefs.enabled).toggleStyle(.switch)
                    .disabled(info.standby || !info.access || !info.listen || prefs.mapper == nil)
                    .onChange(of:prefs.enabled) { _ in controller.cancel() }
            }
            Text(!info.standby && prefs.enabled && info.access && info.listen && prefs.mapper != nil ? "Touch enabled" : "Diagnostics · Event injection off").font(.headline)
            Text(info.sample).monospacedDigit()
            HStack {
                Button { controller.openSettings(.input) } label: {
                    Label("Input Monitoring",systemImage:info.listen ? "checkmark.circle.fill":"arrow.up.forward.square")
                }
                Button { controller.openSettings(.accessibility) } label: {
                    Label("Accessibility",systemImage:info.access ? "checkmark.circle.fill":"arrow.up.forward.square")
                }
                Spacer()
                Button("Reconnect") { controller.refresh() }
            }
            if !info.listen || !info.access {
                HStack {
                    Text("If the app is missing from Settings, drag it from Finder into the permissions list.").font(.caption)
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                    }
                }
            }
            Divider()
            HStack {
                Text("Profile").foregroundStyle(.secondary)
                Text(prefs.profile.name).lineLimit(1)
                Spacer()
                if prefs.profile != .j1 {
                    Button("Use default profile") { selectProfile(.j1) }
                }
                Button("Import JSON…") { importProfile() }
            }
            if info.standby {
                Text("J1Touch still controls this display. Quit J1Touch and click Reconnect to switch.").font(.caption)
            }
            Picker("Target display",selection:$prefs.screen) {
                if prefs.mapper == nil { Text("No display selected").tag(prefs.screen) }
                ForEach(prefs.displays) { display in Text(display.title).tag(display.id) }
            }.onChange(of:prefs.screen) { _ in controller.refresh() }
            TabView {
                Form {
                    Picker("Rotation adjustment",selection:$prefs.angle) {
                        ForEach([0,90,180,270],id:\.self) { Text("\($0)°").tag($0) }
                    }.pickerStyle(.segmented)
                    Slider(value:$prefs.dx,in:-150...150,step:1) { Text("X  \(Int(prefs.dx)) pt") }
                    Slider(value:$prefs.dy,in:-150...150,step:1) { Text("Y  \(Int(prefs.dy)) pt") }
                    Button("Reset calibration") { prefs.dx = 0; prefs.dy = 0; prefs.angle = 0 }
                }.padding().tabItem { Text("Calibration") }
                Form {
                    Slider(value:$prefs.scrollGain,in:1...3,step:0.25) {
                        Text("Maximum gain  \(prefs.scrollGain,specifier: "%.2f")×")
                    }
                    Toggle("Keep scrolling after lift-off",isOn:$prefs.scrollInertia)
                        .onChange(of:prefs.scrollInertia) { _ in controller.cancel() }
                    Text("Slow movements stay precise. Touch the screen to stop scrolling.").font(.caption)
                    Button("Restore defaults") { prefs.scrollGain = 2; prefs.scrollInertia = true }
                }.padding().tabItem { Text("Scroll") }
                Form {
                    Slider(value:$prefs.hold,in:0.35...1.2,step:0.05) { Text("Right-click delay  \(Int((prefs.hold*1000).rounded())) ms") }
                    Toggle("Pinch to zoom with ⌘+ and ⌘− in the active app",isOn:$prefs.zoom)
                }.padding().tabItem { Text("Gestures") }
                VStack(spacing:8) {
                    Grid(alignment:.leading,horizontalSpacing:12,verticalSpacing:5) {
                        GridRow {
                            Text("Swipe")
                            Text("3 fingers")
                            Text("4+ fingers")
                        }.font(.headline)
                        ForEach(SwipeDirection.allCases,id:\.self) { direction in
                            GridRow {
                                Text(direction.rawValue)
                                swipePicker(3,direction)
                                swipePicker(4,direction)
                            }
                        }
                    }
                    HStack {
                        Text("Move 65 points along one axis.").font(.caption)
                        Spacer()
                        Button("Restore defaults") { prefs.swipes.reset() }
                    }
                }.padding(12).tabItem { Text("Swipes") }
            }.frame(height:232)
            if !info.swipeStatus.isEmpty {
                Text(info.swipeStatus).font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Toggle("Open at login",isOn:Binding(get:{ info.login },set:info.setLogin))
                Spacer()
                Button("Quit Mac Touch Monitor") { NSApp.terminate(nil) }
            }
            if !info.loginError.isEmpty { Text(info.loginError).font(.caption) }
        }.padding(20).frame(width:540)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let controller = Controller()
    var item: NSStatusItem!
    var window: NSWindow!

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName:"display",accessibilityDescription:"Mac Touch Monitor")
        item.button?.toolTip = "Mac Touch Monitor"
        item.button?.target = self
        item.button?.action = #selector(show)
        window = NSWindow(contentViewController:NSHostingController(rootView:Panel(controller:controller,prefs:controller.settings,info:controller.diagnostics)))
        window.title = "Mac Touch Monitor"
        window.styleMask = [.titled,.closable,.miniaturizable]
        window.isReleasedWhenClosed = false
        window.center()
        NotificationCenter.default.addObserver(self,selector:#selector(reconnect),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self,selector:#selector(reconnect),name:NSWorkspace.didWakeNotification,object:nil)
        center.addObserver(self,selector:#selector(suspend),name:NSWorkspace.willSleepNotification,object:nil)
        center.addObserver(self,selector:#selector(otherAppStarted(_:)),name:NSWorkspace.didLaunchApplicationNotification,object:nil)
        controller.refresh()
        if controller.diagnostics.standby || !controller.settings.enabled || !controller.diagnostics.listen || !controller.diagnostics.access {
            show()
            if !controller.diagnostics.standby && !controller.diagnostics.listen { _ = CGRequestListenEventAccess() }
        }
    }

    @objc func otherAppStarted(_ note: Notification) {
        if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
           app.bundleIdentifier == SettingsManager.previousID { controller.refresh() }
    }
    @objc func suspend() { controller.stop() }
    @objc func reconnect() { controller.refresh() }
    @objc func show() {
        NSApp.activate(ignoringOtherApps:true)
        window.makeKeyAndOrderFront(nil)
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }
    func applicationWillTerminate(_ notification: Notification) { controller.stop() }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
