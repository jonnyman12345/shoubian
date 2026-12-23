import SwiftUI
import AppKit

struct SystemInfoView: View {
    @ObservedObject var store: SystemInfoStore
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    @State private var copied = false

    var body: some View {
        VStack(spacing: 0) {
            topbar
            Rectangle().fill(Theme.hairline).frame(height: 1)
            HStack(spacing: 0) {
                leftArea
                Rectangle().fill(Color(hex: 0xEDEDF0)).frame(width: 1)
                rightRail
            }
        }
        .background(Color.white)
        .onAppear { store.refresh() }
        .onReceive(timer) { _ in store.tick() }
    }

    // MARK: top bar

    private var topbar: some View {
        HStack(spacing: 10) {
            Text("系统信息").font(.system(size: 19, weight: .semibold))
            Text(subtitleText)
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
            Spacer()
            ChipView(icon: "lock.fill", text: "本机读取 · 不联网")
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    private var subtitleText: String {
        let t = SystemFormat.time(store.snapshot.timestamp)
        return store.autoRefresh ? LF("实时监控 · 更新于 %@", t) : LF("已暂停 · 更新于 %@", t)
    }

    // MARK: left area

    private var leftArea: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                    cpuCard
                    memoryCard
                    diskCard
                    batteryCard
                }
                networkCard
                overviewCard
                footnote
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 26)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var cpuCard: some View {
        let s = store.snapshot
        let value = s.cpuUsage.map(SystemFormat.percent) ?? "—"
        let load = String(format: "%.2f / %.2f / %.2f", s.loadAverage.first ?? 0, s.loadAverage.dropFirst().first ?? 0, s.loadAverage.dropFirst(2).first ?? 0)
        let detail: String
        if let cpu = s.cpuUsage {
            detail = LF("%@ 核 · 负载 %@", String(s.coreCount), load)
        } else {
            detail = L("正在采样…")
        }
        return metricCard(title: "CPU",
                          subtitle: "处理器占用",
                          icon: "cpu",
                          colors: [Color(hex: 0x5CA8FF), Color(hex: 0x0B6FE0)],
                          value: value,
                          detail: detail,
                          progress: s.cpuUsage)
    }

    private var memoryCard: some View {
        let s = store.snapshot
        let pct = s.memoryTotal > 0 ? Double(s.memoryUsed) / Double(s.memoryTotal) : 0
        var detail = LF("已用 %@ · 共 %@", SystemFormat.memory(s.memoryUsed), SystemFormat.memory(s.memoryTotal))
        if s.swapTotal > 0 {
            detail += "\n" + LF("交换区 已用 %@ / %@", SystemFormat.memory(s.swapUsed), SystemFormat.memory(s.swapTotal))
        }
        return metricCard(title: "内存",
                          subtitle: "物理内存占用",
                          icon: "memorychip",
                          colors: [Color(hex: 0x52D3B8), Color(hex: 0x0E8F7E)],
                          value: SystemFormat.percent(pct),
                          detail: detail,
                          progress: pct)
    }

    private var diskCard: some View {
        let s = store.snapshot
        let used = s.diskTotal > s.diskFree ? s.diskTotal - s.diskFree : 0
        let pct = s.diskTotal > 0 ? Double(used) / Double(s.diskTotal) : 0
        let detail = LF("已用 %@ · 可用 %@ · 共 %@",
                        SystemFormat.storage(used),
                        SystemFormat.storage(s.diskFree),
                        SystemFormat.storage(s.diskTotal))
        return metricCard(title: "磁盘",
                          subtitle: "根卷存储空间",
                          icon: "internaldrive",
                          colors: [Color(hex: 0x8D9EFF), Color(hex: 0x4F5BD5)],
                          value: SystemFormat.percent(pct),
                          detail: detail,
                          progress: pct)
    }

