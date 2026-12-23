import SwiftUI
import AppKit

enum SystemModule: String, CaseIterable, Identifiable {
    case cpu, gpu, memory, disk, sensors, network
    var id: String { rawValue }
    var titleKey: String {
        switch self {
        case .cpu: return "CPU"
        case .gpu: return "GPU"
        case .memory: return "内存"
        case .disk: return "磁盘"
        case .sensors: return "传感器"
        case .network: return "网络"
        }
    }
    var icon: String {
        switch self {
        case .cpu: return "cpu"
        case .gpu: return "cpu.fill"
        case .memory: return "memorychip"
        case .disk: return "internaldrive"
        case .sensors: return "thermometer.medium"
        case .network: return "network"
        }
    }
    var colors: [Color] {
        switch self {
        case .cpu: return [Color(hex: 0x5CA8FF), Color(hex: 0x0B6FE0)]
        case .gpu: return [Color(hex: 0xA78BFA), Color(hex: 0x6D28D9)]
        case .memory: return [Color(hex: 0x52D3B8), Color(hex: 0x0E8F7E)]
        case .disk: return [Color(hex: 0x8D9EFF), Color(hex: 0x4F5BD5)]
        case .sensors: return [Color(hex: 0x6EE7B7), Color(hex: 0x059669)]
        case .network: return [Color(hex: 0x53C4F5), Color(hex: 0x2563EB)]
        }
    }
}

struct SystemRingGauge: View {
    let value: Double
    let colors: [Color]
    let text: String
    var size: CGFloat = 96
    var lineWidth: CGFloat = 9

    var body: some View {
        ZStack {
            Circle().stroke(Color(hex: 0xEFEFF3), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.002, min(1, value)))
                .stroke(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(text)
                .font(.system(size: size * 0.22, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(Color(hex: 0x1D1D1F))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .padding(.horizontal, 8)
        }
        .frame(width: size, height: size)
    }
}

struct SystemRangeSelector: View {
    @Binding var range: HistoryRange

    var body: some View {
        HStack(spacing: 2) {
            ForEach(HistoryRange.allCases) { r in
                Button {
                    range = r
                } label: {
                    Text(r.title)
                        .font(.system(size: 10.5, weight: range == r ? .semibold : .regular))
                        .foregroundColor(range == r ? .white : Color(hex: 0x6E6E73))
                        .padding(.horizontal, 8)
                        .frame(height: 22)
                        .background(range == r ? Color(hex: 0x2563EB) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(Color(hex: 0xF2F2F5), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct SystemDetailChart: View {
    @ObservedObject var store: SystemInfoStore
    @Binding var range: HistoryRange
    let title: String
    let primary: KeyPath<SystemHistoryPoint, Double>
    var secondary: KeyPath<SystemHistoryPoint, Double>? = nil
    let primaryColor: Color
    var secondaryColor: Color? = nil
    var maxValue: Double? = nil
    var minMax: Double = 0
    var legendPrimary: String? = nil
    var legendSecondary: String? = nil

    var body: some View {
        let pts = store.history(for: range)
        let values = pts.map { $0[keyPath: primary] }
        let sec = secondary.map { kp in pts.map { $0[keyPath: kp] } } ?? []
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(LocalizedStringKey(title))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Color(hex: 0x2C2C2E))
                Spacer()
                SystemRangeSelector(range: $range)
            }
            if legendPrimary != nil || legendSecondary != nil {
                HStack(spacing: 14) {
                    if let l = legendPrimary { legendItem(primaryColor, l) }
                    if let l = legendSecondary, let sc = secondaryColor { legendItem(sc, l) }
                    Spacer()
                }
            }
            SystemSparkline(values: values,
                            secondary: sec,
                            maxValue: maxValue,
                            minMax: minMax,
                            color: primaryColor,
                            secondaryColor: secondaryColor,
                            fill: true)
                .frame(height: 132)
            HStack {
                Text(pts.first.map { SystemFormat.time($0.date) } ?? "—")
                Spacer()
                Text(pts.last.map { SystemFormat.time($0.date) } ?? "—")
            }
            .font(.system(size: 10))
            .foregroundColor(Color(hex: 0x9A9AA0))
            .monospacedDigit()
        }
        .padding(16)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE8E8EC), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.03), radius: 8, x: 0, y: 3)
    }

    private func legendItem(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text).font(.system(size: 10.5)).foregroundColor(Color(hex: 0x6E6E73)).monospacedDigit()
        }
    }
}

enum SystemProcessMode {
    case cpu, memory, network, disk
}

struct SystemProcessTable: View {
    let items: [ProcessSample]
    let mode: SystemProcessMode

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(Color(hex: 0xEFEFF2)).frame(height: 1)
            if items.isEmpty {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text("正在采样进程…").font(.system(size: 11.5)).foregroundColor(Color(hex: 0x8A8A90))
                    Spacer()
                }
                .padding(.vertical, 14)
            } else {
                ForEach(items.prefix(8)) { p in
                    row(p)
                    Rectangle().fill(Color(hex: 0xF4F4F6)).frame(height: 1)
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("进程").frame(maxWidth: .infinity, alignment: .leading)
            Text("PID").frame(width: 52, alignment: .trailing)
            if mode == .network {
                Text("↑ 上传").frame(width: 74, alignment: .trailing)
                Text("↓ 下载").frame(width: 74, alignment: .trailing)
            } else if mode == .disk {
                Text("读取").frame(width: 74, alignment: .trailing)
                Text("写入").frame(width: 74, alignment: .trailing)
            } else {
                Text("用量").frame(width: 110, alignment: .trailing)
            }
        }
        .font(.system(size: 10.5))
        .foregroundColor(Color(hex: 0x8A8A90))
        .padding(.bottom, 7)
    }

