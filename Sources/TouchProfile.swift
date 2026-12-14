import Foundation

struct TouchProfile: Codable, Equatable {
    enum Layout: String, Codable {
        case packed
        case separate
    }

    let name: String
    let vendorID: UInt16
    let productID: UInt16
    let product: String
    let maxX: UInt16
    let maxY: UInt16
    let reportID: UInt8
    let mouseID: UInt8?
    let reportSize: Int
    let slots: Int
    let layout: Layout

    static let j1 = TouchProfile(name: "UPERFECT J1", vendorID: 0x0712, productID: 0x0010,
        product: "wcidtest", maxX: 2880, maxY: 1620, reportID: 4, mouseID: 5,
        reportSize: 56, slots: 10, layout: .packed)

    var stride: Int { layout == .packed ? 5 : 6 }

    var matching: [String:Any] {
        ["VendorID":Int(vendorID), "ProductID":Int(productID), "Product":product,
         "PrimaryUsagePage":13, "PrimaryUsage":4, "Transport":"USB"]
    }

    func matchesDisplay(vendor: UInt32, model: UInt32) -> Bool {
        self == .j1 && vendor == 2533 && model == 10101
    }

    func supports(_ id: UInt32) -> Bool {
        id == UInt32(reportID) || mouseID.map { id == UInt32($0) } == true
    }

    static func load(_ data: Data) throws -> TouchProfile {
        let p = try JSONDecoder().decode(Self.self, from:data)
        guard p.vendorID > 0, p.maxX > 0, p.maxY > 0,
              p.reportID > 0, p.mouseID != 0, p.mouseID != p.reportID,
              (1...32).contains(p.slots), (2+p.slots*p.stride...4096).contains(p.reportSize),
              [p.name,p.product].allSatisfy({ !$0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
                  && $0.count <= 80 && $0.rangeOfCharacter(from:.controlCharacters) == nil })
        else { throw CocoaError(.fileReadCorruptFile) }
        return p
    }
}
