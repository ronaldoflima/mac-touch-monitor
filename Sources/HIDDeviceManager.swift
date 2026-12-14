import IOKit.hid
import Foundation

final class HIDDeviceManager {
    private var profile = TouchProfile.j1
    private var manager: IOHIDManager?
    private(set) var connected = false
    var feature: (String) -> Void = { _ in }
    var input: ([UInt8]) -> Void = { _ in }
    var changed: (String) -> Void = { _ in }

    func stop() {
        connected = false
        guard let m = manager else { return }
        IOHIDManagerUnscheduleFromRunLoop(m, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        IOHIDManagerClose(m, 0)
        manager = nil
    }

    private func readJ1Features(_ device: IOHIDDevice) {
        for (report,size) in [(2,2),(3,257)] {
            var bytes = [UInt8](repeating:0,count:size)
            bytes[0] = UInt8(report)
            var length = size
            let status = IOHIDDeviceGetReport(device,kIOHIDReportTypeFeature,report,&bytes,&length)
            feature("GET \(report) status=\(status) length=\(length) id=\(bytes[0])" + (report == 2 ? " max=\(bytes[1])" : ""))
        }
    }

    func start(_ profile: TouchProfile) {
        stop()
        self.profile = profile
        let m = IOHIDManagerCreate(nil,0)
        manager = m
        IOHIDManagerSetDeviceMatching(m, profile.matching as CFDictionary)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(m, { context,result,_,device in
            let owner = Unmanaged<HIDDeviceManager>.fromOpaque(context!).takeUnretainedValue()
            guard let m = owner.manager else { return }
            let count = IOHIDManagerCopyDevices(m).map(CFSetGetCount) ?? 0
            let size = IOHIDDeviceGetProperty(device, "MaxInputReportSize" as CFString) as? Int
            guard count == 1, size == owner.profile.reportSize, result == 0 else {
                owner.connected = false
                owner.changed("Multiple or incompatible HID devices")
                return
            }
            if owner.profile == .j1 { owner.readJ1Features(device) }
            owner.connected = true
            owner.changed("Touchscreen connected · Exclusive HID")
        },ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(m, { context,_,_,_ in
            let owner = Unmanaged<HIDDeviceManager>.fromOpaque(context!).takeUnretainedValue()
            owner.connected = false
            owner.changed("Touchscreen disconnected")
        },ctx)
        IOHIDManagerRegisterInputReportCallback(m, { context,result,_,_,id,bytes,n in
            let owner = Unmanaged<HIDDeviceManager>.fromOpaque(context!).takeUnretainedValue()
            guard owner.connected, result == 0, owner.profile.supports(id), n > 0, n <= owner.profile.reportSize else { return }
            owner.input(Array(UnsafeBufferPointer(start:bytes,count:n)))
        },ctx)
        let result = IOHIDManagerOpen(m, UInt32(kIOHIDOptionsTypeSeizeDevice))
        guard result == 0 else {
            stop()
            changed(String(format:"Could not open HID · 0x%08x",result))
            return
        }
        changed("Waiting for USB touchscreen")
        IOHIDManagerScheduleWithRunLoop(m, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
    }
}
