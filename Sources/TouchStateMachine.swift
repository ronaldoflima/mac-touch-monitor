import CoreGraphics
import Foundation

struct TouchStateMachine {
    enum Phase { case idle, pending, dragging, multi, braking, blocked }
    private(set) var phase = Phase.idle
    private var start = CGPoint.zero
    private var last = CGPoint.zero
    private var began = 0.0
    private var finger = 0
    private var multi: GestureRecognizer?
    private var tap: (CGPoint, Double)?
    var hold = 0.6
    var interval = 0.5
    var maxGain = 2.0
    var inertia = true
    private var momentum: ScrollMotion?
    var coasting: Bool { momentum != nil }
    var zoom = false

    mutating func cancel() -> [Action] {
        let events: [Action] = phase == .dragging ? [.up(last)] : []
        phase = .idle
        momentum = nil
        multi = nil
        tap = nil
        return events
    }

    mutating func advanceScroll(at time: Double) -> [Action] {
        guard var motion = momentum else { return [] }
        let events = motion.advance(at:time)
        momentum = motion.finished(at:time) ? nil : motion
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
            if inertia, multi?.mode == .scroll, var motion = multi?.motion, motion.release(at:time) {
                momentum = motion
            }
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
        if coasting {
            momentum = nil
            phase = .braking
        }
        if phase == .braking && contacts.count == 1 { return [] }
        if phase == .blocked {
            if contacts.count != 1 || multi?.initial[id] == nil { multi = nil }
            return []
        }
        if contacts.count > 1 || phase == .multi {
            tap = nil
            if phase == .dragging { phase = .blocked; return [.up(last)] }
            if let current = multi {
                let joining = current.mode == .scroll && time - current.began <= 0.1
                if contacts.count > current.initial.count && (current.mode == .pending || joining)
                    && current.initial.keys.allSatisfy({ contacts[$0] != nil }) {
                    multi = GestureRecognizer(contacts,at:time,maxGain:maxGain)
                } else if contacts.keys != current.initial.keys {
                    if contacts.count != 1 || current.initial[id] == nil { multi = nil }
                    phase = .blocked
                    return []
                }
                return multi?.update(contacts,at:time,zoom:zoom) ?? []
            }
            phase = .multi
            multi = GestureRecognizer(contacts,at:time,maxGain:maxGain)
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
