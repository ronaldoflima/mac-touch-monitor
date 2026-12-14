import CoreGraphics
import Foundation

struct DisplayMapper {
    let bounds: CGRect
    let rotation: Int
    var offset: CGPoint = .zero

    var profile: TouchProfile = .j1

    func map(_ point: CGPoint) -> CGPoint {
        let u = point.x / CGFloat(profile.maxX)
        let v = point.y / CGFloat(profile.maxY)
        let x,y: CGFloat
        switch (rotation % 360 + 360) % 360 {
        case 90: (x,y) = (1-v,u)
        case 180: (x,y) = (1-u,1-v)
        case 270: (x,y) = (v,1-u)
        default: (x,y) = (u,v)
        }
        return CGPoint(x: bounds.minX + min(bounds.width-1, max(0,x*bounds.width+offset.x)),
                       y: bounds.minY + min(bounds.height-1, max(0,y*bounds.height+offset.y)))
    }
}
