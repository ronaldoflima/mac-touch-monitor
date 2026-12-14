import AppKit
import IOKit.hid

for screen in NSScreen.screens {
    let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as! UInt32
    print(screen.localizedName, CGDisplayVendorNumber(id), CGDisplayModelNumber(id), CGDisplayBounds(id), screen.backingScaleFactor, CGDisplayScreenSize(id), CGDisplayRotation(id))
}
let manager = IOHIDManagerCreate(nil, 0)
IOHIDManagerSetDeviceMatching(manager, ["VendorID":1810,"ProductID":16,"PrimaryUsagePage":13,"PrimaryUsage":4] as CFDictionary)
var count = 0
var last = -1
IOHIDManagerRegisterInputReportCallback(manager, { _,result,_,_,id,bytes,n in
    guard result == 0, id == 4 || id == 5 else { return }
    count += 1
    let marker = Int(bytes[n-1]) + Int(id)*256 + Int(bytes[1])*4096
    if marker != last || count % 40 == 0 {
        print(count, id, n, UnsafeBufferPointer(start:bytes,count:n).map { String(format:"%02x",$0) }.joined())
        fflush(stdout)
    }
    last = marker
},nil)
IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
let result = IOHIDManagerOpen(manager, UInt32(kIOHIDOptionsTypeSeizeDevice))
print("open",String(result,radix:16),"devices",IOHIDManagerCopyDevices(manager).map(CFSetGetCount) ?? 0)
fflush(stdout)
if result == 0 { RunLoop.current.run(until: Date().addingTimeInterval(240)) }
IOHIDManagerClose(manager,0)
