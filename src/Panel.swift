import SwiftUI

struct Panel: View {
    @ObservedObject var state: Monitor
    @State private var copied: Bool = false

    private func amount(_ bytes: UInt64) -> String {
        let unit: String = bytes >= 1_000_000_000 ? "GB" : (bytes >= 1_000_000 ? "MB" : "KB")
        let divisor: Double = unit == "GB" ? 1e9 : (unit == "MB" ? 1e6 : 1e3)
        return bytes == 0 ? "0 KB" : String(format: "%.2f %@", Double(bytes) / divisor, unit)
    }

    private func readout(_ name: String, _ bytes: UInt64) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.caption).foregroundStyle(.secondary)
            Text(amount(bytes)).font(.system(size: 17, weight: .medium, design: .rounded)).monospacedDigit()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 7) {
                Image(systemName: "globe.asia.australia.fill").font(.title2).foregroundStyle(
                    Color(nsColor: state.color))
                Text("ChatGPT 出口").font(.headline)
                Spacer()
                Text(state.status).font(.callout.weight(.medium))
                Circle().fill(Color(nsColor: state.color)).frame(width: 8, height: 8)
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(
                        state.exit.map { ($0.ip.contains(":") ? "IPv6" : "IPv4") + "  ·  " + $0.country }
                            ?? "IP 地址"
                    )
                    .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        guard let ip: String = state.exit?.ip else { return }
                        NSPasteboard.general.clearContents()
                        copied = NSPasteboard.general.setString(ip, forType: .string)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                    } label: {
                        Label(copied ? "已复制" : "复制", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }.buttonStyle(.borderless).disabled(state.exit == nil)
                }
                Text(state.exit?.ip ?? (state.failed ? "请检查代理和网络连接" : "正在查询…"))
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .lineLimit(1).minimumScaleFactor(0.82).textSelection(.enabled)
            }.padding(12).background(.quaternary.opacity(0.55), in: RoundedRectangle(cornerRadius: 10))
            HStack {
                Label("出口检测", systemImage: "pin").foregroundStyle(.secondary)
                Spacer()
                Button(state.reference == nil ? "设为基准 IP" : "清除基准 IP") {
                    state.reference = state.reference == nil ? state.exit?.ip : nil
                }.disabled(state.exit == nil && state.reference == nil).controlSize(.small)
            }.help(state.reference ?? "设置后，检测到不同的出口地址时显示红色。")
            HStack {
                Label("IP 检测间隔", systemImage: "timer").foregroundStyle(.secondary)
                Spacer()
                Picker("IP 检测间隔", selection: $state.interval) {
                    ForEach(CheckInterval.allCases, id: \.self) { (interval: CheckInterval) in
                        Text(interval.title).tag(interval)
                    }
                }.labelsHidden().pickerStyle(.menu).fixedSize()
            }.help("间隔越短，网络请求越多。检测失败时约 1 分钟后重试。")
            if Settings.tracksRoutes {
                HStack {
                    Label("AI 线路", systemImage: "arrow.triangle.branch").foregroundStyle(.secondary)
                    Spacer()
                    Text(state.line.rawValue).fontWeight(.medium)
                }.help("取自 FlClash 对本应用检测请求的记录，可能延迟约 1 分钟。")
            }
            Divider()
            HStack {
                Label("手机流量", systemImage: "iphone").font(.headline)
                Spacer()
                Text(
                    state.connected ? "USB IPv6 已连接" : (state.meter.last == nil ? "USB 未接入" : "USB 无公网 IPv6")
                )
                .foregroundStyle(.secondary).font(.caption)
            }
            HStack(spacing: 16) {
                readout("今天", state.meter.today)
                Divider().frame(height: 32)
                readout("本月", state.meter.month)
            }
            Text("仅统计运行期间 iPhone USB 的上传与下载").font(.caption).foregroundStyle(.secondary)
            Divider()
            HStack(spacing: 10) {
                if state.busy { ProgressView().controlSize(.small) }
                Text(
                    state.busy
                        ? "检测中…"
                        : (state.stamp.map { $0.formatted(date: .omitted, time: .standard) + " 检测" } ?? "等待检测")
                )
                .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button {
                    state.refresh()
                } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                }
                .disabled(state.busy).keyboardShortcut("r")
                Button("退出") { NSApp.terminate(nil) }.keyboardShortcut("q")
            }.controlSize(.small)
        }.padding(18).frame(minWidth: 310, maxWidth: 388).fixedSize(horizontal: true, vertical: true)
    }
}
