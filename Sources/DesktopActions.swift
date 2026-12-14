import AppKit
import ApplicationServices

final class DesktopActions {
    var status: (String) -> Void = { _ in }
    private var pending: Task<Void,Never>?

    func cancel() {
        pending?.cancel()
        pending = nil
    }

    func perform(_ action: SwipeAction, at point: CGPoint, label: String) {
        cancel()
        status(label)
        guard action != .off else { return }
        guard let launcher = NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.apple.exposelauncher") else {
            status(label + " · Mission Control not found")
            return
        }
        pending = Task { @MainActor [weak self] in
            do {
                guard !Task.isCancelled else { return }
                switch action {
                case .overview, .desktop, .windows:
                    let config = NSWorkspace.OpenConfiguration()
                    if action == .windows { config.arguments = ["2"] }
                    if action == .desktop { config.arguments = ["1"] }
                    _ = try await NSWorkspace.shared.openApplication(at:launcher,configuration:config)
                case .previous, .next:
                    guard let target = SpaceTarget(point:point) else {
                        self?.status(label + " · Display unavailable")
                        return
                    }
                    guard let layout = target.layout else {
                        self?.status(label + " · Space layout unavailable")
                        return
                    }
                    guard let index = layout.neighbor(action) else {
                        self?.status(label + " · No adjacent Space on this display")
                        return
                    }
                    let alreadyOpen = await target.isOpen()
                    try Task.checkCancellation()
                    if !alreadyOpen {
                        _ = try await NSWorkspace.shared.openApplication(at:launcher,configuration:.init())
                    }
                    for _ in 0..<12 {
                        try await Task.sleep(nanoseconds:80_000_000)
                        let result = await target.select(index, layout:layout)
                        if let result {
                            try Task.checkCancellation()
                            guard result else {
                                self?.status(label + " · Could not select Space")
                                return
                            }
                            for _ in 0..<12 {
                                try await Task.sleep(nanoseconds:100_000_000)
                                if target.layout?.current == index {
                                    self?.status(label + " · Space selected")
                                    return
                                }
                            }
                            self?.status(label + " · Space change not confirmed")
                            return
                        }
                    }
                    self?.status(label + " · Select a Space in Mission Control")
                case .off: break
                }
            } catch is CancellationError {
                return
            } catch {
                if !Task.isCancelled { self?.status(label + " · Could not open Mission Control") }
            }
        }
    }
}

private struct SpaceTarget {
    let displayID: CGDirectDisplayID
    let uuid: String
    let bounds: CGRect
    let owners: [pid_t]

    init?(point: CGPoint) {
        var id: CGDirectDisplayID = 0
        var count: UInt32 = 0
        guard CGGetDisplaysWithPoint(point,1,&id,&count) == .success, count == 1,
              let display = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return nil }
        displayID = id
        uuid = CFUUIDCreateString(nil,display) as String
        bounds = CGDisplayBounds(id)
        owners = ["com.apple.WindowManager","com.apple.dock"].compactMap {
            NSRunningApplication.runningApplications(withBundleIdentifier:$0).first?.processIdentifier
        }
    }

    var layout: SpaceLayout? {
        let domain = UserDefaults.standard.persistentDomain(forName:"com.apple.spaces")
        guard let config = domain?["SpacesDisplayConfiguration"] as? [String:Any],
              let data = config["Management Data"] as? [String:Any],
              let monitors = data["Monitors"] as? [[String:Any]] else { return nil }
        return SpaceLayout(monitors:monitors,display:uuid,isMain:CGDisplayIsMain(displayID) != 0)
    }

    private func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element,name as CFString,&result) == .success else { return nil }
        return result
    }

    private func children(_ element: AXUIElement) -> [AXUIElement] {
        attribute(element,kAXChildrenAttribute) as? [AXUIElement] ?? []
    }

    private func identifier(_ element: AXUIElement) -> String? {
        attribute(element,kAXIdentifierAttribute) as? String
    }

    private func displayGroup() -> AXUIElement? {
        for pid in owners {
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app,0.15)
            let root = children(app)
            let nested = root.filter { identifier($0) == "mc" }.flatMap(children)
            if let display = (root + nested).first(where:{ identifier($0) == "mc.display" && matches($0) }) {
                return display
            }
        }
        return nil
    }

    private func matches(_ group: AXUIElement) -> Bool {
        if let id = attribute(group,"AXDisplayID") as? UInt32, id != 0 { return id == displayID }
        guard let position = attribute(group,kAXPositionAttribute), CFGetTypeID(position) == AXValueGetTypeID(),
              let size = attribute(group,kAXSizeAttribute), CFGetTypeID(size) == AXValueGetTypeID() else { return false }
        var frame = CGRect.zero
        guard AXValueGetValue(position as! AXValue,.cgPoint,&frame.origin),
              AXValueGetValue(size as! AXValue,.cgSize,&frame.size) else { return false }
        return frame.equalTo(bounds)
    }

    func isOpen() async -> Bool { displayGroup() != nil }

    func select(_ index: Int, layout expected: SpaceLayout) async -> Bool? {
        guard let display = displayGroup(),
              let spaces = children(display).first(where:{ identifier($0) == "mc.spaces" }),
              let list = children(spaces).first(where:{ identifier($0) == "mc.spaces.list" }) else { return nil }
        let buttons = children(list).filter { attribute($0,kAXRoleAttribute) as? String == kAXButtonRole }
        guard buttons.count == expected.count, buttons.indices.contains(index) else { return nil }
        guard let current = layout, current.count == expected.count, current.current == expected.current,
              !Task.isCancelled else { return false }
        return AXUIElementPerformAction(buttons[index],kAXPressAction as CFString) == .success
    }
}
