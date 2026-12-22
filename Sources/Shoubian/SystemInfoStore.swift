import Foundation
import SwiftUI
import Darwin
import IOKit.ps

struct CPUUsageSample {
    var busy: UInt64
    var total: UInt64
}

struct BatteryStatus: Equatable {
    var level: Double
    var isCharging: Bool
    var isPluggedIn: Bool
    var timeRemainingMinutes: Int?
    var isCharged: Bool
}

struct SystemSnapshot {
    var timestamp = Date()
    var cpuUsage: Double? = nil
    var perCoreUsage: [Double] = []
    var loadAverage: [Double] = [0, 0, 0]
    var memoryTotal: UInt64 = 0
    var memoryUsed: UInt64 = 0
    var swapTotal: UInt64 = 0
    var swapUsed: UInt64 = 0
    var diskTotal: UInt64 = 0
    var diskFree: UInt64 = 0
    var battery: BatteryStatus? = nil
    var uptime: TimeInterval = 0
    var hostName: String = ""
    var model: String = ""
    var chip: String = ""
    var coreCount: Int = 0
    var physicalCoreCount: Int = 0
    var osVersion: String = ""
}

enum SystemFormat {
    static func memory(_ value: UInt64) -> String {
        let f = ByteCountFormatter()
        f.countStyle = .memory
        f.allowedUnits = [.useGB, .useMB]
        f.includesUnit = true
        f.isAdaptive = true
        return f.string(fromByteCount: Int64(value))
    }

    static func storage(_ value: UInt64) -> String {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowedUnits = [.useTB, .useGB, .useMB]
        f.includesUnit = true
        f.isAdaptive = true
        return f.string(fromByteCount: Int64(value))
    }

    static func percent(_ value: Double) -> String {
        String(format: "%.0f%%", max(0, min(1, value)) * 100)
    }

    static func uptime(_ t: TimeInterval) -> String {
        let total = max(0, Int(t))
        let days = total / 86400
        let hours = (total % 86400) / 3600
        let mins = (total % 3600) / 60
        if days > 0 {
            return LF("%@ 天 %@ 小时 %@ 分钟", String(days), String(hours), String(mins))
        }
        if hours > 0 {
            return LF("%@ 小时 %@ 分钟", String(hours), String(mins))
        }
        return LF("%@ 分钟", String(mins))
    }

    static func duration(minutes: Int) -> String {
        let h = minutes / 60
        let m = minutes % 60
        if h > 0 { return LF("%@ 小时 %@ 分钟", String(h), String(m)) }
        return LF("%@ 分钟", String(m))
    }

    static func time(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: isEnglishUI ? "en_US" : "zh_CN")
        f.dateFormat = isEnglishUI ? "HH:mm:ss" : "HH:mm:ss"
        return f.string(from: date)
    }
}

@MainActor
final class SystemInfoStore: ObservableObject {
    @Published var snapshot = SystemSnapshot()
    @Published var interval: Double = 2
    @Published var autoRefresh: Bool = true

    private var previousCPU: [CPUUsageSample]?
    private var didBootstrapCPU = false

    init() {
        refresh()
    }

    func tick() {
        guard autoRefresh else { return }
        if Date().timeIntervalSince(snapshot.timestamp) >= interval {
            refresh()
        }
    }

    func refresh() {
        let now = Date()
        var s = SystemSnapshot()
        s.timestamp = now

        // CPU：两次采样差值
        if let ticks = sampleCPU() {
            if let prev = previousCPU, prev.count == ticks.count {
                var busyDelta: UInt64 = 0
                var totalDelta: UInt64 = 0
                var perCore: [Double] = []
                for (i, t) in ticks.enumerated() {
                    let p = prev[i]
                    let db = t.busy >= p.busy ? t.busy - p.busy : 0
                    let dt = t.total >= p.total ? t.total - p.total : 0
                    perCore.append(dt > 0 ? Double(db) / Double(dt) : 0)
                    busyDelta += db
                    totalDelta += dt
                }
                s.perCoreUsage = perCore
                s.cpuUsage = totalDelta > 0 ? Double(busyDelta) / Double(totalDelta) : nil
            } else if !didBootstrapCPU {
                didBootstrapCPU = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                    self?.refresh()
                }
            }
            previousCPU = ticks
        }

