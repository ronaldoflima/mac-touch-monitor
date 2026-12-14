import AppKit

final class Canvas: NSView {
  override var isFlipped: Bool { true }
  var hits = 0
  var last: CGPoint?
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func draw(_ rect: NSRect) {
    NSColor(calibratedRed: 0.04, green: 0.09, blue: 0.16, alpha: 1).setFill()
    bounds.fill()
    let w = bounds.width
    let h = bounds.height
    let text = "J1    /    Touch test       •       \(hits) clicks" as NSString
    let attrs: [NSAttributedString.Key: Any] = [
      .font: NSFont.systemFont(ofSize: 23, weight: .medium), .foregroundColor: NSColor.white,
    ]
    text.draw(
      at: CGPoint(x: (w - text.size(withAttributes: attrs).width) / 2, y: h * 0.27),
      withAttributes: attrs)
    for (i, p) in [
      CGPoint(x: w / 2, y: h / 2), CGPoint(x: 100, y: 100), CGPoint(x: w - 100, y: 100),
      CGPoint(x: w - 100, y: h - 100), CGPoint(x: 100, y: h - 100),
    ].enumerated() {
      NSColor.systemTeal.setStroke()
      let ring = NSBezierPath(ovalIn: CGRect(x: p.x - 35, y: p.y - 35, width: 70, height: 70))
      ring.lineWidth = 3
      ring.stroke()
      ("\(i+1)" as NSString).draw(at: CGPoint(x: p.x - 7, y: p.y - 15), withAttributes: attrs)
    }
    if let p = last {
      NSColor.systemOrange.setFill()
      NSBezierPath(ovalIn: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10)).fill()
    }
  }
  func record(_ e: NSEvent) {
    let point = convert(e.locationInWindow, from: nil)
    if e.type == .leftMouseDown && e.modifierFlags.contains(.option) {
      NSApp.terminate(nil)
      return
    }
    last = point
    if e.type == .leftMouseDown { hits += 1 }
    print(
      e.type, Int(point.x), Int(point.y),
      e.type == .scrollWheel ? "\(e.scrollingDeltaX),\(e.scrollingDeltaY)" : "\(e.clickCount)")
    fflush(stdout)
    needsDisplay = true
  }
  override func mouseDown(with event: NSEvent) { record(event) }
  override func mouseUp(with event: NSEvent) { record(event) }
  override func rightMouseDown(with event: NSEvent) { record(event) }
  override func rightMouseUp(with event: NSEvent) { record(event) }
  override func mouseDragged(with event: NSEvent) { record(event) }
  override func scrollWheel(with event: NSEvent) { record(event) }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
guard
  let screen = NSScreen.screens.first(where: {
    let id = $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as! UInt32
    return CGDisplayVendorNumber(id) == 2533 && CGDisplayModelNumber(id) == 10101
  })
else { exit(1) }
let window = NSWindow(
  contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
window.contentView = Canvas(frame: NSRect(origin: .zero, size: screen.frame.size))
window.level = .floating
window.orderFrontRegardless()
print("Ready", screen.frame)
fflush(stdout)
_ = Timer.scheduledTimer(withTimeInterval: 420, repeats: false) { _ in app.terminate(nil) }
app.run()
