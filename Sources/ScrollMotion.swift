import CoreGraphics
import Foundation

struct ScrollMotion {
    private var lastTime: Double
    private var lastMovement: Double?
    private var velocity = CGPoint.zero
    private var remainder = CGPoint.zero
    private var anchor = CGPoint.zero
    private var released: Double?
    private let maxGain: Double

    init(at time: Double, maxGain: Double) {
        lastTime = time
        self.maxGain = min(3, max(1, maxGain))
    }

    private var speed: CGFloat { hypot(velocity.x, velocity.y) }

    private var gain: CGFloat {
        let t = min(1, max(0, (speed - 300) / 1300))
        return 1 + (maxGain - 1) * t * t * (3 - 2 * t)
    }

    private mutating func emit(_ dx: CGFloat, _ dy: CGFloat) -> [Action] {
        remainder.x += dx
        remainder.y += dy
        let x = Int(remainder.x), y = Int(remainder.y)
        remainder.x -= CGFloat(x)
        remainder.y -= CGFloat(y)
        return x == 0 && y == 0 ? [] : [.scroll(anchor, x, y)]
    }

    mutating func move(to point: CGPoint, dx: CGFloat, dy: CGFloat, at time: Double) -> [Action] {
        let dt = time - lastTime
        lastTime = time
        anchor = point
        if dt <= 0 || dt > 0.1 {
            velocity = .zero
        } else {
            let alpha = 1 - exp(-dt / 0.028)
            let interval = max(dt, 0.004)
            func filtered(_ old: CGFloat, _ delta: CGFloat) -> CGFloat {
                let previous = old * delta < 0 ? 0 : old
                return previous * (1 - alpha) + delta / interval * alpha
            }
            velocity = CGPoint(x:filtered(velocity.x,dx), y:filtered(velocity.y,dy))
        }
        if dx != 0 || dy != 0 { lastMovement = time }
        return emit(dx * gain, dy * gain)
    }

    mutating func release(at time: Double) -> Bool {
        guard let lastMovement, time >= lastTime, time - lastMovement < 0.075, speed >= 500 else { return false }
        let scale = min(3200 / speed, gain * 0.8) * exp(-(time - lastTime) / 0.085)
        velocity.x *= scale
        velocity.y *= scale
        lastTime = time
        released = time
        return speed >= 300
    }

    mutating func advance(at time: Double) -> [Action] {
        guard time > lastTime, !finished(at:time) else { return [] }
        let decay = exp(-(time - lastTime) / 0.15)
        let distance = (1 - decay) * 0.15
        lastTime = time
        let dx = velocity.x * distance, dy = velocity.y * distance
        velocity.x *= decay
        velocity.y *= decay
        return emit(dx, dy)
    }

    func finished(at time: Double) -> Bool {
        guard let released else { return true }
        return time - lastTime >= 0.1 || time - released >= 0.85 || speed < 24
    }
}
