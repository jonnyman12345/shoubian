import SwiftUI
import AppKit

struct SystemSparkline: View {
    let values: [Double]
    var secondary: [Double] = []
    var maxValue: Double? = nil
    var minMax: Double = 0
    let color: Color
    var secondaryColor: Color? = nil
    var fill: Bool = true

    var body: some View {
        Canvas { ctx, size in
            guard size.width > 2, size.height > 2 else { return }
            let rawMax = maxValue ?? max((values + secondary).max() ?? 0, minMax)
            let top = max(rawMax * (maxValue == nil ? 1.15 : 1), 0.0001)

            var grid = Path()
            for i in 1...3 {
                let y = size.height * CGFloat(i) / 4
                grid.move(to: CGPoint(x: 0, y: y))
                grid.addLine(to: CGPoint(x: size.width, y: y))
            }
            ctx.stroke(grid, with: .color(Color(hex: 0xECECF0)), lineWidth: 1)

            func points(_ series: [Double]) -> [CGPoint] {
                guard !series.isEmpty else { return [] }
                let n = series.count
                return series.enumerated().map { idx, v in
                    let x = n == 1 ? size.width : size.width * CGFloat(idx) / CGFloat(n - 1)
                    let ratio = CGFloat(max(0, min(1, v / top)))
                    let y = size.height - 1 - ratio * (size.height - 2)
                    return CGPoint(x: x, y: y)
                }
            }

            func draw(_ series: [Double], _ c: Color, filled: Bool) {
                let pts = points(series)
                guard !pts.isEmpty else { return }
                if pts.count == 1 {
                    let dot = CGRect(x: pts[0].x - 1.5, y: pts[0].y - 1.5, width: 3, height: 3)
                    ctx.fill(Path(ellipseIn: dot), with: .color(c))
                    return
                }
                var line = Path()
                line.move(to: pts[0])
                for p in pts.dropFirst() { line.addLine(to: p) }
                if filled {
                    var area = line
                    area.addLine(to: CGPoint(x: pts[pts.count - 1].x, y: size.height))
                    area.addLine(to: CGPoint(x: pts[0].x, y: size.height))
                    area.closeSubpath()
                    ctx.fill(area, with: .linearGradient(
                        Gradient(colors: [c.opacity(0.26), c.opacity(0.02)]),
                        startPoint: CGPoint(x: 0, y: 0),
                        endPoint: CGPoint(x: 0, y: size.height)))
                }
                ctx.stroke(line, with: .color(c), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            }

            draw(values, color, filled: fill)
            if let sc = secondaryColor, !secondary.isEmpty {
                draw(secondary, sc, filled: false)
            }
        }
    }
}

struct SystemInfoView: View {
    @ObservedObject var store: SystemInfoStore
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    @State private var copied = false
    @State private var detail: SystemModule? = nil

    private var recent: [SystemHistoryPoint] { Array(store.history.suffix(60)) }

    var body: some View {
        VStack(spacing: 0) {
            topbar
            Rectangle().fill(Theme.hairline).frame(height: 1)
            if let detail {
                SystemInfoDetailView(store: store, module: $detail)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 0) {
                    leftArea
                    Rectangle().fill(Color(hex: 0xEDEDF0)).frame(width: 1)
                    rightRail
                }
            }
        }
        .background(Color.white)
        .onAppear { store.refresh() }
        .onReceive(timer) { _ in store.tick() }
        .onReceive(NotificationCenter.default.publisher(for: .shoubianSystemDetail)) { note in
            if let raw = note.object as? String, let m = SystemModule(rawValue: raw) {
                detail = m
            }
        }
    }

    // MARK: top bar

