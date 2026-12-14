import AppKit

final class EventInjector {
    private let source = CGEventSource(stateID:.privateState)
    private func mouse(_ type: CGEventType, _ point: CGPoint, _ count: Int = 1) {
        let button: CGMouseButton = type == .rightMouseDown || type == .rightMouseUp ? .right : .left
        let event = CGEvent(mouseEventSource:source, mouseType:type, mouseCursorPosition:point,mouseButton:button)
        event?.setIntegerValueField(.mouseEventClickState,value:Int64(count))
        event?.post(tap:.cghidEventTap)
    }

    private func key(_ code: CGKeyCode,_ flags: CGEventFlags) {
        for pressed in [true,false] {
            let event = CGEvent(keyboardEventSource:source,virtualKey:code,keyDown:pressed)
            event?.flags = flags
            event?.post(tap:.cghidEventTap)
        }
    }

    func send(_ actions: [Action]) {
        for action in actions {
            switch action {
            case .move(let p): mouse(.mouseMoved,p,0)
            case .tap(let p,let count):
                mouse(.leftMouseDown,p,count)
                mouse(.leftMouseUp,p,count)
            case .right(let p):
                mouse(.rightMouseDown,p)
                mouse(.rightMouseUp,p)
            case .down(let p): mouse(.leftMouseDown,p)
            case .drag(let p): mouse(.leftMouseDragged,p)
            case .up(let p): mouse(.leftMouseUp,p)
            case .scroll(let p,let x,let y):
                let event = CGEvent(scrollWheelEvent2Source:source,units:.pixel,wheelCount:2,wheel1:Int32(y),wheel2:Int32(x),wheel3:0)
                event?.location = p
                event?.post(tap:.cghidEventTap)
            case .zoom(let p,let increase):
                mouse(.mouseMoved,p,0)
                key(increase ? 24 : 27,.maskCommand)
            case .shortcut(let command):
                switch command {
                case .overview: key(126,.maskControl)
                case .previous: key(123,.maskControl)
                case .next: key(124,.maskControl)
                case .none: break
                }
            }
        }
    }
}