    private func row(_ p: ProcessSample) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 7) {
                processIcon(p.pid)
                Text(p.name)
                    .font(.system(size: 11.5))
                    .foregroundColor(Color(hex: 0x2C2C2E))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(String(p.pid))
                .font(.system(size: 10.5))
                .monospacedDigit()
                .foregroundColor(Color(hex: 0x8A8A90))
                .frame(width: 52, alignment: .trailing)
            if mode == .network || mode == .disk {
                let first = mode == .network ? p.upRate : p.diskReadRate
                let second = mode == .network ? p.downRate : p.diskWriteRate
                let firstColor = mode == .network ? Color(hex: 0xD9534F) : Color(hex: 0x2563EB)
                let secondColor = mode == .network ? Color(hex: 0x2563EB) : Color(hex: 0xD9534F)
                Text(SystemFormat.rate(first))
                    .font(.system(size: 10.5)).monospacedDigit()
                    .foregroundColor(firstColor)
                    .frame(width: 74, alignment: .trailing)
                Text(SystemFormat.rate(second))
                    .font(.system(size: 10.5)).monospacedDigit()
                    .foregroundColor(secondColor)
                    .frame(width: 74, alignment: .trailing)
            } else {
                HStack(spacing: 6) {
                    GeometryReader { geo in
                        ZStack(alignment: .trailing) {
                            Capsule().fill(Color(hex: 0xF0F0F3))
                            Capsule()
                                .fill(mode == .cpu ? Color(hex: 0x2563EB) : Color(hex: 0x0E8F7E))
                                .frame(width: max(3, geo.size.width * barFraction(p)))
                        }
                    }
                    .frame(width: 46, height: 5)
                    Text(mode == .cpu ? String(format: "%.1f%%", p.cpu) : SystemFormat.memory(p.memory))
                        .font(.system(size: 10.5)).monospacedDigit()
                        .foregroundColor(Color(hex: 0x3A3A3C))
                        .frame(width: 58, alignment: .trailing)
                        .lineLimit(1)
                }
                .frame(width: 110, alignment: .trailing)
            }
        }
        .padding(.vertical, 6)
    }

    private func barFraction(_ p: ProcessSample) -> CGFloat {
        let maxVal: Double
        if mode == .cpu {
            maxVal = max(1, items.map(\.cpu).max() ?? 1)
            return CGFloat(max(0, min(1, p.cpu / maxVal)))
        } else {
            maxVal = Double(max(1, items.map(\.memory).max() ?? 1))
            return CGFloat(max(0, min(1, Double(p.memory) / maxVal)))
        }
    }

    @ViewBuilder
    private func processIcon(_ pid: Int32) -> some View {
        if let app = NSRunningApplication(processIdentifier: pid), let icon = app.icon {
            Image(nsImage: icon).resizable().interpolation(.high).frame(width: 17, height: 17)
        } else {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 11))
                .foregroundColor(Color(hex: 0xA7A7B0))
                .frame(width: 17, height: 17)
        }
    }
}

struct SystemInfoDetailView: View {
    @ObservedObject var store: SystemInfoStore
    @Binding var module: SystemModule?
    @State private var range: HistoryRange = .live