    private var topbar: some View {
        HStack(spacing: 10) {
            Text("系统信息").font(.system(size: 19, weight: .semibold))
            Text(subtitleText)
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
            Spacer()
            ChipView(icon: "thermometer.medium", text: LF("热状态：%@", SystemFormat.thermal(store.snapshot.thermalState)))
            ChipView(icon: "lock.fill", text: "本机读取 · 不联网")
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    private func openable(_ module: SystemModule) -> some ViewModifier {
        SystemCardOpenModifier(module: module, detail: $detail)
    }

    private var subtitleText: String {
        let t = SystemFormat.time(store.snapshot.timestamp)
        return store.autoRefresh ? LF("实时监控 · 更新于 %@", t) : LF("已暂停 · 更新于 %@", t)
    }

    // MARK: left area

    private var leftArea: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                    cpuCard.modifier(openable(.cpu))
                    gpuCard.modifier(openable(.gpu))
                    memoryCard.modifier(openable(.memory))
                    diskCard.modifier(openable(.disk))
                    batteryCard.modifier(openable(.sensors))
                    statusCard.modifier(openable(.sensors))
                }
                networkCard.modifier(openable(.network))
                overviewCard
                footnote
            }
            .padding(.horizontal, 24)
            .padding(.top, 18)
            .padding(.bottom, 26)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var cpuCard: some View {
        let s = store.snapshot
        let value = s.cpuUsage.map(SystemFormat.percent) ?? "—"
        let load = String(format: "%.2f / %.2f / %.2f", s.loadAverage.first ?? 0, s.loadAverage.dropFirst().first ?? 0, s.loadAverage.dropFirst(2).first ?? 0)
        let cores = s.physicalCoreCount > 0
            ? LF("%@ 核（物理 %@ 核）", String(s.coreCount), String(s.physicalCoreCount))
            : LF("%@ 核", String(s.coreCount))
        return infoCard(title: "CPU",
                        subtitle: "处理器占用",
                        icon: "cpu",
                        colors: [Color(hex: 0x5CA8FF), Color(hex: 0x0B6FE0)],
                        value: value) {
            if let p = s.cpuUsage {
                progressBar(p, colors: [Color(hex: 0x5CA8FF), Color(hex: 0x0B6FE0)])
            }
            SystemSparkline(values: recent.map(\.cpu), maxValue: 1, color: Color(hex: 0x2F86F6))
                .frame(height: 46)
            if !s.perCoreUsage.isEmpty {
                HStack(alignment: .bottom, spacing: 2) {
                    ForEach(Array(s.perCoreUsage.enumerated()), id: \.offset) { _, u in
                        Capsule()
                            .fill(LinearGradient(colors: [Color(hex: 0x5CA8FF), Color(hex: 0x0B6FE0)], startPoint: .top, endPoint: .bottom))
                            .opacity(0.35 + 0.65 * max(0, min(1, u)))
                            .frame(height: 4 + 16 * CGFloat(max(0, min(1, u))))
                    }
                }
                .frame(height: 20, alignment: .bottom)
                .clipShape(RoundedRectangle(cornerRadius: 2))
            }
            Text(s.cpuUsage == nil ? L("正在采样…") : LF("%@ · 负载 %@", cores, load))
                .font(.system(size: 11.5))
                .foregroundColor(Color(hex: 0x6E6E73))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func gpuDetail(_ gpu: GPUInfo) -> String {
        var parts: [String] = []
        if !gpu.name.isEmpty { parts.append(gpu.name) }
        if gpu.coreCount > 0 { parts.append(LF("%@ 核", String(gpu.coreCount))) }
        if let mem = gpu.memoryUsed { parts.append(LF("占用内存 %@", SystemFormat.memory(mem))) }
        return parts.isEmpty ? L("未检测到 GPU 数据") : parts.joined(separator: " · ")
    }

    private var gpuCard: some View {
        let gpu = store.snapshot.gpu
        let value = gpu?.usage.map(SystemFormat.percent) ?? "—"
        return infoCard(title: "GPU",
                        subtitle: "图形处理器",
                        icon: "cpu.fill",
                        colors: [Color(hex: 0xA78BFA), Color(hex: 0x6D28D9)],
                        value: value) {
            if let u = gpu?.usage {
                progressBar(u, colors: [Color(hex: 0xA78BFA), Color(hex: 0x6D28D9)])
            }
            SystemSparkline(values: recent.map(\.gpu), maxValue: 1, color: Color(hex: 0x7C5CE6))
                .frame(height: 46)
            if let gpu {
                Text(gpuDetail(gpu))
                    .font(.system(size: 11.5))
                    .foregroundColor(Color(hex: 0x6E6E73))
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text("未检测到 GPU 数据（虚拟机或不受支持的设备）")
                    .font(.system(size: 11.5))
                    .foregroundColor(Color(hex: 0x6E6E73))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var memoryCard: some View {
        let s = store.snapshot
        let pct = s.memoryTotal > 0 ? Double(s.memoryUsed) / Double(s.memoryTotal) : 0
        let pressure = SystemFormat.pressure(s.memoryPressureLevel)
        return infoCard(title: "内存",
                        subtitle: "物理内存占用",
                        icon: "memorychip",
                        colors: [Color(hex: 0x52D3B8), Color(hex: 0x0E8F7E)],
                        value: SystemFormat.percent(pct)) {
            progressBar(pct, colors: [Color(hex: 0x52D3B8), Color(hex: 0x0E8F7E)])
            SystemSparkline(values: recent.map(\.memory), maxValue: 1, color: Color(hex: 0x18A08B))
                .frame(height: 46)
            VStack(alignment: .leading, spacing: 4) {
                Text(LF("已用 %@ / 共 %@", SystemFormat.memory(s.memoryUsed), SystemFormat.memory(s.memoryTotal)))
                Text(LF("内存压力 %@%@", pressure, s.swapTotal > 0 ? LF(" · 交换区 %@ / %@", SystemFormat.memory(s.swapUsed), SystemFormat.memory(s.swapTotal)) : ""))
            }
            .font(.system(size: 11.5))
            .foregroundColor(Color(hex: 0x6E6E73))
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var diskCard: some View {
        let s = store.snapshot
        let used = s.diskTotal > s.diskFree ? s.diskTotal - s.diskFree : 0
        let pct = s.diskTotal > 0 ? Double(used) / Double(s.diskTotal) : 0
        return infoCard(title: "磁盘",
                        subtitle: "容量与读写活动",
                        icon: "internaldrive",
                        colors: [Color(hex: 0x8D9EFF), Color(hex: 0x4F5BD5)],
                        value: SystemFormat.percent(pct)) {
            progressBar(pct, colors: [Color(hex: 0x8D9EFF), Color(hex: 0x4F5BD5)])
            HStack(spacing: 12) {
                legendDot(color: Color(hex: 0x4F5BD5), text: LF("读 %@", SystemFormat.rate(s.diskReadRate)))
                legendDot(color: Color(hex: 0xF59E0B), text: LF("写 %@", SystemFormat.rate(s.diskWriteRate)))
                Spacer()
            }
            SystemSparkline(values: recent.map(\.diskRead),
                            secondary: recent.map(\.diskWrite),
                            minMax: 1024 * 1024,
                            color: Color(hex: 0x4F5BD5),
                            secondaryColor: Color(hex: 0xF59E0B),
                            fill: false)
                .frame(height: 42)
            Text(LF("已用 %@ · 可用 %@ · 共 %@", SystemFormat.storage(used), SystemFormat.storage(s.diskFree), SystemFormat.storage(s.diskTotal)))
                .font(.system(size: 11.5))
                .foregroundColor(Color(hex: 0x6E6E73))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var batteryCard: some View {
        let s = store.snapshot
        if let b = s.battery {
            let detail: String = batteryDetailText(b)
            let extra: String = batteryExtraText(b)
            let colors: [Color] = b.level < 0.2 && !b.isCharging
                ? [Color(hex: 0xFF9A7A), Color(hex: 0xE5484D)]
                : [Color(hex: 0x5AD08A), Color(hex: 0x1B9E5A)]
            infoCard(title: "电池",
                     subtitle: "内置电池",
                     icon: b.isCharging ? "battery.75percent" : "battery.50percent",
                     colors: colors,
                     value: SystemFormat.percent(b.level)) {
                progressBar(b.level, colors: colors)
                Text(detail)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(Color(hex: 0x3A3A3C))
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !extra.isEmpty {
                    Text(extra)
                        .font(.system(size: 11.5))
                        .foregroundColor(Color(hex: 0x6E6E73))
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Spacer(minLength: 0)
            }
        } else {
            infoCard(title: "电池",
                     subtitle: "内置电池",
                     icon: "battery.0percent",
                     colors: [Color(hex: 0xA7A7B0), Color(hex: 0x7C7C86)],
                     value: "—") {
                progressBar(0, colors: [Color(hex: 0xD8D8DE), Color(hex: 0xB8B8C0)])
                Text("未检测到内置电池（台式 Mac 或虚拟机）")
                    .font(.system(size: 11.5))
                    .foregroundColor(Color(hex: 0x6E6E73))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 0)
            }
        }
    }

    private func batteryExtraText(_ b: BatteryStatus) -> String {
        var parts: [String] = []
        if let h = b.health { parts.append(LF("健康度 %@", SystemFormat.percent(h))) }
        if let c = b.cycleCount { parts.append(LF("循环 %@ 次", String(c))) }
        if let t = b.temperature { parts.append(LF("温度 %@", SystemFormat.temperature(t))) }
        return parts.joined(separator: " · ")
    }

    private func batteryDetailText(_ b: BatteryStatus) -> String {
        if b.isCharging {
            if let m = b.timeRemainingMinutes { return LF("充电中 · 预计 %@ 充满", SystemFormat.duration(minutes: m)) }
            return L("充电中")
        } else if b.isPluggedIn {
            return b.isCharged ? L("已充满 · 外接电源") : L("已接通电源")
        } else if let m = b.timeRemainingMinutes {
            return LF("使用电池 · 预计可用 %@", SystemFormat.duration(minutes: m))
        }
        return L("使用电池")
    }

    private var statusCard: some View {
        let s = store.snapshot
        let thermal = SystemFormat.thermal(s.thermalState)
        let thermalColor: [Color] = {
            switch s.thermalState {
            case .critical: return [Color(hex: 0xFF8A80), Color(hex: 0xD93025)]
            case .serious: return [Color(hex: 0xFFB74D), Color(hex: 0xE07B00)]
            case .fair: return [Color(hex: 0xFFD54F), Color(hex: 0xD9A300)]
            default: return [Color(hex: 0x6EE7B7), Color(hex: 0x059669)]
            }
        }()
        var lines: [String] = []
        lines.append(LF("内存压力 %@", SystemFormat.pressure(s.memoryPressureLevel)))
        if let t = s.battery?.temperature { lines.append(LF("电池温度 %@", SystemFormat.temperature(t))) }
        lines.append(LF("运行时间 %@", SystemFormat.uptime(s.uptime)))
        return infoCard(title: "传感器 / 热状态",
                        subtitle: "来自 macOS 温度与压力管理",
                        icon: "thermometer.medium",
                        colors: thermalColor,
                        value: thermal) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(lines, id: \.self) { line in
                    HStack(spacing: 7) {
                        Circle().fill(thermalColor[1].opacity(0.75)).frame(width: 5, height: 5)
                        Text(line).font(.system(size: 12)).foregroundColor(Color(hex: 0x4A4A4F))
                        Spacer(minLength: 0)
                    }
                }
                Spacer(minLength: 0)
                Text(LF("已记录 %@ 个采样点", String(store.history.count)))
                    .font(.system(size: 10.5))
                    .foregroundColor(Color(hex: 0x9A9AA0))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: cards

    private func infoCard<Content: View>(title: String, subtitle: String, icon: String, colors: [Color],
                                         value: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 11) {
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
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Text(value)
                    .font(.system(size: 24, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Color(hex: 0x1D1D1F))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 206, alignment: .topLeading)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE8E8EC), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.03), radius: 8, x: 0, y: 3)
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "chevron.right")
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(Color(hex: 0xB0B0B8))
                .padding(12)
        }
    }

    private func progressBar(_ progress: Double, colors: [Color]) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(hex: 0xEFEFF3))
                Capsule()
                    .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(5, geo.size.width * CGFloat(max(0, min(1, progress)))))
            }
        }
        .frame(height: 6)
    }

