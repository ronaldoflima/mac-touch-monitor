import AppKit
import SwiftUI

struct Display: Identifiable {
    let id: String
    let title: String
    let bounds: CGRect
    let rotation: Int
    let matchesProfile: Bool

    init?(_ screen: NSScreen, profile: TouchProfile) {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32,
              CGDisplayIsBuiltin(number) == 0, CGDisplayIsInMirrorSet(number) == 0,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue() else { return nil }
        id = CFUUIDCreateString(nil,uuid) as String
        bounds = CGDisplayBounds(number)
        rotation = Int(CGDisplayRotation(number))
        matchesProfile = profile.matchesDisplay(vendor:CGDisplayVendorNumber(number),model:CGDisplayModelNumber(number))
        title = "\(screen.localizedName) · \(Int(bounds.width)) × \(Int(bounds.height)) @\(Int(screen.backingScaleFactor))× · \(Int(bounds.minX)), \(Int(bounds.minY))"
    }
}

final class SettingsManager: ObservableObject {
    @AppStorage("screen") var screen = ""
    @AppStorage("dx") var dx = 0.0
    @AppStorage("dy") var dy = 0.0
    @AppStorage("angle") var angle = 0
    @AppStorage("enabled") var enabled = false
    @AppStorage("zoom") var zoom = false
    @Published var swipes: SwipeBindings {
        didSet { swipes.save(to:.standard) }
    }
    @AppStorage("scrollGain") var scrollGain = 2.0
    @AppStorage("scrollInertia") var scrollInertia = true
    @AppStorage("hold") var hold = 0.6
    @Published var displays = [Display]()

    static let previousID = "local.j1touch.monitor"
    @Published private(set) var profile = TouchProfile.j1

    init() {
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey:"migrationComplete") {
            if let old = defaults.persistentDomain(forName:Self.previousID) {
                for key in ["screen","dx","dy","angle","zoom","three","four","hold"] where defaults.object(forKey:key) == nil {
                    defaults.set(old[key],forKey:key)
                }
            }
            defaults.set(true,forKey:"migrationComplete")
        }
        let legacyShortcuts: [String:SwipeAction] = [
            "Desativado": .off, "Próximo espaço": .next, "Espaço anterior": .previous
        ]
        for key in ["three","four"] {
            if let oldValue = defaults.string(forKey:key), let shortcut = legacyShortcuts[oldValue] {
                defaults.set(shortcut.rawValue,forKey:key)
            }
        }
        swipes = SwipeBindings(defaults:defaults)
        if let data = defaults.data(forKey:"profile") {
            if let saved = try? TouchProfile.load(data) { profile = saved }
            else { enabled = false; screen = "" }
        }
    }

    func select(_ newProfile: TouchProfile) {
        guard newProfile != profile else { return }
        let defaults = UserDefaults.standard
        enabled = false
        if profile == .j1 {
            defaults.set(["screen":screen, "dx":dx, "dy":dy, "angle":angle],forKey:"builtInCalibration")
        }
        let saved = newProfile == .j1 ? defaults.dictionary(forKey:"builtInCalibration") : nil
        screen = saved?["screen"] as? String ?? ""
        dx = saved?["dx"] as? Double ?? 0
        dy = saved?["dy"] as? Double ?? 0
        angle = saved?["angle"] as? Int ?? 0
        defaults.set(try? JSONEncoder().encode(newProfile),forKey:"profile")
        profile = newProfile
    }

    func refresh() {
        displays = NSScreen.screens.compactMap { Display($0,profile:profile) }
        let known = displays.filter(\.matchesProfile)
        if screen.isEmpty, known.count == 1 { screen = known[0].id }
    }

    var mapper: DisplayMapper? {
        let chosen = displays.filter { $0.id == screen }
        guard chosen.count == 1, let display = chosen.first else { return nil }
        return DisplayMapper(bounds: display.bounds,rotation:display.rotation+angle,offset:CGPoint(x:dx,y:dy),profile:profile)
    }
}