        // 负载
        var loads = [Double](repeating: 0, count: 3)
        let n = loads.withUnsafeMutableBufferPointer { getloadavg($0.baseAddress, 3) }
        if n > 0 { s.loadAverage = loads }

        // 内存
        s.memoryTotal = ProcessInfo.processInfo.physicalMemory
        if let vm = sampleMemory() {
            s.memoryUsed = vm
        }

        // 交换区
        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0) == 0 {
            s.swapTotal = UInt64(swap.xsu_total)
            s.swapUsed = UInt64(swap.xsu_used)
        }

        // 磁盘（根卷）
        let root = URL(fileURLWithPath: "/")
        if let vals = try? root.resourceValues(forKeys: [.volumeTotalCapacityKey,
                                                          .volumeAvailableCapacityForImportantUsageKey,
                                                          .volumeAvailableCapacityKey]) {
            if let total = vals.volumeTotalCapacity { s.diskTotal = UInt64(total) }
            if let avail = vals.volumeAvailableCapacityForImportantUsage {
                s.diskFree = UInt64(max(0, avail))
            } else if let avail = vals.volumeAvailableCapacity {
                s.diskFree = UInt64(max(0, avail))
            }
        }

        // 电池
        s.battery = sampleBattery()

        // 系统概况
        s.uptime = ProcessInfo.processInfo.systemUptime
        s.hostName = ProcessInfo.processInfo.hostName
        s.model = sysctlString("hw.model")
        s.chip = sysctlString("machdep.cpu.brand_string")
        if s.chip.isEmpty { s.chip = sysctlString("hw.machine") }
        s.coreCount = ProcessInfo.processInfo.processorCount
        s.physicalCoreCount = sysctlInt("hw.physicalcpu")
        let v = ProcessInfo.processInfo.operatingSystemVersion
        s.osVersion = "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"

        snapshot = s
    }

    private func sampleCPU() -> [CPUUsageSample]? {
        var numCPU: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let kr = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &numCPU, &info, &infoCount)
        guard kr == KERN_SUCCESS, let info = info else { return nil }
        defer {
            vm_deallocate(mach_task_self_,
                          vm_address_t(UInt(bitPattern: info)),
                          vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride))
        }
        let count = Int(numCPU)
        var out: [CPUUsageSample] = []
        out.reserveCapacity(count)
        for i in 0..<count {
            let base = i * Int(CPU_STATE_MAX)
            func val(_ idx: Int) -> UInt64 {
                UInt64(UInt32(bitPattern: info[base + idx]))
            }
            let user = val(Int(CPU_STATE_USER))
            let system = val(Int(CPU_STATE_SYSTEM))
            let nice = val(Int(CPU_STATE_NICE))
            let idle = val(Int(CPU_STATE_IDLE))
            out.append(CPUUsageSample(busy: user + system + nice,
                                      total: user + system + nice + idle))
        }
        return out
    }

    private func sampleMemory() -> UInt64? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &stats) { ptr -> kern_return_t in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, intPtr, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return nil }
        let page = UInt64(vm_kernel_page_size)
        // 与「活动监视器 · 已用内存」口径一致：App Memory（内部页 - 可清除页）+ 联动 + 压缩
        let internalPages = UInt64(stats.internal_page_count)
        let purgeable = UInt64(stats.purgeable_count)
        let appPages = internalPages > purgeable ? internalPages - purgeable : internalPages
        let app = appPages * page
        let wired = UInt64(stats.wire_count) * page
        let compressed = UInt64(stats.compressor_page_count) * page
        return app + wired + compressed
    }

    private func sampleBattery() -> BatteryStatus? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else {
            return nil
        }
        for source in list {
            guard let desc = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any] else { continue }
            let type = desc[kIOPSTypeKey as String] as? String ?? ""
            if !type.isEmpty && type != (kIOPSInternalBatteryType as String) { continue }
            let cur = desc[kIOPSCurrentCapacityKey as String] as? Int ?? 0
            let maxCap = desc[kIOPSMaxCapacityKey as String] as? Int ?? 0
            guard maxCap > 0 else { continue }
            let charging = desc[kIOPSIsChargingKey as String] as? Bool ?? false
            let state = desc[kIOPSPowerSourceStateKey as String] as? String ?? ""
            let plugged = state == (kIOPSACPowerValue as String)
            let charged = desc[kIOPSIsChargedKey as String] as? Bool ?? false
            let tte = desc[kIOPSTimeToEmptyKey as String] as? Int ?? -1
            let ttf = desc[kIOPSTimeToFullChargeKey as String] as? Int ?? -1
            var remain: Int? = nil
            if charging {
                if ttf > 0 { remain = ttf }
            } else if tte > 0 {
                remain = tte
            }
            return BatteryStatus(level: maxCap > 0 ? min(1, Double(cur) / Double(maxCap)) : 0,
                                 isCharging: charging,
                                 isPluggedIn: plugged,
                                 timeRemainingMinutes: remain,
                                 isCharged: charged)
        }
        return nil
    }

    private func sysctlString(_ name: String) -> String {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var buf = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return "" }
        return String(cString: buf)
    }

    private func sysctlInt(_ name: String) -> Int {
        var v32: Int32 = 0
        var size32 = MemoryLayout<Int32>.size
        if sysctlbyname(name, &v32, &size32, nil, 0) == 0 { return Int(v32) }
        var v64: Int64 = 0
        var size64 = MemoryLayout<Int64>.size
        if sysctlbyname(name, &v64, &size64, nil, 0) == 0 { return Int(v64) }
        return 0
    }

    var reportText: String {
        let s = snapshot
        var lines: [String] = []
        lines.append(L("手边 · 系统信息"))
        lines.append(LF("时间：%@", SystemFormat.time(s.timestamp)))
        if let cpu = s.cpuUsage {
            lines.append(LF("CPU：%@（%@ 核，负载 %@ / %@ / %@）",
                            SystemFormat.percent(cpu),
                            String(s.coreCount),
                            String(format: "%.2f", s.loadAverage.first ?? 0),
                            String(format: "%.2f", s.loadAverage.dropFirst().first ?? 0),
                            String(format: "%.2f", s.loadAverage.dropFirst(2).first ?? 0)))
        } else {
            lines.append(LF("CPU：采样中（%@ 核）", String(s.coreCount)))
        }
        let memPct = s.memoryTotal > 0 ? Double(s.memoryUsed) / Double(s.memoryTotal) : 0
        lines.append(LF("内存：%@（已用 %@ / 共 %@）", SystemFormat.percent(memPct),
                        SystemFormat.memory(s.memoryUsed), SystemFormat.memory(s.memoryTotal)))
        if s.diskTotal > 0 {
            let diskUsed = s.diskTotal > s.diskFree ? s.diskTotal - s.diskFree : 0
            let diskPct = Double(diskUsed) / Double(s.diskTotal)
            lines.append(LF("磁盘：%@（已用 %@ / 共 %@，可用 %@）", SystemFormat.percent(diskPct),
                            SystemFormat.storage(diskUsed), SystemFormat.storage(s.diskTotal), SystemFormat.storage(s.diskFree)))
        }
        if let b = s.battery {
            let state = b.isCharging ? L("充电中") : (b.isPluggedIn ? L("已接通电源") : L("使用电池"))
            lines.append(LF("电池：%@ · %@", SystemFormat.percent(b.level), state))
        } else {
            lines.append(LF("电池：%@", L("未检测到内置电池")))
        }
        lines.append(LF("芯片：%@", s.chip))
        lines.append(LF("机型：%@", s.model))
        lines.append(LF("系统：%@", s.osVersion))
        lines.append(LF("运行时间：%@", SystemFormat.uptime(s.uptime)))
        lines.append(LF("主机名：%@", s.hostName))
        return lines.joined(separator: "\n")
    }
}