    private var batteryCard: some View {
        let s = store.snapshot
        if let b = s.battery {
            let detail: String
            if b.isCharging {
                if let m = b.timeRemainingMinutes {
                    detail = LF("充电中 · 预计 %@ 充满", SystemFormat.duration(minutes: m))
                } else {
                    detail = L("充电中")
                }
            } else if b.isPluggedIn {
                detail = b.isCharged ? L("已充满 · 外接电源") : L("已接通电源")
            } else if let m = b.timeRemainingMinutes {
                detail = LF("使用电池 · 预计可用 %@", SystemFormat.duration(minutes: m))
            } else {
                detail = L("使用电池")
            }
            let colors: [Color] = b.level < 0.2 && !b.isCharging
                ? [Color(hex: 0xFF9A7A), Color(hex: 0xE5484D)]
                : [Color(hex: 0x5AD08A), Color(hex: 0x1B9E5A)]
            return metricCard(title: "电池",
                              subtitle: "内置电池",
                              icon: "battery.75percent",
                              colors: colors,
                              value: SystemFormat.percent(b.level),
                              detail: detail,
                              progress: b.level)
        }
        return metricCard(title: "电池",
                          subtitle: "内置电池",
                          icon: "battery.0percent",
                          colors: [Color(hex: 0xA7A7B0), Color(hex: 0x7C7C86)],
                          value: "—",
                          detail: L("未检测到内置电池（台式 Mac 或虚拟机）"),
                          progress: nil)
    }

