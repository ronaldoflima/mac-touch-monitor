import CoreGraphics
import Foundation

enum Shortcut: String, CaseIterable {
    case none = "Off"
    case overview = "Mission Control"
    case next = "Next Space"
    case previous = "Previous Space"
}

enum Action: Equatable {
    case move(CGPoint), tap(CGPoint,Int), right(CGPoint)
    case down(CGPoint), drag(CGPoint), up(CGPoint)
    case scroll(CGPoint,Int,Int), zoom(CGPoint,Bool), shortcut(Shortcut)
}

struct GestureRecognizer {
    enum Mode { case pending, scroll, pinch, done }
    let initial: Contacts
    var last: CGPoint
    var distance: CGFloat
    var mode = Mode.pending

    var motion: ScrollMotion

    init(_ contacts: Contacts, at time: Double, maxGain: Double) {
        motion = ScrollMotion(at:time, maxGain:maxGain)
        initial = contacts
        last = Self.center(contacts)
        distance = Self.span(contacts)
    }

    static func center(_ contacts: Contacts) -> CGPoint {
        let n = CGFloat(contacts.count)
        return contacts.values.reduce(CGPoint.zero) { CGPoint(x:$0.x+$1.x/n,y:$0.y+$1.y/n) }
    }

    static func span(_ contacts: Contacts) -> CGFloat {
        guard contacts.count == 2 else { return 0 }
        let pair = Array(contacts.values)
        return hypot(pair[0].x-pair[1].x,pair[0].y-pair[1].y)
    }

    mutating func update(_ contacts: Contacts, at time: Double, zoom: Bool, three: Shortcut, four: Shortcut) -> [Action] {
        guard mode != .done, initial.keys == contacts.keys else { return [] }
        let center = Self.center(contacts)
        let dx = center.x-last.x, dy = center.y-last.y
        let travel = hypot(dx,dy)
        if contacts.count >= 3 {
            guard travel >= 65 else { return [] }
            mode = .done
            let command = contacts.count == 3 ? three : four
            return command == .none ? [] : [.shortcut(command)]
        }
        let span = Self.span(contacts)
        let delta = span-distance
        if mode == .pending {
            if zoom && abs(delta) > 14 && abs(delta) > travel * 1.5 { mode = .pinch }
            else if travel > 6 { mode = .scroll }
        }
        if mode == .pinch, abs(delta) >= 38 {
            distance = span
            return [.zoom(center,delta>0)]
        }
        guard mode == .scroll else { return [] }
        last = center
        return motion.move(to:center,dx:dx,dy:dy,at:time)
    }
}
