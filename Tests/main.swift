import CoreGraphics
import Foundation

var checks = 0
func check(_ expression: Bool,_ name: String) {
    precondition(expression,name)
    checks += 1
}

func report(_ slots: [(Int,Int,Int)]) -> [UInt8] {
    var data = [UInt8](repeating:0,count:56)
    data[0] = 4
    data[55] = UInt8(slots.count)
    for (i,slot) in slots.enumerated() {
        let (id,x,y) = slot
        data[i*5+1] = UInt8(id)
        data[i*5+2] = UInt8(x & 255)
        data[i*5+3] = UInt8(x >> 8)
        data[i*5+4] = UInt8(y & 255)
        data[i*5+5] = UInt8(y >> 8)
    }
    return data
}

func profileTests() throws {
    let json = """
    {"name":"Example","vendorID":4660,"productID":2,"product":"Touchscreen",
     "maxX":4096,"maxY":2048,"reportID":9,"reportSize":14,"slots":2,"layout":"separate"}
    """
    let profile = try TouchProfile.load(Data(json.utf8))
    let parser = HIDReportParser(profile:profile)
    let packet: [UInt8] = [9,1,47,0,8,0,4,1,81,0,16,0,8,2]
    check(parser.parse(packet) == [47:CGPoint(x:2048,y:1024),81:CGPoint(x:4096,y:2048)],"separate contact fields")
    check(parser.parse([5,1,0,0,0,0,0]) == nil,"optional mouse disabled")
    check(parser.parse(report([(64,100,100)])) == nil,"does not accept other profile")
    check(!profile.matchesDisplay(vendor:2533,model:10101),"manual display selection")
    check(profile.matching["PrimaryUsage"] as? Int == 4 && profile.matching["VendorID"] as? Int == 4660,"USB touchscreen match")
    let mapper = DisplayMapper(bounds:CGRect(x:-800,y:0,width:800,height:600),rotation:0,profile:profile)
    check(mapper.map(CGPoint(x:2048,y:1024)) == CGPoint(x:-400,y:300),"profile-specific scale")
    var selector = ReportSelector(profile:profile)
    check(selector.accepts(9,contacts:parser.parse(packet)) && selector.digitizer,"custom digitizer ID")
    for (field,value) in [("maxX",0),("reportSize",13),("reportSize",4097),("mouseID",9),("slots",33),("reportID",0)] {
        var object = try JSONSerialization.jsonObject(with:Data(json.utf8)) as! [String:Any]
        object[field] = value
        let data = try JSONSerialization.data(withJSONObject:object)
        check((try? TouchProfile.load(data)) == nil,"invalid profile field "+field)
    }
    let saved = try TouchProfile.load(JSONEncoder().encode(TouchProfile.j1))
    check(saved == .j1,"built-in profile roundtrip")
}

func parserTests() {
    let parser = HIDReportParser()
    var data = report([(64,2880,1620),(3,800,800),(127,0,1)])
    check(parser.parse(data) == [0:CGPoint(x:2880,y:1620),63:CGPoint(x:0,y:1)],"little endian, tip off, id")
    check(parser.parse(report([])) == [:],"empty")
    check(parser.parse(report([(1,200,20)])) == [:],"up")
    check(parser.parse(report((0..<10).map { ($0+64,$0,0) }))?.count == 10,"ten")
    check(parser.parse(Array(data.dropLast())) == nil,"short")
    check(parser.parse(report([(64,2881,0)])) == nil,"range")
    check(parser.parse(report([(64,1,1),(64,2,2)])) == nil,"duplicate")
    data[55] = 11
    check(parser.parse(data) == nil,"count")
    data[55] = 1
    data[0] = 5
    check(parser.parse(data) == nil,"invalid mouse size")
    let mouse: [UInt8] = [5,1,0xe7,6,0x27,3,0]
    check(parser.parse(mouse) == [0:CGPoint(x:1767,y:807)],"absolute mouse")
    check(parser.parse([5,0,0,0,0,0,0]) == [:],"mouse release")
    check(parser.parse([5,1,255,255,0,0,0]) == nil,"mouse range")
    var selector = ReportSelector()
    check(selector.accepts(5,contacts:parser.parse(mouse)),"mouse fallback")
    check(selector.accepts(4,contacts:parser.parse(report([(64,1,1)]))),"touch preference")
    check(!selector.accepts(5,contacts:[:]),"ignore mouse after digitizer")
}

