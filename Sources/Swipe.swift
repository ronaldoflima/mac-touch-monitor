import Foundation
import CoreGraphics

enum SwipeDirection: String, CaseIterable {
    case up = "Up"
    case down = "Down"
    case left = "Left"
    case right = "Right"

    init?(dx: CGFloat, dy: CGFloat) {
        let x = abs(dx), y = abs(dy)
        guard max(x,y) >= 65, max(x,y) >= 1.25 * min(x,y) else { return nil }
        if x > y {
            self = dx < 0 ? .left : .right
        } else {
            self = dy < 0 ? .up : .down
        }
    }
}

enum SwipeAction: String, CaseIterable {
    case off = "Off"
    case overview = "Mission Control"
    case windows = "App Exposé"
    case desktop = "Show Desktop"
    case next = "Next Space"
    case previous = "Previous Space"
}

struct SwipeBindings {
    private var values: [String:String]
    static let key = "directionalSwipes"

    init(defaults: UserDefaults) {
        if let saved = defaults.dictionary(forKey:Self.key) as? [String:String] {
            values = saved
            return
        }
        values = [:]
        for count in [3,4] {
            let old = defaults.string(forKey:count == 3 ? "three" : "four")
            if old == SwipeAction.off.rawValue {
                for direction in SwipeDirection.allCases { self[count,direction] = .off }
            } else if old == SwipeAction.overview.rawValue {
                self[count,.up] = .overview
            }
        }
        save(to:defaults)
    }

    subscript(count: Int, direction: SwipeDirection) -> SwipeAction {
        get {
            if let value = values["\(count).\(direction.rawValue)"], let action = SwipeAction(rawValue:value) {
                return action
            }
            switch direction {
            case .up: return count == 3 ? .overview : .desktop
            case .down: return .windows
            case .left: return .next
            case .right: return .previous
            }
        }
        set { values["\(count).\(direction.rawValue)"] = newValue.rawValue }
    }

    mutating func reset() { values = [:] }

    func save(to defaults: UserDefaults) {
        defaults.set(values,forKey:Self.key)
    }
}

struct SpaceLayout {
    let current: Int
    let identifiers: [NSNumber]
    var count: Int { identifiers.count }

    init?(monitors: [[String:Any]], display: String, isMain: Bool) {
        let matching = monitors.filter {
            guard $0["Spaces"] != nil, let id = $0["Display Identifier"] as? String else { return false }
            return id.caseInsensitiveCompare(display) == .orderedSame || (isMain && id == "Main")
        }
        guard matching.count == 1, let monitor = matching.first,
              let spaces = monitor["Spaces"] as? [[String:Any]],
              let active = monitor["Current Space"] as? [String:Any],
              let id = active["ManagedSpaceID"] as? NSNumber else { return nil }
        let ids = spaces.compactMap { $0["ManagedSpaceID"] as? NSNumber }
        guard ids.count == spaces.count, Set(ids).count == ids.count,
              let index = ids.firstIndex(of:id) else { return nil }
        identifiers = ids
        current = index
    }

    func neighbor(_ action: SwipeAction, selected: Int? = nil, lastSelection: Int? = nil) -> Int? {
        guard count > 1, action == .next || action == .previous else { return nil }
        if count == 2 { return action == .next ? 1 : 0 }
        let active = selected ?? lastSelection ?? current
        guard identifiers.indices.contains(active) else { return nil }
        return min(count - 1, max(0,active + (action == .next ? 1 : -1)))
    }
}