    private func legendDot(color: Color, text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text).font(.system(size: 10.5)).foregroundColor(Color(hex: 0x6E6E73)).monospacedDigit()
        }
    }

    private var networkSummary: String {
        guard let n = store.snapshot.network, !n.interfaceName.isEmpty else { return "" }
        return n.interfaceType.isEmpty ? n.interfaceName : "\(n.interfaceName) · \(L(n.interfaceType))"
    }

    private var networkCard: some View {
        let s = store.snapshot
        let n = s.network
        let connected = n?.isConnected ?? false
        let value: String = {
            guard n != nil else { return "—" }
            return connected ? L("已连接") : L("未连接")
        }()
        return infoCard(title: "网络信息",
                        subtitle: "接口 · 地址 · 实时吞吐",
                        icon: "network",
                        colors: [Color(hex: 0x53C4F5), Color(hex: 0x2563EB)],
                        value: value) {
            if let n {
                HStack(spacing: 16) {
                    legendDot(color: Color(hex: 0x2563EB), text: LF("↓ 下载 %@", SystemFormat.rate(n.rxRate)))
                    legendDot(color: Color(hex: 0xF97316), text: LF("↑ 上传 %@", SystemFormat.rate(n.txRate)))
                    Spacer()
                    let iface = n.interfaceType.isEmpty ? n.interfaceName : "\(n.interfaceName) · \(L(n.interfaceType))"
                    Text(iface).font(.system(size: 11)).foregroundColor(Color(hex: 0x8A8A90))
                }
                SystemSparkline(values: recent.map(\.netRx),
                                secondary: recent.map(\.netTx),
                                minMax: 1024 * 10,
                                color: Color(hex: 0x2563EB),
                                secondaryColor: Color(hex: 0xF97316),
                                fill: true)
                    .frame(height: 64)
                Rectangle().fill(Color(hex: 0xF0F0F3)).frame(height: 1)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 18), GridItem(.flexible(), spacing: 18)], alignment: .leading, spacing: 9) {
                    networkRow("本机 IPv4", n.ipv4.isEmpty ? (n.ipv6.isEmpty ? "—" : n.ipv6) : (n.netmask.isEmpty ? n.ipv4 : "\(n.ipv4) / \(n.netmask)"))
                    networkRow("网关 / DNS", "\(n.router.isEmpty ? "—" : n.router) · \(n.dns.isEmpty ? "—" : n.dns.joined(separator: ", "))")
                    networkRow("MAC 地址", n.mac)
                    networkRow("累计流量", "↑ \(SystemFormat.storage(n.txBytes))  ↓ \(SystemFormat.storage(n.rxBytes))")
                }
            } else {
                Text("未检测到网络接口")
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: 0x8A8A90))
            }
        }
    }

    private func networkRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(LocalizedStringKey(title))
                .font(.system(size: 11))
                .foregroundColor(Color(hex: 0x8A8A90))
                .frame(width: 68, alignment: .leading)
            Text(value.isEmpty ? "—" : value)
                .font(.system(size: 11.5))
                .foregroundColor(Color(hex: 0x2C2C2E))
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
                .help(value)
            Spacer(minLength: 0)
        }
    }

    private var overviewCard: some View {
        let s = store.snapshot
        let load = String(format: "%.2f / %.2f / %.2f", s.loadAverage.first ?? 0, s.loadAverage.dropFirst().first ?? 0, s.loadAverage.dropFirst(2).first ?? 0)
        let cores = s.physicalCoreCount > 0
            ? LF("%@ 核（物理 %@ 核）", String(s.coreCount), String(s.physicalCoreCount))
            : LF("%@ 核", String(s.coreCount))
        let gpuText: String = {
            guard let g = s.gpu else { return "" }
            var parts: [String] = []
            if !g.name.isEmpty { parts.append(g.name) }
            if g.coreCount > 0 { parts.append(LF("%@ 核", String(g.coreCount))) }
            return parts.joined(separator: " · ")
        }()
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
                overviewRow("图形处理器", gpuText)
                overviewRow("机型标识", s.model)
                overviewRow("处理器核心", cores)
                overviewRow("系统版本", s.osVersion)
                overviewRow("运行时间", SystemFormat.uptime(s.uptime))
                overviewRow("系统负载", load)
                overviewRow("网络接口", networkSummary)
                overviewRow("本机 IPv4", s.network?.ipv4 ?? "")
                overviewRow("默认网关", s.network?.router ?? "")
                overviewRow("DNS 服务器", s.network?.dns.joined(separator: ", ") ?? "")
                overviewRow("内存压力", SystemFormat.pressure(s.memoryPressureLevel))
                overviewRow("热状态", SystemFormat.thermal(s.thermalState))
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
                    Text("监控项目").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                    moduleRow("cpu", "CPU", "总占用、每核心占用与趋势", [Color(hex: 0x5CA8FF), Color(hex: 0x0B6FE0)])
                    moduleRow("cpu.fill", "GPU", "利用率、核心数与显存占用", [Color(hex: 0xA78BFA), Color(hex: 0x6D28D9)])
                    moduleRow("memorychip", "内存", "已用、交换区与内存压力", [Color(hex: 0x52D3B8), Color(hex: 0x0E8F7E)])
                    moduleRow("internaldrive", "磁盘", "容量、读写速率与趋势", [Color(hex: 0x8D9EFF), Color(hex: 0x4F5BD5)])
                    moduleRow("network", "网络", "上下行吞吐、IP 与网关", [Color(hex: 0x53C4F5), Color(hex: 0x2563EB)])
                    moduleRow("thermometer.medium", "传感器", "热状态、内存压力与电池温度", [Color(hex: 0x6EE7B7), Color(hex: 0x059669)])
                }

                Rectangle().fill(Color(hex: 0xEBEBEF)).frame(height: 1)

                VStack(alignment: .leading, spacing: 9) {
                    Text("使用说明").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                    noteRow("参考 Stats 的监控面板：增加 GPU、磁盘读写、传感器状态与实时趋势曲线。")
                    noteRow("CPU 占用为两次采样之间的平均利用率，首次采样约需 0.6 秒；每根小柱代表一个逻辑核心。")
                    noteRow("内存已用按活动监视器口径：App 内存 + 联动 + 压缩内存；交换区与内存压力单独显示。")
                    noteRow("GPU 利用率与显存读取自 IOAccelerator；磁盘读写按系统根卷统计；部分虚拟机可能没有数据。")
                    noteRow("趋势曲线保留最近 180 个采样点，卡片展示最近 60 个点；刷新间隔越长，时间跨度越大。")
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

    private func moduleRow(_ icon: String, _ title: String, _ detail: String, _ colors: [Color]) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.white)
                .frame(width: 22, height: 22)
                .background(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(LocalizedStringKey(title)).font(.system(size: 11.5, weight: .semibold)).foregroundColor(Color(hex: 0x3A3A3C))
                Text(LocalizedStringKey(detail)).font(.system(size: 10.5)).foregroundColor(Color(hex: 0x8A8A90))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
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


private struct SystemCardOpenModifier: ViewModifier {
    let module: SystemModule
    @Binding var detail: SystemModule?

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .onTapGesture { detail = module }
            .onHover { inside in
                if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }
    }
}
