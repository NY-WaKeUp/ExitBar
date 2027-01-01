import AppKit
import SwiftUI

enum CheckInterval: Int, CaseIterable {
    case halfMinute = 30, minute = 60, twoMinutes = 120, fiveMinutes = 300

    var title: String { rawValue < 60 ? "\(rawValue) 秒" : "\(rawValue / 60) 分钟" }
}

@MainActor
final class Monitor: ObservableObject {
    @Published var interval: CheckInterval {
        didSet { defaults.set(interval.rawValue, forKey: "checkSeconds") }
    }
    @Published var exit: Exit?
    @Published var line: Line = .unknown
    @Published var busy: Bool = false
    @Published var failed: Bool = false
    @Published var stamp: Date?
    @Published var connected: Bool = false
    @Published var meter: Meter
    var changed: () -> Void = {}
    private var baseline: Evidence?
    private var deadline: Date = .distantPast
    private var transitionCheck: Date?
    var next: Date {
        if let transitionCheck: Date = transitionCheck { return transitionCheck }
        guard let stamp: Date = stamp else { return .distantPast }
        return stamp.addingTimeInterval(failed ? 60 : TimeInterval(interval.rawValue))
    }
    private var generation: Int = 0
    private var currentTask: Task<Void, Never>?
    private let defaults: UserDefaults
    @Published var reference: String? {
        didSet {
            defaults.set(reference, forKey: "referenceIP")
            changed()
        }
    }
    private var usb: String? = Settings.usbDevice()
    private var nextLookup: Date = .distantPast

    init(defaults d: UserDefaults = .standard) {
        defaults = d
        interval = CheckInterval(rawValue: d.integer(forKey: "checkSeconds")) ?? .minute
        reference = d.string(forKey: "referenceIP")
        meter = Meter(
            day: d.string(forKey: "day") ?? dayKey(Date()),
            today: (d.object(forKey: "today") as? NSNumber)?.uint64Value ?? 0,
            month: (d.object(forKey: "month") as? NSNumber)?.uint64Value ?? 0)
    }

    var menuBarTitle: String {
        guard let exit: Exit = exit else { return failed ? "IP !" : "IP …" }
        return exit.country + " " + exit.ip
    }

    var color: NSColor {
        if failed || (reference != nil && exit != nil && reference != exit?.ip) { return .systemRed }
        guard exit != nil else { return .systemGray }
        if !Settings.tracksRoutes { return .systemGreen }
        if line == .usb { return .systemGreen }
        if line == .wifi { return .systemOrange }
        return .systemGray
    }

    var status: String {
        if failed { return "检测失败" }
        guard let value: Exit = exit else { return "检测中" }
        guard let reference: String = reference else { return "已连接" }
        return value.ip == reference ? "与基准一致" : "出口已变化"
    }

    func tick() {
        let now: Date = Date()
        if now >= nextLookup {
            usb = Settings.usbDevice()
            nextLookup = now.addingTimeInterval(60)
        }
        let counter: Counter? = usb.flatMap { Counter.read($0) }
        let previous: UInt32? = meter.last?.index
        let ready: Bool = counter != nil && usb.map { Counter.hasIPv6($0) } == true
        let transition: Bool = previous != counter?.index || connected != ready
        if connected != ready { connected = ready }
        var updated: Meter = meter
        updated.update(counter, on: dayKey(now))
        if updated.day != meter.day || updated.today != meter.today {
            defaults.set(updated.day, forKey: "day")
            defaults.set(updated.today, forKey: "today")
            defaults.set(updated.month, forKey: "month")
        }
        if updated.day != meter.day || updated.last != meter.last { meter = updated }
        if transition {
            currentTask?.cancel()
            generation += 1
            busy = false
            baseline = nil
            line = .unknown
            transitionCheck = now.addingTimeInterval(20)
            changed()
        }
        if let old: Evidence = baseline {
            if now > deadline {
                baseline = nil
                line = .unknown
                changed()
            } else if let sample: Evidence = Evidence.read(), sample.bytes != old.bytes {
                line = sample.changed(since: old, usbAvailable: connected)
                baseline = nil
                changed()
            }
        }
        if now >= next && !busy { refresh() }
    }

    func refresh() {
        guard !busy else { return }
        busy = true
        failed = false
        generation += 1
        let token: Int = generation
        let before: Evidence? = Evidence.read()
        transitionCheck = nil
        changed()
        currentTask = Task {
            do {
                let result: Exit = try await Exit.probe()
                guard token == generation else { return }
                // Fast checks can overlap a pending FlClash statistics flush.
                if result != exit || before == nil {
                    line = .unknown
                    baseline = nil
                }
                exit = result
                if baseline == nil {
                    baseline = before
                    deadline = Date().addingTimeInterval(95)
                }
            } catch {
                guard token == generation else { return }
                failed = true
                exit = nil
                line = .unknown
                baseline = nil
            }
            stamp = Date()
            busy = false
            changed()
        }
    }
}