func digitizerReleaseTests() {
    let parser = HIDReportParser()
    let padding = [UInt8](repeating:0,count:40)
    let pair: [UInt8] = [4,64,66,5,97,3,65,27,6,113,3] + padding + [33,6,0,0,2]
    let partial: [UInt8] = [4,0,83,5,248,1,65,34,6,246,1] + padding + [90,6,0,0,2]
    let release: [UInt8] = [4,1,34,6,246,1,0,0,0,0,0] + padding + [91,6,0,0,1]
    check(parser.parse(pair) == [0:CGPoint(x:1346,y:865),1:CGPoint(x:1563,y:881)],"two hardware contacts")
    check(parser.parse(partial) == [1:CGPoint(x:1570,y:502)],"first slot lifted")
    check(parser.parse(release) == [:],"lifted contact moved to first slot")
    var machine = TouchStateMachine()
    for (index,bytes) in [pair,partial,release].enumerated() {
        check(machine.update(parser.parse(bytes)!,at:Double(index)/10).isEmpty,"no click on staggered release")
    }
}

func mappingTests() {
    let rect = CGRect(x:0,y:1080,width:1920,height:1080)
    var map = DisplayMapper(bounds:rect,rotation:0)
    check(map.map(CGPoint(x:1440,y:810)) == CGPoint(x:960,y:1620),"logical center")
    check(map.map(CGPoint(x:2880,y:1620)) == CGPoint(x:1919,y:2159),"last point")
    map.offset = CGPoint(x:-100,y:4)
    check(map.map(.zero) == CGPoint(x:0,y:1084),"calibration clamp")
    let rotated = CGRect(x:-1080,y:-200,width:1080,height:1920)
    for (angle,corner) in [(0,CGPoint(x:-1080,y:-200)),(90,CGPoint(x:-1,y:-200)),(180,CGPoint(x:-1,y:1719)),(270,CGPoint(x:-1080,y:1719))] {
        check(DisplayMapper(bounds:rotated,rotation:angle).map(.zero) == corner,"rotation \(angle)")
    }
}

func gestureTests() {
    var m = TouchStateMachine()
    let p = CGPoint(x:10,y:10), q = CGPoint(x:50,y:10)
    let one = [1:p], two = [1:p,2:q]
    check(m.update(one,at:0) == [.move(p)],"place before click")
    check(m.update([:],at:0.1) == [.tap(p,1)],"tap")
    check(m.update([:],at:0.12).isEmpty,"duplicate up")
    _ = m.update(one,at:0.18)
    check(m.update([:],at:0.24) == [.tap(p,2)],"double")
    _ = m.update(one,at:1)
    check(m.tick(1.7) == [.right(p)],"hold")
    check(m.update([:],at:2).isEmpty,"no extra tap")
    _ = m.update(one,at:3)
    check(m.update([1:q],at:3.2) == [.down(p),.drag(q)],"drag")
    check(m.cancel() == [.up(q)],"release on disconnect")
    check(m.cancel().isEmpty,"no duplicate release")
    _ = m.update(one,at:4)
    _ = m.update(two,at:4.1)
    let shifted = two.mapValues { CGPoint(x:$0.x+9,y:$0.y-12) }
    check(m.update(shifted,at:4.2) == [.scroll(CGPoint(x:39,y:-2),9,-12)],"pan diagonally")
    check(m.update(one,at:4.3).isEmpty && m.update([:],at:4.4).isEmpty,"no tap after scroll")
    m.zoom = true
    _ = m.update(two,at:5)
    check(m.update([2:CGPoint(x:70,y:10),1:CGPoint(x:-10,y:10)],at:5.1) == [.zoom(CGPoint(x:30,y:10),true)],"pinch")
    _ = m.update([:],at:5.2)
}

