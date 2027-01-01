import AppKit
import SwiftUI

let key: String = "20261231"
var usage: Meter = Meter(day: key, today: 0, month: 20)
func sample(_ received: UInt64, _ sent: UInt64, _ index: UInt32 = 1) -> Counter {
    Counter(index: index, received: received, sent: sent)
}
usage.update(sample(200, 300), on: key)
assert(usage.today == 0)
usage.update(sample(250, 320), on: key)
assert(usage.today == 70 && usage.month == 90)
usage.update(nil, on: key)
usage.update(sample(350, 420), on: key)
usage.update(sample(600, 520, 2), on: key)
usage.update(sample(3, 5, 2), on: key)
assert(usage.today == 70)
usage.update(sample(4, 8, 2), on: "20270101")
assert(usage.today == 4 && usage.month == 4)
usage.update(sample(5, 11, 2), on: "20270102")
assert(usage.today == 4 && usage.month == 8)
let first: Evidence = Evidence(day: key, bytes: [.usb: 500, .wifi: 100])
let second: Evidence = Evidence(day: key, bytes: [.usb: 500, .wifi: 310])
let usb: Evidence = Evidence(day: key, bytes: [.usb: 600, .wifi: 310])
assert(second.changed(since: first, usbAvailable: true) == .wifi)
assert(usb.changed(since: second, usbAvailable: true) == .usb)
assert(usb.changed(since: first, usbAvailable: true) == .unknown)
assert(usb.changed(since: second, usbAvailable: false) == .unknown)
assert(Counter.read("en999") == nil)
assert(Exit(Data("ip=notanip\nloc=JP".utf8)) == nil)
assert(Exit(Data("ip=192.0.2.20\nloc=JP".utf8))?.ip == "192.0.2.20")
let address: Exit = Exit(Data("ip=2001:db8:42::7\nloc=JP".utf8))!
print("PASS: parsing, byte deltas, reconnect, rollover, route changes")
let app: NSApplication = NSApplication.shared
app.setActivationPolicy(.prohibited)
let preferences: UserDefaults = UserDefaults(suiteName: "ExitBarTest." + UUID().uuidString)!
let monitor: Monitor = Monitor(defaults: preferences)
let start: Date = Date(timeIntervalSinceReferenceDate: 1_000)
assert(monitor.interval == .minute && monitor.next == .distantPast)
monitor.stamp = start
assert(monitor.next == start.addingTimeInterval(60))
for interval: CheckInterval in CheckInterval.allCases {
    monitor.interval = interval
    assert(monitor.next == start.addingTimeInterval(TimeInterval(interval.rawValue)))
    assert(Monitor(defaults: preferences).interval == interval)
}
monitor.failed = true
assert(monitor.next == start.addingTimeInterval(60))
monitor.failed = false
monitor.interval = .minute
print("PASS: default, interval changes, persistence and retry")
assert(monitor.menuBarTitle == "IP …")
monitor.failed = true
assert(monitor.menuBarTitle == "IP !")
monitor.failed = false
monitor.exit = Exit(Data("ip=192.0.2.1\nloc=US".utf8))
assert(monitor.menuBarTitle == "US 192.0.2.1")
monitor.exit = address
assert(monitor.menuBarTitle == "JP 2001:db8:42::7")
print("PASS: full IPv4 and IPv6 menu titles, pending and failure states")
monitor.reference = address.ip
assert(monitor.status == "与基准一致")
monitor.exit = Exit(Data("ip=192.0.2.1\nloc=US".utf8))
assert(monitor.status == "出口已变化")
monitor.exit = address
monitor.meter = Meter(day: key, today: 243_000_000, month: 1_450_000_000)
monitor.stamp = Calendar.current.date(bySettingHour: 10, minute: 20, second: 0, of: Date())
let view: NSHostingView<AnyView> = NSHostingView(
    rootView: AnyView(Panel(state: monitor).background(Color(nsColor: .windowBackgroundColor))))
view.frame.size = view.fittingSize
let rect: NSRect = view.bounds
assert(rect.height >= 200 && (310...388).contains(rect.width))
let bitmap: NSBitmapImageRep = view.bitmapImageRepForCachingDisplay(in: rect)!
view.cacheDisplay(in: rect, to: bitmap)
try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "preview.png"))
print("Popover size", rect.size)
