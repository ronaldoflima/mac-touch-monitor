import CoreGraphics
import Foundation

typealias Contacts = [Int: CGPoint]

struct HIDReportParser {
    var profile: TouchProfile = .j1

    func parse(_ bytes: [UInt8]) -> Contacts? {
        guard let report = bytes.first else { return nil }
        func position(_ index: Int) -> CGPoint? {
            let x = Int(bytes[index]) | Int(bytes[index+1]) << 8
            let y = Int(bytes[index+2]) | Int(bytes[index+3]) << 8
            guard x <= profile.maxX, y <= profile.maxY else { return nil }
            return CGPoint(x:x,y:y)
        }
        if report == profile.mouseID {
            guard bytes.count == 7 else { return nil }
            guard bytes[1] & 1 != 0 else { return [:] }
            guard let point = position(2) else { return nil }
            return [0:point]
        }
        guard bytes.count == profile.reportSize, report == profile.reportID,
              let total = bytes.last, total <= profile.slots else { return nil }
        var contacts = Contacts()
        for slot in 0..<Int(total) {
            let i = 1 + slot * profile.stride
            let id: Int
            switch profile.layout {
            case .packed:
                guard bytes[i] & 0x40 != 0 else { continue }
                id = Int(bytes[i] & 0x3f)
            case .separate:
                guard bytes[i] & 1 != 0 else { continue }
                id = Int(bytes[i+1])
            }
            guard contacts[id] == nil, let point = position(i + profile.stride - 4) else { return nil }
            contacts[id] = point
        }
        return contacts
    }
}

struct ReportSelector {
    var profile: TouchProfile = .j1
    private(set) var digitizer = false

    mutating func accepts(_ id: UInt8, contacts: Contacts?) -> Bool {
        if id == profile.reportID, contacts != nil { digitizer = true }
        return id == profile.reportID || (id == profile.mouseID && !digitizer)
    }
}