    var body: some View {
        VStack(spacing: 0) {
            moduleBar
            Rectangle().fill(Theme.hairline).frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch module {
                    case .cpu: cpuPage
                    case .gpu: gpuPage
                    case .memory: memoryPage
                    case .disk: diskPage
                    case .sensors: sensorsPage
                    case .network: networkPage
                    case .none: EmptyView()
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 18)
                .padding(.bottom, 26)
            }
        }
        .background(Color.white)
    }

    // MARK: navigation

    private var moduleBar: some View {
        HStack(spacing: 6) {
            Button {
                module = nil
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "chevron.left").font(.system(size: 10, weight: .semibold))
                    Text("返回总览").font(.system(size: 11.5, weight: .medium))
                }
                .foregroundColor(Color(hex: 0x3A3A3C))
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(Color(hex: 0xF2F2F5), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)

            ForEach(SystemModule.allCases) { m in
                Button {
                    module = m
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: m.icon).font(.system(size: 10.5, weight: .medium))
                        Text(LocalizedStringKey(m.titleKey)).font(.system(size: 11.5, weight: module == m ? .semibold : .regular))
                    }
                    .foregroundColor(module == m ? .white : Color(hex: 0x55555A))
                    .padding(.horizontal, 11)
                    .frame(height: 30)
                    .background(module == m ? AnyShapeStyle(LinearGradient(colors: m.colors, startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(Color(hex: 0xF2F2F5)),
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            Spacer()
            Text(LF("更新于 %@", SystemFormat.time(store.snapshot.timestamp)))
                .font(.system(size: 10.5))
                .foregroundColor(Color(hex: 0x9A9AA0))
        }
        .padding(.horizontal, 24)
        .frame(height: 52)
    }

    // MARK: shared building blocks

    private func pageTitle(_ title: String, _ subtitle: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(LocalizedStringKey(title))
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(Color(hex: 0x1D1D1F))
            Text(subtitle)
                .font(.system(size: 11.5))
                .foregroundColor(Color(hex: 0x8A8A90))
            Spacer()
        }
    }

    private func panel<Content: View>(title: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                Text(LocalizedStringKey(title))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Color(hex: 0x2C2C2E))
            }
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE8E8EC), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.03), radius: 8, x: 0, y: 3)
    }

    private func kvRow(_ key: String, _ value: String, mono: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(LocalizedStringKey(key))
                .font(.system(size: 11.5))
                .foregroundColor(Color(hex: 0x8A8A90))
                .frame(width: 92, alignment: .leading)
            Text(value.isEmpty ? "—" : value)
                .font(.system(size: 11.5, design: mono ? .monospaced : .default))
                .foregroundColor(Color(hex: 0x2C2C2E))
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
                .help(value)
            Spacer(minLength: 0)
        }
    }

    private func dotLegend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text).font(.system(size: 11)).foregroundColor(Color(hex: 0x6E6E73)).monospacedDigit()
        }
    }

    private func segmentBar(_ parts: [(Double, Color)]) -> some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, item in
                    Rectangle()
                        .fill(item.1)
                        .frame(width: max(0, geo.size.width * CGFloat(max(0, min(1, item.0)))))
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: 10)
    }

    private func miniBar(_ value: Double, colors: [Color]) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(hex: 0xEFEFF3))
                Capsule()
                    .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(4, geo.size.width * CGFloat(max(0, min(1, value)))))
            }
        }
        .frame(height: 8)
    }

    // MARK: CPU

    @ViewBuilder
    private var cpuPage: some View {
        let s = store.snapshot
        let perf = s.perfCoreCount > 0 ? s.perfCoreCount : max(0, s.coreCount - s.effCoreCount)
        let eff = s.effCoreCount > 0 ? s.effCoreCount : max(0, s.coreCount - perf)
        VStack(alignment: .leading, spacing: 14) {
            pageTitle("CPU", LF("%@ · %@ 能效 + %@ 性能", s.chip, String(eff), String(perf)))

            HStack(alignment: .top, spacing: 14) {
                panel {
                    HStack(spacing: 18) {
                        SystemRingGauge(value: s.cpuUsage ?? 0,
                                        colors: [Color(hex: 0x5CA8FF), Color(hex: 0x0B6FE0)],
                                        text: s.cpuUsage.map(SystemFormat.percent) ?? "—",
                                        size: 104)
                        VStack(alignment: .leading, spacing: 9) {
                            Text(s.chip).font(.system(size: 15, weight: .semibold)).foregroundColor(Color(hex: 0x1D1D1F))
                            Text(LF("%@ 核 · 逻辑核心 %@", String(s.coreCount), String(s.coreCount)))
                                .font(.system(size: 11)).foregroundColor(Color(hex: 0x8A8A90))
                            segmentBar([(s.cpuSystem, Color(hex: 0xE5484D)),
                                        (s.cpuUser, Color(hex: 0x2563EB)),
                                        (s.cpuIdle, Color(hex: 0xD9D9DE))])
                            HStack(spacing: 14) {
                                dotLegend(Color(hex: 0xE5484D), LF("系统 %@", SystemFormat.percent(s.cpuSystem)))
                                dotLegend(Color(hex: 0x2563EB), LF("用户 %@", SystemFormat.percent(s.cpuUser)))
                                dotLegend(Color(hex: 0xD9D9DE), LF("闲置 %@", SystemFormat.percent(s.cpuIdle)))
                            }
                        }
                        Spacer(minLength: 0)
                    }
                }

                panel {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("平均负载").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                        loadLine("1 分钟", s.loadAverage.first ?? 0)
                        loadLine("5 分钟", s.loadAverage.dropFirst().first ?? 0)
                        loadLine("15 分钟", s.loadAverage.dropFirst(2).first ?? 0)
                        Rectangle().fill(Color(hex: 0xF0F0F3)).frame(height: 1).padding(.vertical, 2)
                        Text("频率").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                        freqLine("所有核心", store.hardware.cpuFreqAllMHz)
                        freqLine("能效核心", store.hardware.cpuFreqEffMHz)
                        freqLine("性能核心", store.hardware.cpuFreqPerfMHz)
                    }
                }
                .frame(width: 220)
            }

            SystemDetailChart(store: store, range: $range, title: "负载历史",
                              primary: \.cpu, primaryColor: Color(hex: 0x2563EB),
                              maxValue: 1, legendPrimary: "CPU 占用")

            panel(title: "每核心负载") {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 22), GridItem(.flexible(), spacing: 22)], alignment: .leading, spacing: 9) {
                    ForEach(Array(s.perCoreUsage.enumerated()), id: \.offset) { idx, value in
                        let isPerf = idx < perf
                        let label = isPerf ? LF("性能核心 %@", String(idx + 1)) : LF("能效核心 %@", String(max(1, idx - perf + 1)))
                        let color = isPerf ? Color(hex: 0x7C5CE6) : Color(hex: 0x18A08B)
                        HStack(spacing: 8) {
                            Text(label).font(.system(size: 11)).foregroundColor(Color(hex: 0x55555A)).frame(width: 78, alignment: .leading)
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color(hex: 0xF0F0F3))
                                    Capsule().fill(color).frame(width: max(3, geo.size.width * CGFloat(max(0, min(1, value)))))
                                }
                            }
                            .frame(height: 6)
                            Text(SystemFormat.percent(value))
                                .font(.system(size: 10.5)).monospacedDigit().foregroundColor(Color(hex: 0x6E6E73))
                                .frame(width: 34, alignment: .trailing)
                        }
                    }
                }
            }

            panel(title: "高占用进程") {
                SystemProcessTable(items: store.topCPUProcesses, mode: .cpu)
            }
        }
    }

    private func freqLine(_ label: String, _ mhz: Double?) -> some View {
        HStack {
            Text(LocalizedStringKey(label)).font(.system(size: 11.5)).foregroundColor(Color(hex: 0x8A8A90))
            Spacer()
            Text(mhz.map { String(format: "%.0f MHz", $0) } ?? "—")
                .font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundColor(Color(hex: 0x2C2C2E))
        }
    }

    private func loadLine(_ label: String, _ value: Double) -> some View {
        HStack {
            Text(LocalizedStringKey(label)).font(.system(size: 11.5)).foregroundColor(Color(hex: 0x8A8A90))
            Spacer()
            Text(String(format: "%.2f", value)).font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundColor(Color(hex: 0x2C2C2E))
        }
    }

    // MARK: GPU

    @ViewBuilder
    private var gpuPage: some View {
        let s = store.snapshot
        let gpu = s.gpu
        VStack(alignment: .leading, spacing: 14) {
            pageTitle("GPU", gpu?.name ?? L("图形处理器"))

            HStack(alignment: .top, spacing: 14) {
                panel {
                    HStack(spacing: 18) {
                        SystemRingGauge(value: gpu?.usage ?? 0,
                                        colors: [Color(hex: 0xA78BFA), Color(hex: 0x6D28D9)],
                                        text: gpu?.usage.map(SystemFormat.percent) ?? "—",
                                        size: 104)
                        VStack(alignment: .leading, spacing: 9) {
                            Text(gpu?.name ?? L("未检测到 GPU 数据"))
                                .font(.system(size: 15, weight: .semibold)).foregroundColor(Color(hex: 0x1D1D1F))
                            Text(LF("%@ 核心", String(gpu?.coreCount ?? 0)))
                                .font(.system(size: 11)).foregroundColor(Color(hex: 0x8A8A90))
                            if let u = gpu?.usage { miniBar(u, colors: [Color(hex: 0xA78BFA), Color(hex: 0x6D28D9)]) }
                            Text(LF("内存：%@", gpu?.memoryUsed.map(SystemFormat.memory) ?? "—"))
                                .font(.system(size: 11.5)).foregroundColor(Color(hex: 0x6E6E73))
                        }
                        Spacer(minLength: 0)
                    }
                }

                panel {
                    VStack(alignment: .leading, spacing: 9) {
                        kvRow("核心数", gpu.map { String($0.coreCount) } ?? "—")
                        kvRow("内存占用", gpu?.memoryUsed.map(SystemFormat.memory) ?? "—")
                        kvRow("已分配内存", gpu?.memoryAllocated.map(SystemFormat.memory) ?? "—")
                        kvRow("FPS", s.fps.map { String(format: "%.0f", $0) } ?? "—")
                        kvRow("ANE 功耗", store.hardware.anePowerW.map { String(format: "%.1f W", $0) } ?? "—")
                        kvRow("GPU 温度", store.hardware.gpuTempAvg.map(SystemFormat.temperature) ?? "—")
                    }
                }
                .frame(width: 210)
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                SystemDetailChart(store: store, range: $range, title: "GPU 利用率",
                                  primary: \.gpu, primaryColor: Color(hex: 0x7C5CE6), maxValue: 1,
                                  legendPrimary: "GPU 利用率")
                SystemDetailChart(store: store, range: $range, title: "GPU 内存占用",
                                  primary: \.gpuMemory, primaryColor: Color(hex: 0xA78BFA),
                                  minMax: 1, legendPrimary: "内存占用")
                SystemDetailChart(store: store, range: $range, title: "FPS",
                                  primary: \.fps, primaryColor: Color(hex: 0x22A06B),
                                  minMax: 30, legendPrimary: "FPS")
            }

            panel(title: "说明") {
                Text("GPU 利用率、核心数与内存占用读取自系统 IOAccelerator；FPS 由显示器刷新回调统计；ANE 功耗与 GPU 温度读取自 macmon。进程级 GPU 占用需要额外系统权限，本页暂未显示。")
                    .font(.system(size: 11.5))
                    .foregroundColor(Color(hex: 0x7C7C84))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Memory

    @ViewBuilder
    private var memoryPage: some View {
        let s = store.snapshot
        let total = s.memoryTotal
        let pct = total > 0 ? Double(s.memoryUsed) / Double(total) : 0
        let available = total > s.memoryUsed ? total - s.memoryUsed : 0
        let free = total > s.memoryApp + s.memoryWired + s.memoryCompressed ? total - (s.memoryApp + s.memoryWired + s.memoryCompressed) : 0
        let swapPct = s.swapTotal > 0 ? Double(s.swapUsed) / Double(s.swapTotal) : 0
        VStack(alignment: .leading, spacing: 14) {
            pageTitle("内存", LF("%@ 统一内存", SystemFormat.memory(total)))

            panel {
                HStack(spacing: 18) {
                    SystemRingGauge(value: pct, colors: [Color(hex: 0x52D3B8), Color(hex: 0x0E8F7E)],
                                    text: SystemFormat.percent(pct), size: 104)
                    VStack(alignment: .leading, spacing: 9) {
                        Text(LF("已用：%@ · 可用：%@", SystemFormat.memory(s.memoryUsed), SystemFormat.memory(available)))
                            .font(.system(size: 13, weight: .semibold)).foregroundColor(Color(hex: 0x1D1D1F))
                        segmentBar([(Double(s.memoryApp) / Double(max(1, total)), Color(hex: 0x2563EB)),
                                    (Double(s.memoryWired) / Double(max(1, total)), Color(hex: 0xF59E0B)),
                                    (Double(s.memoryCompressed) / Double(max(1, total)), Color(hex: 0xE5484D)),
                                    (Double(free) / Double(max(1, total)), Color(hex: 0xD9D9DE))])
                        HStack(spacing: 12) {
                            dotLegend(Color(hex: 0x2563EB), LF("App 内存 %@", SystemFormat.memory(s.memoryApp)))
                            dotLegend(Color(hex: 0xF59E0B), LF("联动内存 %@", SystemFormat.memory(s.memoryWired)))
                            dotLegend(Color(hex: 0xE5484D), LF("压缩内存 %@", SystemFormat.memory(s.memoryCompressed)))
                        }
                        Text(LF("可用：%@", SystemFormat.memory(available)))
                            .font(.system(size: 11)).foregroundColor(Color(hex: 0x8A8A90))
                    }
                    Spacer(minLength: 0)
                }
            }

            SystemDetailChart(store: store, range: $range, title: "负载历史",
                              primary: \.memory, primaryColor: Color(hex: 0x18A08B),
                              maxValue: 1, legendPrimary: "内存占用")

            HStack(alignment: .top, spacing: 14) {
                panel(title: "内存压力") {
                    HStack(spacing: 14) {
                        SystemRingGauge(value: pressureFraction(s.memoryPressureLevel),
                                        colors: pressureColors(s.memoryPressureLevel),
                                        text: SystemFormat.pressure(s.memoryPressureLevel), size: 76, lineWidth: 8)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("系统内存压力状态").font(.system(size: 12, weight: .medium)).foregroundColor(Color(hex: 0x2C2C2E))
                            Text("由 macOS 内核的内存压力等级读取，正常 / 警告 / 紧张。")
                                .font(.system(size: 11)).foregroundColor(Color(hex: 0x8A8A90))
                                .fixedSize(horizontal: false, vertical: true)
                            SystemSparkline(values: store.history(for: range).map(\.pressureLevel), maxValue: 4,
                                            color: Color(hex: 0x18A08B))
                                .frame(height: 34)
                        }
                        Spacer(minLength: 0)
                    }
                }

                panel(title: "交换区") {
                    HStack(spacing: 14) {
                        SystemRingGauge(value: swapPct, colors: [Color(hex: 0xF59E0B), Color(hex: 0xD97706)],
                                        text: SystemFormat.memory(s.swapUsed), size: 76, lineWidth: 8)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(LF("已用 %@ / 共 %@", SystemFormat.memory(s.swapUsed), SystemFormat.memory(s.swapTotal)))
                                .font(.system(size: 11.5)).foregroundColor(Color(hex: 0x2C2C2E))
                            SystemSparkline(values: store.history(for: range).map(\.swapUsed), minMax: 1, color: Color(hex: 0xF59E0B))
                                .frame(height: 42)
                        }
                    }
                }
            }

            panel(title: "高占用进程") {
                SystemProcessTable(items: store.topMemoryProcesses, mode: .memory)
            }
        }
    }

    private func pressureFraction(_ level: Int) -> Double {
        if level >= 4 { return 0.9 }
        if level >= 2 { return 0.55 }
        return 0.22
    }

    private func pressureColors(_ level: Int) -> [Color] {
        if level >= 4 { return [Color(hex: 0xFF8A80), Color(hex: 0xD93025)] }
        if level >= 2 { return [Color(hex: 0xFFB74D), Color(hex: 0xE07B00)] }
        return [Color(hex: 0x5AD08A), Color(hex: 0x1B9E5A)]
    }

    // MARK: Disk

    @ViewBuilder
    private var diskPage: some View {
        let s = store.snapshot
        let used = s.diskTotal > s.diskFree ? s.diskTotal - s.diskFree : 0
        let pct = s.diskTotal > 0 ? Double(used) / Double(s.diskTotal) : 0
        let info = store.diskInfo
        let volumeName = (info?.volumeName.isEmpty == false ? info?.volumeName : nil) ?? "Macintosh HD"
        VStack(alignment: .leading, spacing: 14) {
            pageTitle("磁盘", LF("%@ 个宗卷已挂载", String(store.volumes.count)))

            panel {
                HStack(alignment: .top, spacing: 18) {
                    SystemRingGauge(value: pct, colors: [Color(hex: 0x8D9EFF), Color(hex: 0x4F5BD5)],
                                    text: SystemFormat.percent(pct), size: 104)
                    VStack(alignment: .leading, spacing: 9) {
                        HStack(spacing: 6) {
                            Text(volumeName).font(.system(size: 15, weight: .semibold)).foregroundColor(Color(hex: 0x1D1D1F))
                            Circle().fill(Color(hex: 0x22A06B)).frame(width: 6, height: 6)
                        }
                        Text(LF("%@ – %@", info?.filesystem ?? "APFS", SystemFormat.storage(s.diskTotal)))
                            .font(.system(size: 11)).foregroundColor(Color(hex: 0x8A8A90))
                        miniBar(pct, colors: [Color(hex: 0x8D9EFF), Color(hex: 0x4F5BD5)])
                        HStack(spacing: 16) {
                            dotLegend(Color(hex: 0x4F5BD5), LF("已用：%@", SystemFormat.storage(used)))
                            dotLegend(Color(hex: 0xD9D9DE), LF("可用：%@", SystemFormat.storage(s.diskFree)))
                        }
                    }
                    Spacer(minLength: 0)
                }
            }

            panel(title: "所有磁盘") {
                HStack {
                    Text(LF("%@ 已挂载", String(store.volumes.count)))
                        .font(.system(size: 10.5)).foregroundColor(Color(hex: 0x9A9AA0))
                    Spacer()
                }
                if store.volumes.isEmpty {
                    Text("—").font(.system(size: 11.5)).foregroundColor(Color(hex: 0x8A8A90))
                } else {
                    ForEach(store.volumes) { vol in
                        let vUsed = vol.total > vol.free ? vol.total - vol.free : 0
                        let vPct = vol.total > 0 ? Double(vUsed) / Double(vol.total) : 0
                        HStack(spacing: 12) {
                            Image(systemName: vol.isRoot ? "internaldrive.fill" : "externaldrive")
                                .font(.system(size: 12)).foregroundColor(Color(hex: 0x6E6E73)).frame(width: 18)
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(vol.name).font(.system(size: 12, weight: .medium)).foregroundColor(Color(hex: 0x2C2C2E))
                                    Spacer()
                                    Text(LF("%@ 中剩余 %@（%@）", SystemFormat.storage(vol.total), SystemFormat.storage(vol.free), SystemFormat.percent(1 - vPct)))
                                        .font(.system(size: 10.5)).foregroundColor(Color(hex: 0x8A8A90))
                                }
                                miniBar(vPct, colors: [Color(hex: 0x8D9EFF), Color(hex: 0x4F5BD5)])
                            }
                            Text(vol.fs).font(.system(size: 10)).foregroundColor(Color(hex: 0x8A8A90)).frame(width: 52, alignment: .trailing)
                        }
                        .padding(.vertical, 3)
                    }
                }
            }

            SystemDetailChart(store: store, range: $range, title: "读取 / 写入历史",
                              primary: \.diskRead, secondary: \.diskWrite,
                              primaryColor: Color(hex: 0x2563EB), secondaryColor: Color(hex: 0xE5484D),
                              minMax: 1024 * 1024,
                              legendPrimary: LF("读 %@", SystemFormat.rate(s.diskReadRate)),
                              legendSecondary: LF("写 %@", SystemFormat.rate(s.diskWriteRate)))

            HStack(alignment: .top, spacing: 14) {
                panel(title: "详细信息") {
                    VStack(alignment: .leading, spacing: 7) {
                        kvRow("读取", SystemFormat.rate(s.diskReadRate))
                        kvRow("写入", SystemFormat.rate(s.diskWriteRate))
                        kvRow("总读取量", SystemFormat.storage(s.diskTotalRead))
                        kvRow("总写入量", SystemFormat.storage(s.diskTotalWrite))
                        kvRow("型号", info?.mediaName ?? "—")
                        kvRow("连接类型", info?.busProtocol ?? "—")
                        kvRow("BSD 名称", info?.deviceIdentifier ?? "—")
                    }
                }
                panel(title: "SMART") {
                    let smart = store.smartInfo
                    VStack(alignment: .leading, spacing: 7) {
                        kvRow("温度", smart?.temperatureC.map(SystemFormat.temperature) ?? "—")
                        kvRow("健康度", smart?.healthPercent.map { String(format: "%.0f%%", $0) } ?? smartText(info?.smartStatus))
                        kvRow("总读取量", smart?.totalReadTB.map { String(format: "%.2f TB", $0) } ?? "—")
                        kvRow("总写入量", smart?.totalWrittenTB.map { String(format: "%.2f TB", $0) } ?? "—")
                        kvRow("电源循环次数", smart?.powerCycles.map(String.init) ?? "—")
                        kvRow("通电小时数", smart?.powerOnHours.map(String.init) ?? "—")
                        kvRow("严重警告", criticalWarningText(smart?.criticalWarning))
                        kvRow("可用备用", smart?.availableSpare.map { String(format: "%.0f%%", $0) } ?? "—")
                        kvRow("非正常关机", smart?.unsafeShutdowns.map(String.init) ?? "—")
                        kvRow("介质错误", smart?.mediaErrors.map(String.init) ?? "—")
                        Text(smart == nil ? "正在读取 SMART 信息（需内置 smartctl 或已安装 smartmontools）…" : "读取自 NVMe SMART 日志（smartctl）")
                            .font(.system(size: 10.5))
                            .foregroundColor(Color(hex: 0x9A9AA0))
                            .padding(.top, 2)
                    }
                }
            }

            panel(title: "高占用进程") {
                SystemProcessTable(items: store.topDiskProcesses, mode: .disk)
            }
        }
    }

    private func criticalWarningText(_ raw: String?) -> String {
        guard let raw, !raw.isEmpty else { return "—" }
        let cleaned = raw.lowercased().replacingOccurrences(of: "0x", with: "")
        if cleaned == "00" || cleaned == "0" { return L("无") }
        return raw
    }

    private func smartText(_ raw: String?) -> String {
        guard let raw, !raw.isEmpty else { return "—" }
        if raw.lowercased().contains("verified") { return L("正常") }
        return raw
    }

    // MARK: Sensors

    @ViewBuilder
    private var sensorsPage: some View {
        let s = store.snapshot
        let thermal = SystemFormat.thermal(s.thermalState)
        VStack(alignment: .leading, spacing: 14) {
            pageTitle("传感器 / 热状态", "来自 macOS 温度与压力管理")

            let hw = store.hardware
            HStack(alignment: .top, spacing: 14) {
                panel {
                    HStack(spacing: 18) {
                        SystemRingGauge(value: thermalFraction(s.thermalState), colors: thermalColors(s.thermalState),
                                        text: thermal, size: 104)
                        VStack(alignment: .leading, spacing: 7) {
                            Text("热状态").font(.system(size: 15, weight: .semibold)).foregroundColor(Color(hex: 0x1D1D1F))
                            Text("由 macOS 热管理根据 CPU / GPU 负载与机身温度综合判定。")
                                .font(.system(size: 11.5)).foregroundColor(Color(hex: 0x8A8A90))
                                .fixedSize(horizontal: false, vertical: true)
                            Text(LF("运行时间 %@", SystemFormat.uptime(s.uptime)))
                                .font(.system(size: 11.5)).foregroundColor(Color(hex: 0x6E6E73))
                        }
                        Spacer(minLength: 0)
                    }
                }

                panel(title: "状态") {
                    VStack(alignment: .leading, spacing: 8) {
                        kvRow("内存压力", SystemFormat.pressure(s.memoryPressureLevel))
                        kvRow("CPU 温度", hw.cpuTempAvg.map(SystemFormat.temperature) ?? "—")
                        kvRow("GPU 温度", hw.gpuTempAvg.map(SystemFormat.temperature) ?? "—")
                        kvRow("风扇转速", hw.fanRPM.map { LF("%@ RPM", String($0)) } ?? "—")
                        kvRow("电池温度", s.battery?.temperature.map(SystemFormat.temperature) ?? "—")
                        kvRow("采样点数", String(store.history.count))
                    }
                }
                .frame(width: 220)
            }

            panel(title: "传感器项目") {
                VStack(spacing: 0) {
                    sensorRow("CPU 平均温度", hw.cpuTempAvg.map(SystemFormat.temperature) ?? "—")
                    Rectangle().fill(Color(hex: 0xF0F0F3)).frame(height: 1)
                    sensorRow("GPU 平均温度", hw.gpuTempAvg.map(SystemFormat.temperature) ?? "—")
                    Rectangle().fill(Color(hex: 0xF0F0F3)).frame(height: 1)
                    sensorRow("风扇转速", hw.fanRPM.map { LF("%@ RPM", String($0)) } ?? "—")
                    Rectangle().fill(Color(hex: 0xF0F0F3)).frame(height: 1)
                    sensorRow("CPU 能效核心 / 性能核心", "由系统热管理统一调节，未公开逐核心温度")
                    Rectangle().fill(Color(hex: 0xF0F0F3)).frame(height: 1)
                    sensorRow("内存压力", SystemFormat.pressure(s.memoryPressureLevel))
                }
            }
        }
    }

    private func sensorRow(_ name: String, _ value: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "thermometer.medium").font(.system(size: 11)).foregroundColor(Color(hex: 0x8A8A90)).frame(width: 18)
            Text(LocalizedStringKey(name)).font(.system(size: 11.5)).foregroundColor(Color(hex: 0x2C2C2E))
            Spacer()
            Text(LocalizedStringKey(value)).font(.system(size: 11)).foregroundColor(Color(hex: 0x8A8A90))
        }
        .padding(.vertical, 9)
    }

    private func thermalFraction(_ state: ProcessInfo.ThermalState) -> Double {
        switch state {
        case .critical: return 1.0
        case .serious: return 0.78
        case .fair: return 0.55
        default: return 0.25
        }
    }

    private func thermalColors(_ state: ProcessInfo.ThermalState) -> [Color] {
        switch state {
        case .critical: return [Color(hex: 0xFF8A80), Color(hex: 0xD93025)]
        case .serious: return [Color(hex: 0xFFB74D), Color(hex: 0xE07B00)]
        case .fair: return [Color(hex: 0xFFD54F), Color(hex: 0xD9A300)]
        default: return [Color(hex: 0x6EE7B7), Color(hex: 0x059669)]
        }
    }

    // MARK: Network

    @ViewBuilder
    private var networkPage: some View {
        let s = store.snapshot
        let n = s.network
        let wifi = store.wifiInfo
        VStack(alignment: .leading, spacing: 14) {
            pageTitle("网络", networkSubtitle(n, wifi))

            HStack(spacing: 14) {
                rateTile(icon: "arrow.up", color: Color(hex: 0xD9534F), title: "上传", value: SystemFormat.rate(n?.txRate ?? 0))
                rateTile(icon: "arrow.down", color: Color(hex: 0x2563EB), title: "下载", value: SystemFormat.rate(n?.rxRate ?? 0))
                panel {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Circle().fill((n?.isConnected ?? false) ? Color(hex: 0x22A06B) : Color(hex: 0xE5484D)).frame(width: 7, height: 7)
                            Text((n?.isConnected ?? false) ? L("在线") : L("离线"))
                                .font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x2C2C2E))
                        }
                        Text(LF("延迟 %@ · 抖动 %@", store.latencyMs.map { String(format: "%.0f ms", $0) } ?? "—",
                                store.jitterMs.map { String(format: "%.0f ms", $0) } ?? "—"))
                            .font(.system(size: 10.5)).foregroundColor(Color(hex: 0x8A8A90))
                    }
                    Spacer(minLength: 0)
                }
            }

            SystemDetailChart(store: store, range: $range, title: "负载历史",
                              primary: \.netRx, secondary: \.netTx,
                              primaryColor: Color(hex: 0x2563EB), secondaryColor: Color(hex: 0xE5484D),
                              minMax: 1024 * 10,
                              legendPrimary: LF("↓ 下载 %@", SystemFormat.rate(n?.rxRate ?? 0)),
                              legendSecondary: LF("↑ 上传 %@", SystemFormat.rate(n?.txRate ?? 0)))

            panel(title: "连接历史") {
                let hist = Array(store.connectionHistory.suffix(48))
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(10), spacing: 4), count: 24), spacing: 4) {
                    ForEach(Array(hist.enumerated()), id: \.offset) { _, online in
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(online ? Color(hex: 0x22A06B) : Color(hex: 0xE5484D))
                            .frame(width: 10, height: 10)
                    }
                }
                HStack(spacing: 14) {
                    dotLegend(Color(hex: 0x22A06B), "在线")
                    dotLegend(Color(hex: 0xE5484D), "离线")
                    Spacer()
                    Text(LF("最近 %@ 次采样", String(hist.count))).font(.system(size: 10.5)).foregroundColor(Color(hex: 0x9A9AA0))
                }
            }

            HStack(alignment: .top, spacing: 14) {
                panel(title: "详细信息") {
                    VStack(alignment: .leading, spacing: 7) {
                        kvRow("总上传", n.map { SystemFormat.storage($0.txBytes) } ?? "—")
                        kvRow("总下载", n.map { SystemFormat.storage($0.rxBytes) } ?? "—")
                        kvRow("状态", (n?.isConnected ?? false) ? L("在线") : L("离线"))
                        kvRow("路由连接", store.latencyMs != nil ? L("在线") : "—")
                        kvRow("延迟", store.latencyMs.map { String(format: "%.0f ms", $0) } ?? "—")
                        kvRow("Jitter", store.jitterMs.map { String(format: "%.0f ms", $0) } ?? "—")
                    }
                }
                panel(title: "接口") {
                    VStack(alignment: .leading, spacing: 7) {
                        kvRow("接口", interfaceText(n))
                        kvRow("状态", (n?.isConnected ?? false) ? L("已启用") : L("未连接"))
                        kvRow("连接类型", wifi != nil ? "Wi-Fi" : (n?.interfaceType ?? "—"))
                        kvRow("物理地址", n?.mac ?? "—", mono: true)
                        kvRow("标准", wifi?.phyMode ?? "—")
                        kvRow("安全", wifi?.security ?? "—")
                        kvRow("频道", wifi?.channel ?? "—")
                        kvRow("信号", signalText(wifi))
                        kvRow("速度", wifi?.rateMbps.map { String(format: "%.0f Mbps", $0) } ?? "—")
                    }
                }
            }

            panel(title: "地址") {
                VStack(alignment: .leading, spacing: 7) {
                    kvRow("本地 IP", n?.ipv4 ?? "—", mono: true)
                    kvRow("DNS 服务器", n?.dns.joined(separator: ", ") ?? "—")
                }
            }

            panel(title: "高占用进程") {
                SystemProcessTable(items: store.topNetworkProcesses, mode: .network)
            }
        }
    }

    private func networkSubtitle(_ n: NetworkInfo?, _ wifi: WiFiInfo?) -> String {
        guard let n else { return L("未检测到网络接口") }
        let iface = n.interfaceType.isEmpty ? n.interfaceName : "\(n.interfaceType) (\(n.interfaceName))"
        if let wifi, !wifi.channel.isEmpty { return "\(iface) · \(wifi.phymodeOrFallback) · \(wifi.channel)" }
        return iface
    }

    private func interfaceText(_ n: NetworkInfo?) -> String {
        guard let n else { return "—" }
        return n.interfaceType.isEmpty ? n.interfaceName : "\(n.interfaceType) (\(n.interfaceName))"
    }

    private func signalText(_ wifi: WiFiInfo?) -> String {
        guard let wifi else { return "—" }
        var parts: [String] = []
        if let s = wifi.signalDbm { parts.append("\(s) dBm") }
        if let noise = wifi.noiseDbm { parts.append(LF("噪声 %@ dBm", String(noise))) }
        return parts.joined(separator: " · ")
    }

    private func rateTile(icon: String, color: Color, title: String, value: String) -> some View {
        HStack(spacing: 11) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.white)
                .frame(width: 30, height: 30)
                .background(color, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(LocalizedStringKey(title)).font(.system(size: 10.5)).foregroundColor(Color(hex: 0x8A8A90))
                Text(value).font(.system(size: 19, weight: .semibold, design: .rounded)).monospacedDigit()
                    .foregroundColor(Color(hex: 0x1D1D1F)).minimumScaleFactor(0.7).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE8E8EC), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.03), radius: 8, x: 0, y: 3)
    }
}

private extension WiFiInfo {
    var phymodeOrFallback: String { phyMode.isEmpty ? "Wi-Fi" : phyMode }
}