    private func metricCard(title: String, subtitle: String, icon: String, colors: [Color],
                            value: String, detail: String, progress: Double?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 11) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white)
                    .frame(width: 34, height: 34)
                    .background(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(LocalizedStringKey(title)).font(.system(size: 14, weight: .semibold))
                    Text(LocalizedStringKey(subtitle)).font(.system(size: 10.5)).foregroundColor(Color(hex: 0x8A8A90))
                }
                Spacer(minLength: 4)
                Text(value)
                    .font(.system(size: 25, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Color(hex: 0x1D1D1F))
            }
            if let progress {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color(hex: 0xEFEFF3))
                        Capsule()
                            .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(5, geo.size.width * CGFloat(max(0, min(1, progress)))))
                    }
                }
                .frame(height: 7)
            }
            Text(detail)
                .font(.system(size: 11.5))
                .foregroundColor(Color(hex: 0x6E6E73))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 142, alignment: .topLeading)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE8E8EC), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.03), radius: 8, x: 0, y: 3)
    }

    private var networkSummary: String {
        guard let n = store.snapshot.network, !n.interfaceName.isEmpty else { return "" }
        return n.interfaceType.isEmpty ? n.interfaceName : "\(n.interfaceName) · \(L(n.interfaceType))"
    }

    private var networkCard: some View {
        let n = store.snapshot.network
        let connected = n?.isConnected ?? false
        let value: String = {
            guard n != nil else { return "—" }
            return connected ? L("已连接") : L("未连接")
        }()
        let detail: String = {
            guard let n else { return L("未检测到网络接口") }
            var lines: [String] = []
            let iface = n.interfaceType.isEmpty ? n.interfaceName : "\(n.interfaceName) · \(L(n.interfaceType))"
            let ipText: String
            if !n.ipv4.isEmpty {
                ipText = n.netmask.isEmpty ? n.ipv4 : "\(n.ipv4) / \(n.netmask)"
            } else if !n.ipv6.isEmpty {
                ipText = n.ipv6
            } else {
                ipText = "—"
            }
            lines.append(LF("%@ · IP %@", iface, ipText))
            if !n.router.isEmpty || !n.dns.isEmpty {
                lines.append(LF("网关 %@ · DNS %@", n.router.isEmpty ? "—" : n.router,
                                n.dns.isEmpty ? "—" : n.dns.joined(separator: ", ")))
            }
            if !n.mac.isEmpty {
                lines.append(LF("MAC %@ · 实时速率 ↑ %@ ↓ %@", n.mac,
                                SystemFormat.rate(n.txRate), SystemFormat.rate(n.rxRate)))
            } else {
                lines.append(LF("实时速率 ↑ %@ ↓ %@", SystemFormat.rate(n.txRate), SystemFormat.rate(n.rxRate)))
            }
            return lines.joined(separator: "\n")
        }()
        return metricCard(title: "网络信息",
                          subtitle: "本机网络连接",
                          icon: "network",
                          colors: [Color(hex: 0x53C4F5), Color(hex: 0x2563EB)],
                          value: value,
                          detail: detail,
                          progress: nil)
    }

    private var overviewCard: some View {
        let s = store.snapshot
        let load = String(format: "%.2f / %.2f / %.2f", s.loadAverage.first ?? 0, s.loadAverage.dropFirst().first ?? 0, s.loadAverage.dropFirst(2).first ?? 0)
        let cores = s.physicalCoreCount > 0
            ? LF("%@ 核（物理 %@ 核）", String(s.coreCount), String(s.physicalCoreCount))
            : LF("%@ 核", String(s.coreCount))
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("系统概况").font(.system(size: 14, weight: .semibold))
                Spacer()
                Text(LF("更新于 %@", SystemFormat.time(s.timestamp)))
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: 0x8A8A90))
            }
            Rectangle().fill(Color(hex: 0xEFEFF2)).frame(height: 1)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 18), GridItem(.flexible(), spacing: 18)], alignment: .leading, spacing: 12) {
                overviewRow("主机名称", s.hostName)
                overviewRow("芯片", s.chip)
                overviewRow("机型标识", s.model)
                overviewRow("处理器核心", cores)
                overviewRow("系统版本", s.osVersion)
                overviewRow("运行时间", SystemFormat.uptime(s.uptime))
                overviewRow("系统负载", load)
                overviewRow("采样时间", SystemFormat.time(s.timestamp))
                overviewRow("网络接口", networkSummary)
                overviewRow("本机 IPv4", s.network?.ipv4 ?? "")
                overviewRow("默认网关", s.network?.router ?? "")
                overviewRow("DNS 服务器", s.network?.dns.joined(separator: ", ") ?? "")
            }
        }
        .padding(18)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE8E8EC), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.03), radius: 8, x: 0, y: 3)
    }

    private func overviewRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(LocalizedStringKey(title))
                .font(.system(size: 11.5))
                .foregroundColor(Color(hex: 0x8A8A90))
                .frame(width: 76, alignment: .leading)
            Text(value.isEmpty ? "—" : value)
                .font(.system(size: 12))
                .foregroundColor(Color(hex: 0x2C2C2E))
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
                .help(value)
            Spacer(minLength: 0)
        }
    }

    private var footnote: some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle").font(.system(size: 10))
            Text("数据实时读取自 macOS 系统接口，仅在本机显示，不会上传到任何服务器")
                .font(.system(size: 11))
            Spacer()
        }
        .foregroundColor(Color(hex: 0x9A9AA0))
        .padding(.top, 2)
    }

    // MARK: right rail

    private var rightRail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 9) {
                    Text("监控设置").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                    Text("刷新间隔").font(.system(size: 11)).foregroundColor(Color(hex: 0x8A8A90))
                    Picker("", selection: $store.interval) {
                        Text("1 秒").tag(1.0)
                        Text("2 秒").tag(2.0)
                        Text("5 秒").tag(5.0)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    Toggle("自动刷新", isOn: $store.autoRefresh)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .font(.system(size: 12))
                }

                Button("立即刷新") {
                    store.refresh()
                }
                .buttonStyle(PrimaryButtonStyle())
                .frame(maxWidth: .infinity)

                Button(copied ? "已复制系统信息" : "复制系统信息") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(store.reportText, forType: .string)
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { copied = false }
                }
                .buttonStyle(GhostButtonStyle())
                .frame(maxWidth: .infinity)

                Rectangle().fill(Color(hex: 0xEBEBEF)).frame(height: 1)

                VStack(alignment: .leading, spacing: 9) {
                    Text("使用说明").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                    noteRow("CPU 占用为两次采样之间的平均利用率，首次采样约需 0.6 秒。")
                    noteRow("内存已用按活动监视器口径：App 内存 + 联动 + 压缩内存；交换区单独显示。")
                    noteRow("磁盘为系统根卷的总容量与可用空间，macOS 的可清除空间计入可用。")
                    noteRow("电池仅支持内置电池；接电源时显示充电状态与预计充满时间。")
                    noteRow("网络信息包含活动网卡的 IP、掩码、网关、DNS、MAC 和实时上下行速率；只读取本机信息，不发起外网请求。")
                    noteRow("全部数据在本机通过系统接口读取，不联网、不上传。")
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 24)
        }
        .frame(width: 278)
        .background(Color(hex: 0xFAFAFB))
    }

    private func noteRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Circle().fill(Color(hex: 0xB3B3BA)).frame(width: 3.5, height: 3.5).padding(.top, 5)
            Text(LocalizedStringKey(text))
                .font(.system(size: 11))
                .foregroundColor(Color(hex: 0x7C7C84))
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