func swipeTests() {
    func fingers(_ count: Int, x: Int = 0, y: Int = 0) -> Contacts {
        Dictionary(uniqueKeysWithValues:(0..<count).map { ($0,CGPoint(x:x + 30 * $0,y:y)) })
    }
    for count in [3,4,5] {
        for (dx,dy,direction) in [(0,-90,SwipeDirection.up),(0,90,.down),(-90,0,.left),(90,0,.right)] {
            var machine = TouchStateMachine()
            let start = fingers(count)
            let end = fingers(count,x:dx,y:dy)
            _ = machine.update(start,at:0)
            check(machine.update(fingers(count,x:dx/2,y:dy/2),at:0.1).isEmpty,"below swipe threshold")
            check(machine.update(end,at:0.2) == [.swipe(min(count,4),direction,GestureRecognizer.center(end))],"direction and finger group")
            check(machine.update(start,at:0.3).isEmpty,"once per swipe")
            check(machine.update(fingers(2),at:0.4).isEmpty && machine.update([:],at:0.5).isEmpty && !machine.coasting,"release without tap or momentum")
        }
    }
    check(SwipeDirection(dx:80,dy:80) == nil,"ambiguous diagonal")
    check(SwipeDirection(dx:65,dy:10) == .right,"dominant axis")
    var m = TouchStateMachine()
    _ = m.update(fingers(2),at:0)
    _ = m.update(fingers(2,x:8),at:0.02)
    _ = m.update(fingers(3,x:9),at:0.04)
    _ = m.update(fingers(4,x:11),at:0.06)
    let last = fingers(4,x:11,y:-80)
    check(m.update(last,at:0.14) == [.swipe(4,.up,GestureRecognizer.center(last))],"staggered finger arrival")
    _ = m.cancel()
    _ = m.update(fingers(3),at:1)
    check(m.update([1:.zero,2:.zero,3:CGPoint(x:900,y:0)],at:1.1).isEmpty,"ignore changed IDs")
    check(m.update([:],at:1.2).isEmpty,"no release click after ID change")

    let suite = "SwipeTests." + UUID().uuidString
    let store = UserDefaults(suiteName:suite)!
    defer { store.removePersistentDomain(forName:suite) }
    store.set("Mission Control",forKey:"three")
    store.set("Next Space",forKey:"four")
    var bindings = SwipeBindings(defaults:store)
    check(bindings[3,.up] == .overview && bindings[3,.down] == .windows,"three-finger defaults")
    check(bindings[4,.up] == .desktop && bindings[4,.left] == .next && bindings[4,.right] == .previous,"four-finger defaults")
    bindings[3,.down] = .off
    bindings[4,.up] = .windows
    bindings.save(to:store)
    let restored = SwipeBindings(defaults:store)
    check(restored[3,.down] == .off && restored[4,.up] == .windows && restored[3,.up] == .overview,"independent persisted bindings")
    store.removeObject(forKey:SwipeBindings.key)
    store.set("Off",forKey:"three")
    store.set("Mission Control",forKey:"four")
    let legacy = SwipeBindings(defaults:store)
    check(SwipeDirection.allCases.allSatisfy { legacy[3,$0] == .off } && legacy[4,.up] == .overview,"migrate previous settings")
    let monitors: [[String:Any]] = [
        ["Display Identifier":"Main","Current Space":["ManagedSpaceID":1],"Spaces":[["ManagedSpaceID":1]]],
        ["Display Identifier":"external","Collapsed Space":1],
        ["Display Identifier":"external","Current Space":["ManagedSpaceID":22],"Spaces":[["ManagedSpaceID":11],["ManagedSpaceID":22],["ManagedSpaceID":33]]]
    ]
    let layout = SpaceLayout(monitors:monitors,display:"EXTERNAL",isMain:false)
    check(layout?.neighbor(.previous) == 0 && layout?.neighbor(.next) == 2,"target display spaces")
    check(layout?.neighbor(.previous,selected:2,lastSelection:0) == 1,"live selection wins over cached state")
    check(layout?.neighbor(.next,lastSelection:0) == 1,"last selection wins over stale preferences")
    check(layout?.neighbor(.next,selected:2) == 2,"no wrap at final space")
    let pair = SpaceLayout(monitors:[["Display Identifier":"external","Current Space":["ManagedSpaceID":11],
        "Spaces":[["ManagedSpaceID":11],["ManagedSpaceID":22]]]],display:"external",isMain:false)
    check(pair?.neighbor(.previous) == 0 && pair?.neighbor(.next) == 1,"two spaces ignore stale active index")
    let single = SpaceLayout(monitors:monitors,display:"primary",isMain:true)
    check(single?.count == 1 && single?.neighbor(.next) == nil && single?.neighbor(.previous) == nil,"no adjacent space")
    check(SpaceLayout(monitors:monitors,display:"missing",isMain:false) == nil,"never default to another display")
}

