import CoreGraphics
import Foundation

struct TouchStateMachine {
    enum Phase { case idle, pending, dragging, multi, blocked }
    private(set) var phase = Phase.idle
    private var start = CGPoint.zero
    private var last = CGPoint.zero
    private var began = 0.0
    private var finger = 0
    private var multi: GestureRecognizer?
    private var tap: (CGPoint, Double)?
    var hold = 0.6
    var interval = 0.5
    var zoom = false
    var three = Shortcut.none
    var four = Shortcut.none

    mutating func cancel() -> [Action] {
        let events: [Action] = phase == .dragging ? [.up(last)] : []
        phase = .idle
        multi = nil
        tap = nil
        return events
    }

    mutating func tick(_ time: Double) -> [Action] {
        guard phase == .pending, time-began >= hold else { return [] }
        phase = .blocked
        tap = nil
        return [.right(last)]
    }

    mutating func update(_ contacts: Contacts, at time: Double) -> [Action] {
        guard let (id,point) = contacts.first else {
            defer { phase = .idle; multi = nil }
            if phase == .dragging { return [.up(last)] }
            guard phase == .pending else { return [] }
            if time-began >= hold { tap = nil; return [.right(last)] }
            if let (previous,t) = tap, time-t <= interval, hypot(last.x-previous.x,last.y-previous.y) < 18 {
                tap = nil
                return [.tap(previous,2)]
            }
            tap = (last,time)
            return [.tap(last,1)]
        }
        guard phase != .blocked else { return [] }
        if contacts.count > 1 || phase == .multi {
            tap = nil
            if phase == .dragging { phase = .blocked; return [.up(last)] }
            if let current = multi {
                if contacts.count > current.initial.count && current.mode == .pending {
                    multi = GestureRecognizer(contacts)
                } else if contacts.keys != current.initial.keys {
                    phase = .blocked
                    return []
                }
                return multi?.update(contacts,zoom:zoom,three:three,four:four) ?? []
            }
            phase = .multi
            multi = GestureRecognizer(contacts)
            return []
        }
        if phase == .idle {
            start = point
            last = point
            began = time
            finger = id
            phase = .pending
            return [.move(point)]
        }
        guard finger == id else {
            let events = cancel()
            phase = .blocked
            return events
        }
        let moved = last != point
        last = point
        if phase == .dragging { return moved ? [.drag(point)] : [] }
        if hypot(point.x-start.x,point.y-start.y) >= 9 {
            phase = .dragging
            tap = nil
            return [.down(start), .drag(point)]
        }
        return tick(time)
    }
}
