import Darwin
import Foundation
import Network
import SQLite3
import SystemConfiguration

enum Settings {
    // Leave nil to respect the Mac's network settings. Set a local HTTP CONNECT port to override.
    static let proxyPort: UInt16? = nil
    // Set both node prefixes to enable read-only FlClash route detection.
    static let usbNodePrefix: String = ""
    static let wifiNodePrefix: String = ""
    // Override the BSD name only if the network service was renamed.
    static let interfaceOverride: String? = nil

    static var tracksRoutes: Bool {
        !usbNodePrefix.isEmpty && !wifiNodePrefix.isEmpty && !usbNodePrefix.hasPrefix(wifiNodePrefix)
            && !wifiNodePrefix.hasPrefix(usbNodePrefix)
    }

    static func usbDevice() -> String? {
        if let name: String = interfaceOverride { return name }
        guard let prefs: SCPreferences = SCPreferencesCreate(nil, "ExitBar" as CFString, nil),
            let services: [SCNetworkService] = SCNetworkServiceCopyAll(prefs) as? [SCNetworkService]
        else { return nil }
        for service: SCNetworkService in services
        where SCNetworkServiceGetName(service) as String? == "iPhone USB" {
            if let interface: SCNetworkInterface = SCNetworkServiceGetInterface(service) {
                return SCNetworkInterfaceGetBSDName(interface) as String?
            }
        }
        return nil
    }
}

struct Exit: Equatable, Sendable {
    let ip: String
    let country: String
    init?(_ data: Data) {
        guard data.count <= 4096, let raw: String = String(data: data, encoding: .utf8) else { return nil }
        let lines: [Substring] = raw.split(whereSeparator: \.isNewline)
        guard let addr: Substring = lines.first(where: { $0.hasPrefix("ip=") }),
            let region: Substring = lines.first(where: { $0.hasPrefix("loc=") })
        else { return nil }
        let text: String = String(addr.dropFirst(3))
        guard !text.contains("\0") else { return nil }
        if let v6: IPv6Address = IPv6Address(text), v6.interface == nil {
            ip = v6.debugDescription
        } else if let v4: IPv4Address = IPv4Address(text), v4.interface == nil {
            ip = v4.debugDescription
        } else {
            return nil
        }
        country = String(region.dropFirst(4))
        guard country.utf8.count == 2 && country.utf8.allSatisfy({ (65...90).contains($0) }) else {
            return nil
        }
    }

    // A fresh CONNECT tunnel tests the current policy, not an old keep-alive connection.
    static func probe() async throws -> Exit {
        let config: URLSessionConfiguration = .ephemeral
        if let port: UInt16 = Settings.proxyPort {
            guard port > 0, let endpoint: NWEndpoint.Port = NWEndpoint.Port(rawValue: port) else {
                throw URLError(.badURL)
            }
            config.proxyConfigurations = [
                ProxyConfiguration(httpCONNECTProxy: .hostPort(host: "127.0.0.1", port: endpoint))
            ]
        }
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForResource = 9
        let session: URLSession = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let url: URL = URL(string: "https://chatgpt.com/cdn-cgi/trace")!
        let reply: (Data, URLResponse) = try await session.data(from: url)
        guard let http: HTTPURLResponse = reply.1 as? HTTPURLResponse,
            http.statusCode == 200, http.url == url, let result: Exit = Exit(reply.0)
        else {
            throw URLError(.badServerResponse)
        }
        return result
    }
}

enum Line: String, Hashable, Sendable {
    case usb = "iPhone USB · IPv6"
    case wifi = "Wi-Fi"
    case other = "其他线路"
    case unknown = "待确认"
}

// Read only this process's ChatGPT counters. FlClash flushes them in batches.
struct Evidence: Sendable {
    let day: String
    var bytes: [Line: Int64] = [:]