func scrollTests() {
    func pair(_ y: Int, _ x: Int = 0) -> Contacts {
        [0:CGPoint(x:x,y:y),1:CGPoint(x:x+80,y:y)]
    }
    func delta(_ actions: [Action]) -> Int {
        guard let action = actions.first else { return 0 }
        guard case let .scroll(_,_,y) = action else { fatalError("unexpected non-scroll action") }
        return y
    }
    func swipe(step: Double, direction: Int = 1, gain: Double = 2, inertia: Bool = true) -> (Int,TouchStateMachine) {
        var m = TouchStateMachine()
        m.maxGain = gain
        m.inertia = inertia
        _ = m.update(pair(0),at:0)
        var total = 0
        for i in 1...12 {
            total += delta(m.update(pair(i*12*direction),at:Double(i)*step))
        }
        return (total,m)
    }
    var (slowDistance,slow) = swipe(step:0.06)
    _ = slow.update([:],at:0.73)
    check(slowDistance == 144 && !slow.coasting,"precision at 200 points per second")
    let (fastDistance,fast) = swipe(step:0.008)
    check(fastDistance > 210 && fastDistance <= 288,"fast gain bounded")
    check(swipe(step:0.008,direction:-1).0 == -fastDistance,"symmetric acceleration")
    check(swipe(step:0.008,gain:1).0 == 144,"linear setting")
    var linear = swipe(step:0.008,inertia:false).1
    _ = linear.update([:],at:0.105)
    check(!linear.coasting,"disable momentum")
    var reversed = fast
    check(delta(reversed.update(pair(120),at:0.104)) < 0,"immediate reversal")
    var stopped = fast
    _ = stopped.update([:],at:0.3)
    check(!stopped.coasting,"no momentum after pause")
    var staggered = fast
    _ = staggered.update([0:CGPoint(x:0,y:144)],at:0.10)
    check(!staggered.coasting,"one finger still down")
    _ = staggered.update([:],at:0.105)
    check(staggered.coasting,"momentum on staggered release")
    var coast = staggered
    let first = delta(coast.advanceScroll(at:0.122))
    let second = delta(coast.advanceScroll(at:0.139))
    check(first > second && second > 0,"momentum slows down")
    var total = first+second
    for i in 3...200 { total += delta(coast.advanceScroll(at:0.105+Double(i)/60)) }
    check(total > 481 && total < 2200 && !coast.coasting,"bounded momentum")
    func coastDuration(_ speed: Double, fps: Int = 60) -> Double {
        var motion = ScrollMotion(at:0, maxGain:2)
        for i in 1...18 {
            _ = motion.move(to:.zero,dx:0,dy:speed/120,at:Double(i)/120)
        }
        let start = 0.158
        guard motion.release(at:start) else { return 0 }
        var lastEvent = 0.0
        for tick in 1...(4*fps) {
            let elapsed = Double(tick)/Double(fps)
            let events = motion.advance(at:start+elapsed)
            if delta(events) != 0 { lastEvent = elapsed }
            if motion.finished(at:start+elapsed) { return lastEvent }
        }
        fatalError("momentum did not stop")
    }
    let durations = [600.0,1000,1500,2000,3000,4000,6000].map { coastDuration($0) }
    check(zip(durations,durations.dropFirst()).allSatisfy { $0 < $1 },"faster releases coast longer even above the velocity cap")
    check(durations[0] < 0.7 && durations[4] > 2 && durations[6] <= 3.2,"short gentle glide and sustained fast glide")
    check(abs(coastDuration(-3000)-durations[4]) < 0.04,"both directions coast equally")
    check(abs(coastDuration(3000,fps:120)-durations[4]) < 0.05,"duration independent of timer frequency")
    var longGlide = staggered
    for i in 1...60 { _ = longGlide.advanceScroll(at:0.105+Double(i)/60) }
    check(longGlide.coasting,"fast swipe exceeds one second")
    check(longGlide.update([0:.zero],at:1.11).isEmpty && !longGlide.coasting,"brake during extended glide")
    var brake = staggered
    check(brake.update([0:.zero],at:0.13).isEmpty && !brake.coasting,"touch stops momentum")
    check(brake.update([:],at:0.14).isEmpty,"braking touch does not click")
    var repeatSwipe = staggered
    _ = repeatSwipe.update([0:.zero],at:0.13)
    _ = repeatSwipe.update(pair(0),at:0.14)
    check(delta(repeatSwipe.update(pair(-20),at:0.15)) < 0,"consecutive flicks")
    var interrupted = staggered
    _ = interrupted.cancel()
    check(interrupted.advanceScroll(at:0.13).isEmpty && !interrupted.coasting,"disconnect cancels momentum")
    check(staggered.advanceScroll(at:0.5).isEmpty && !staggered.coasting,"stalled timer cancels")
    var horizontal = TouchStateMachine()
    _ = horizontal.update(pair(0),at:0)
    _ = horizontal.update(pair(0,30),at:0.01)
    guard case let .scroll(_,x,y) = horizontal.update(pair(0,60),at:0.02).first else { fatalError("horizontal scroll") }
    check(x > 30 && y == 0,"horizontal gain")
    print("144 pt: slow \(slowDistance), fast \(fastDistance), momentum \(total)")
}

scrollTests()
try profileTests()
parserTests()
digitizerReleaseTests()
mappingTests()
gestureTests()
swipeTests()
print("\(checks) checks passed")