    static func read() -> Evidence? {
        guard Settings.tracksRoutes else { return nil }
        let path: String = NSHomeDirectory() + "/Library/Application Support/com.follow.clash/usage.sqlite"
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { return nil }
        let sql: String = """
            SELECT node, SUM(up+down)
            FROM usage_records WHERE day=?1 AND app='ExitBar' AND host='chatgpt.com' GROUP BY node
            """
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        let key: String = dayKey(Date())
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK,
            let day: Int32 = Int32(key), sqlite3_bind_int(statement, 1, day) == SQLITE_OK
        else { return nil }
        var result: Evidence = Evidence(day: key)
        var code: Int32 = sqlite3_step(statement)
        while code == SQLITE_ROW {
            guard let text: UnsafePointer<UInt8> = sqlite3_column_text(statement, 0) else { return nil }
            let node: String = String(cString: text)
            let line: Line =
                node.hasPrefix(Settings.usbNodePrefix)
                ? .usb : (node.hasPrefix(Settings.wifiNodePrefix) ? .wifi : .other)
            result.bytes[line, default: 0] += sqlite3_column_int64(statement, 1)
            code = sqlite3_step(statement)
        }
        return code == SQLITE_DONE ? result : nil
    }
    func changed(since before: Evidence, usbAvailable: Bool) -> Line {
        guard day == before.day else { return .unknown }
        let hits: [Line] = bytes.keys.filter { bytes[$0, default: 0] > before.bytes[$0, default: 0] }
        guard hits.count == 1, let line: Line = hits.first, line != .usb || usbAvailable else {
            return .unknown
        }
        return line
    }
}

func dayKey(_ date: Date) -> String {
    let parts: DateComponents = Calendar(identifier: .gregorian).dateComponents(in: .current, from: date)
    return String(format: "%04d%02d%02d", parts.year!, parts.month!, parts.day!)
}

struct Counter: Equatable {
    let index: UInt32
    let received: UInt64
    let sent: UInt64
    static func read(_ device: String) -> Counter? {
        let index: UInt32 = if_nametoindex(device)
        guard index != 0 else { return nil }
        var mib: [Int32] = [CTL_NET, PF_LINK, NETLINK_GENERIC, IFMIB_IFDATA, Int32(index), IFDATA_GENERAL]
        var record: ifmibdata = ifmibdata()
        var size: Int = MemoryLayout<ifmibdata>.size
        guard sysctl(&mib, UInt32(mib.count), &record, &size, nil, 0) == 0,
            size == MemoryLayout<ifmibdata>.size
        else { return nil }
        return Counter(index: index, received: record.ifmd_data.ifi_ibytes, sent: record.ifmd_data.ifi_obytes)
    }

    static func hasIPv6(_ device: String) -> Bool {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0 else { return false }
        defer { freeifaddrs(first) }
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let ptr: UnsafeMutablePointer<ifaddrs> = cursor {
            let entry: ifaddrs = ptr.pointee
            cursor = entry.ifa_next
            guard entry.ifa_flags & UInt32(IFF_UP) != 0, String(cString: entry.ifa_name) == device,
                let addr: UnsafeMutablePointer<sockaddr> = entry.ifa_addr, addr.pointee.sa_family == AF_INET6
            else { continue }
            let high: UInt8 = addr.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) {
                $0.pointee.sin6_addr.__u6_addr.__u6_addr8.0
            }
            if high & 0xe0 == 0x20 { return true }
        }
        return false
    }
}

struct Meter {
    var day: String
    var today: UInt64
    var month: UInt64
    var last: Counter?
    mutating func update(_ sample: Counter?, on key: String) {
        defer { last = sample }
        if key.prefix(6) != day.prefix(6) { month = 0 }
        if key != day {
            today = 0
            day = key
        }
        guard let old: Counter = last, let next: Counter = sample, old.index == next.index,
            next.received >= old.received, next.sent >= old.sent
        else { return }
        let delta: UInt64 = (next.received - old.received) + (next.sent - old.sent)
        today += delta
        month += delta
    }
}
