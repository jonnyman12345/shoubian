import Foundation
import SwiftUI
import Darwin
import IOKit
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
    var cycleCount: Int? = nil
    var health: Double? = nil
    var temperature: Double? = nil
    var designCapacity: Int? = nil
    var maxCapacity: Int? = nil
}

struct GPUInfo: Equatable {
    var usage: Double? = nil
    var memoryUsed: UInt64? = nil
    var memoryAllocated: UInt64? = nil
    var name: String = ""
    var coreCount: Int = 0
}

struct NetworkInfo: Equatable {
    var interfaceName = ""
    var interfaceType = ""
    var ipv4 = ""
    var ipv6 = ""
    var netmask = ""
    var mac = ""
    var router = ""
    var dns: [String] = []
    var isConnected = false
    var rxBytes: UInt64 = 0
    var txBytes: UInt64 = 0
    var rxRate: Double = 0
    var txRate: Double = 0
}

struct SystemSnapshot {
    var timestamp = Date()
    var cpuUsage: Double? = nil
    var perCoreUsage: [Double] = []
    var loadAverage: [Double] = [0, 0, 0]
    var memoryTotal: UInt64 = 0
    var memoryUsed: UInt64 = 0
    var memoryPressureLevel: Int = 1
    var swapTotal: UInt64 = 0
    var swapUsed: UInt64 = 0
    var diskTotal: UInt64 = 0
    var diskFree: UInt64 = 0
    var diskReadRate: Double = 0
    var diskWriteRate: Double = 0
    var gpu: GPUInfo? = nil
    var battery: BatteryStatus? = nil
    var network: NetworkInfo? = nil
    var uptime: TimeInterval = 0
    var hostName: String = ""
    var model: String = ""
    var chip: String = ""
    var coreCount: Int = 0
    var physicalCoreCount: Int = 0
    var osVersion: String = ""
    var thermalState: ProcessInfo.ThermalState = .nominal
}

struct SystemHistoryPoint: Identifiable {
    let id = UUID()
    let date: Date
    let cpu: Double
    let memory: Double
    let gpu: Double
    let diskRead: Double
    let diskWrite: Double
    let netRx: Double
    let netTx: Double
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

    static func rate(_ bytesPerSecond: Double) -> String {
        let v = max(0, bytesPerSecond)
        let f = ByteCountFormatter()
        f.countStyle = .decimal
        f.allowedUnits = [.useGB, .useMB, .useKB]
        f.includesUnit = true
        f.isAdaptive = true
        return f.string(fromByteCount: Int64(v)) + "/s"
    }

    static func percent(_ value: Double) -> String {
        String(format: "%.0f%%", max(0, min(1, value)) * 100)
    }

    static func temperature(_ celsius: Double) -> String {
        String(format: "%.1f°C", celsius)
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
        f.dateFormat = "HH:mm:ss"
        return f.string(from: date)
    }

    static func pressure(_ level: Int) -> String {
        switch level {
        case 2: return L("警告")
        case 4: return L("紧张")
        default: return L("正常")
        }
    }

    static func thermal(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return L("正常")
        case .fair: return L("偏热")
        case .serious: return L("较热")
        case .critical: return L("过热")
        @unknown default: return L("正常")
        }
    }
}

@MainActor
final class SystemInfoStore: ObservableObject {
    @Published var snapshot = SystemSnapshot()
    @Published var history: [SystemHistoryPoint] = []
    @Published var interval: Double = 2
    @Published var autoRefresh: Bool = true

    private var previousCPU: [CPUUsageSample]?
    private var didBootstrapCPU = false
    private var previousTraffic: (rx: UInt64, tx: UInt64, date: Date)?
    private var previousDisk: (read: UInt64, write: UInt64, date: Date)?
    private var networkCache: NetworkCache?
    private var networkCacheDate = Date.distantPast

    private struct NetLink {
        var ipv4 = ""
        var netmask = ""
        var ipv6 = ""
        var isUp = false
        var rx: UInt64 = 0
        var tx: UInt64 = 0
    }

    private struct NetworkCache {
        var interfaceName = ""
        var interfaceType = ""
        var mac = ""
        var router = ""
        var dns: [String] = []
    }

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
        s.memoryPressureLevel = sampleMemoryPressure()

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
        if let io = sampleDiskIO() {
            if let prev = previousDisk {
                let dt = now.timeIntervalSince(prev.date)
                if dt > 0.1 {
                    if io.read >= prev.read { s.diskReadRate = Double(io.read - prev.read) / dt }
                    if io.write >= prev.write { s.diskWriteRate = Double(io.write - prev.write) / dt }
                }
            }
            previousDisk = (io.read, io.write, now)
        }

        // GPU
        s.gpu = sampleGPU()

        // 电池
        s.battery = sampleBattery()

        // 网络
        s.network = sampleNetwork()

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
        s.thermalState = ProcessInfo.processInfo.thermalState

        snapshot = s

        let memPct = s.memoryTotal > 0 ? Double(s.memoryUsed) / Double(s.memoryTotal) : 0
        let point = SystemHistoryPoint(date: now,
                                       cpu: s.cpuUsage ?? 0,
                                       memory: memPct,
                                       gpu: s.gpu?.usage ?? 0,
                                       diskRead: s.diskReadRate,
                                       diskWrite: s.diskWriteRate,
                                       netRx: s.network?.rxRate ?? 0,
                                       netTx: s.network?.txRate ?? 0)
        history.append(point)
        if history.count > 180 {
            history.removeFirst(history.count - 180)
        }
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

    private func sampleMemoryPressure() -> Int {
        var level: Int32 = 1
        var size = MemoryLayout<Int32>.size
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 {
            return Int(level)
        }
        return 1
    }

    private func sampleBattery() -> BatteryStatus? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else {
            return nil
        }
        let extra = sampleBatteryDetails()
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
                                 isCharged: charged,
                                 cycleCount: extra.cycle,
                                 health: extra.health,
                                 temperature: extra.temperature,
                                 designCapacity: extra.design,
                                 maxCapacity: extra.max)
        }
        return nil
    }

    private func sampleBatteryDetails() -> (cycle: Int?, health: Double?, temperature: Double?, design: Int?, max: Int?) {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"), &iterator) == KERN_SUCCESS else {
            return (nil, nil, nil, nil, nil)
        }
        defer { IOObjectRelease(iterator) }
        while true {
            let service = IOIteratorNext(iterator)
            if service == 0 { break }
            let props = ioProperties(service)
            IOObjectRelease(service)
            guard !props.isEmpty else { continue }
            let cycle = (props["CycleCount"] as? NSNumber)?.intValue
            let design = (props["DesignCapacity"] as? NSNumber)?.intValue
            let rawMax = (props["AppleRawMaxCapacity"] as? NSNumber)?.intValue
                ?? (props["FullChargeCapacity"] as? NSNumber)?.intValue
            var health: Double? = nil
            if let d = design, d > 0, let m = rawMax, m > 0 {
                health = min(1.2, Double(m) / Double(d))
            }
            var tempC: Double? = nil
            if let raw = (props["Temperature"] as? NSNumber)?.doubleValue, raw > 0 {
                let c = raw / 10.0 - 273.15
                if c > 0 && c < 110 { tempC = c }
            }
            return (cycle, health, tempC, design, rawMax)
        }
        return (nil, nil, nil, nil, nil)
    }

    // MARK: GPU / Disk I/O (IOKit)

    private func ioProperties(_ service: io_registry_entry_t) -> [String: Any] {
        var ref: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &ref, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dict = ref?.takeRetainedValue() as? [String: Any] else { return [:] }
        return dict
    }

    private func sampleGPU() -> GPUInfo? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }
        var fallback: GPUInfo? = nil
        while true {
            let service = IOIteratorNext(iterator)
            if service == 0 { break }
            let props = ioProperties(service)
            IOObjectRelease(service)
            let name = props["model"] as? String ?? ""
            let cores = (props["gpu-core-count"] as? NSNumber)?.intValue ?? 0
            guard let perf = props["PerformanceStatistics"] as? [String: Any] else {
                if fallback == nil && (!name.isEmpty || cores > 0) {
                    fallback = GPUInfo(usage: nil, memoryUsed: nil, memoryAllocated: nil, name: name, coreCount: cores)
                }
                continue
            }
            let dev = (perf["Device Utilization %"] as? NSNumber)?.doubleValue
            let usage = dev.map { max(0, min(1, $0 / 100.0)) }
            let memUsed = (perf["In use system memory"] as? NSNumber)?.uint64Value
            let memAlloc = (perf["Alloc system memory"] as? NSNumber)?.uint64Value
            return GPUInfo(usage: usage, memoryUsed: memUsed, memoryAllocated: memAlloc, name: name, coreCount: cores)
        }
        return fallback
    }

    private func sampleDiskIO() -> (read: UInt64, write: UInt64)? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }
        var preferred: (read: UInt64, write: UInt64)? = nil
        var fallback: (read: UInt64, write: UInt64)? = nil
        while true {
            let service = IOIteratorNext(iterator)
            if service == 0 { break }
            let props = ioProperties(service)
            var bsd = ""
            var whole = false
            var child: io_registry_entry_t = 0
            if IORegistryEntryGetChildEntry(service, kIOServicePlane, &child) == KERN_SUCCESS {
                let childProps = ioProperties(child)
                IOObjectRelease(child)
                bsd = childProps["BSD Name"] as? String ?? ""
                if let w = childProps["Whole"] as? NSNumber { whole = w.boolValue }
                else if let w = childProps["Whole"] as? Bool { whole = w }
            }
            IOObjectRelease(service)
            guard let stats = props["Statistics"] as? [String: Any] else { continue }
            let r = (stats["Bytes (Read)"] as? NSNumber)?.uint64Value ?? 0
            let w = (stats["Bytes (Write)"] as? NSNumber)?.uint64Value ?? 0
            if bsd == "disk0" {
                preferred = (r, w)
            } else if fallback == nil && whole && (r > 0 || w > 0) {
                fallback = (r, w)
            }
        }
        return preferred ?? fallback
    }

    // MARK: Network

    private func sampleNetwork() -> NetworkInfo? {
        let links = readNetLinks()
        guard !links.isEmpty else { return nil }
        let now = Date()
        if networkCache == nil || now.timeIntervalSince(networkCacheDate) > 15 {
            networkCache = loadNetworkCache(links: links)
            networkCacheDate = now
        }
        guard let cache = networkCache else { return nil }
        var name = cache.interfaceName
        if name.isEmpty || links[name] == nil {
            name = links.keys.sorted().first(where: { links[$0]?.isUp == true && !(links[$0]?.ipv4.isEmpty ?? true) }) ?? ""
        }
        guard let link = links[name] else { return nil }
        var info = NetworkInfo()
        info.interfaceName = name
        info.interfaceType = cache.interfaceName == name ? cache.interfaceType : ""
        info.mac = cache.interfaceName == name ? cache.mac : ""
        info.router = cache.router
        info.dns = cache.dns
        info.ipv4 = link.ipv4
        info.ipv6 = link.ipv6
        info.netmask = link.netmask
        info.rxBytes = link.rx
        info.txBytes = link.tx
        info.isConnected = link.isUp && (!link.ipv4.isEmpty || !link.ipv6.isEmpty)
        if let prev = previousTraffic {
            let dt = now.timeIntervalSince(prev.date)
            if dt > 0.1 {
                if link.rx >= prev.rx { info.rxRate = Double(link.rx - prev.rx) / dt }
                if link.tx >= prev.tx { info.txRate = Double(link.tx - prev.tx) / dt }
            }
        }
        previousTraffic = (link.rx, link.tx, now)
        return info
    }

    private func loadNetworkCache(links: [String: NetLink]) -> NetworkCache {
        var cache = NetworkCache()
        let route = runTool("/sbin/route", ["-n", "get", "default"])
        for raw in route.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("gateway:") {
                cache.router = line.replacingOccurrences(of: "gateway:", with: "").trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("interface:") {
                cache.interfaceName = line.replacingOccurrences(of: "interface:", with: "").trimmingCharacters(in: .whitespaces)
            }
        }
        if cache.interfaceName.isEmpty {
            if links["en0"]?.ipv4.isEmpty == false { cache.interfaceName = "en0" }
            else {
                cache.interfaceName = links.keys.sorted().first(where: { links[$0]?.isUp == true && !(links[$0]?.ipv4.isEmpty ?? true) }) ?? ""
            }
        }
        if cache.interfaceName.isEmpty { return cache }

        // 硬件端口名 / MAC
        let ports = runTool("/usr/sbin/networksetup", ["-listallhardwareports"])
        var portName = ""
        var dev = ""
        for raw in ports.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("Hardware Port:") {
                portName = line.replacingOccurrences(of: "Hardware Port:", with: "").trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("Device:") {
                dev = line.replacingOccurrences(of: "Device:", with: "").trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("Ethernet Address:") && dev == cache.interfaceName {
                cache.interfaceType = portName
                cache.mac = line.replacingOccurrences(of: "Ethernet Address:", with: "").trimmingCharacters(in: .whitespaces)
            }
        }
        if cache.mac.isEmpty {
            let cfg = runTool("/sbin/ifconfig", [cache.interfaceName])
            if let r = cfg.range(of: "ether ") {
                let rest = cfg[r.upperBound...]
                if let end = rest.firstIndex(where: { $0 == " " || $0 == "\n" }) {
                    cache.mac = String(rest[..<end])
                }
            }
        }
        // DNS
        var dns: [String] = []
        let sc = runTool("/usr/sbin/scutil", ["--dns"])
        for raw in sc.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("nameserver["), let colon = line.firstIndex(of: ":") {
                let ip = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                if !ip.isEmpty && !dns.contains(ip) { dns.append(ip) }
            }
            if dns.count >= 3 { break }
        }
        if dns.isEmpty, let text = try? String(contentsOfFile: "/etc/resolv.conf", encoding: .utf8) {
            for raw in text.split(separator: "\n") {
                let line = raw.trimmingCharacters(in: .whitespaces)
                if line.hasPrefix("nameserver ") {
                    let ip = line.replacingOccurrences(of: "nameserver ", with: "").trimmingCharacters(in: .whitespaces)
                    if !ip.isEmpty && !dns.contains(ip) { dns.append(ip) }
                }
                if dns.count >= 3 { break }
            }
        }
        cache.dns = dns
        return cache
    }

    private func runTool(_ path: String, _ args: [String]) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(data: data, encoding: .utf8) ?? ""
    }

    private func readNetLinks() -> [String: NetLink] {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return [:] }
        defer { freeifaddrs(ifaddr) }
        var result: [String: NetLink] = [:]
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let p = ptr {
            let ifa = p.pointee
            let name = String(cString: ifa.ifa_name)
            let flags = Int32(ifa.ifa_flags)
            if flags & IFF_LOOPBACK == 0 {
                var item = result[name] ?? NetLink()
                if flags & IFF_UP != 0 { item.isUp = true }
                if let addr = ifa.ifa_addr {
                    let family = Int32(addr.pointee.sa_family)
                    if family == AF_INET {
                        var host = [Int8](repeating: 0, count: Int(NI_MAXHOST))
                        if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                            item.ipv4 = String(cString: host)
                        }
                        if let mask = ifa.ifa_netmask {
                            var m = [Int8](repeating: 0, count: Int(NI_MAXHOST))
                            if getnameinfo(mask, socklen_t(mask.pointee.sa_len), &m, socklen_t(m.count), nil, 0, NI_NUMERICHOST) == 0 {
                                item.netmask = String(cString: m)
                            }
                        }
                    } else if family == AF_INET6 {
                        var host = [Int8](repeating: 0, count: Int(NI_MAXHOST))
                        if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                            let ip = String(cString: host)
                            if !ip.hasPrefix("fe80") && item.ipv6.isEmpty { item.ipv6 = ip }
                        }
                    } else if family == AF_LINK, let data = ifa.ifa_data {
                        let d = data.assumingMemoryBound(to: if_data.self).pointee
                        item.rx = UInt64(d.ifi_ibytes)
                        item.tx = UInt64(d.ifi_obytes)
                    }
                }
                result[name] = item
            }
            ptr = ifa.ifa_next
        }
        return result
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
        if let gpu = s.gpu {
            var parts = ["GPU"]
            if let u = gpu.usage { parts.append(SystemFormat.percent(u)) }
            if let m = gpu.memoryUsed { parts.append(LF("占用内存 %@", SystemFormat.memory(m))) }
            if gpu.coreCount > 0 { parts.append(LF("%@ 核", String(gpu.coreCount))) }
            lines.append(parts.joined(separator: " · "))
        }
        let memPct = s.memoryTotal > 0 ? Double(s.memoryUsed) / Double(s.memoryTotal) : 0
        lines.append(LF("内存：%@（已用 %@ / 共 %@ · 压力%@）", SystemFormat.percent(memPct),
                        SystemFormat.memory(s.memoryUsed), SystemFormat.memory(s.memoryTotal),
                        SystemFormat.pressure(s.memoryPressureLevel)))
        if s.diskTotal > 0 {
            let diskUsed = s.diskTotal > s.diskFree ? s.diskTotal - s.diskFree : 0
            let diskPct = Double(diskUsed) / Double(s.diskTotal)
            lines.append(LF("磁盘：%@（已用 %@ / 共 %@，可用 %@）", SystemFormat.percent(diskPct),
                            SystemFormat.storage(diskUsed), SystemFormat.storage(s.diskTotal), SystemFormat.storage(s.diskFree)))
            lines.append(LF("磁盘读写：读 %@ / 写 %@", SystemFormat.rate(s.diskReadRate), SystemFormat.rate(s.diskWriteRate)))
        }
        if let b = s.battery {
            let state = b.isCharging ? L("充电中") : (b.isPluggedIn ? L("已接通电源") : L("使用电池"))
            lines.append(LF("电池：%@ · %@", SystemFormat.percent(b.level), state))
            var detail: [String] = []
            if let health = b.health { detail.append(LF("健康度 %@", SystemFormat.percent(health))) }
            if let c = b.cycleCount { detail.append(LF("循环 %@ 次", String(c))) }
            if let t = b.temperature { detail.append(LF("温度 %@", SystemFormat.temperature(t))) }
            if !detail.isEmpty { lines.append(LF("电池详情：%@", detail.joined(separator: " · "))) }
        } else {
            lines.append(LF("电池：%@", L("未检测到内置电池")))
        }
        if let n = s.network {
            let iface = n.interfaceType.isEmpty ? n.interfaceName : "\(n.interfaceName) · \(L(n.interfaceType))"
            lines.append(LF("网络：%@（%@）", n.isConnected ? L("已连接") : L("未连接"), iface))
            if !n.ipv4.isEmpty { lines.append(LF("本机IP：%@", n.ipv4)) }
            if !n.router.isEmpty { lines.append(LF("默认网关：%@", n.router)) }
            if !n.dns.isEmpty { lines.append(LF("DNS：%@", n.dns.joined(separator: ", "))) }
            if !n.mac.isEmpty { lines.append(LF("MAC：%@", n.mac)) }
            lines.append(LF("网络速率：↑ %@ / ↓ %@", SystemFormat.rate(n.txRate), SystemFormat.rate(n.rxRate)))
            lines.append(LF("累计流量：↑ %@ / ↓ %@", SystemFormat.storage(n.txBytes), SystemFormat.storage(n.rxBytes)))
        }
        lines.append(LF("芯片：%@", s.chip))
        lines.append(LF("机型：%@", s.model))
        lines.append(LF("系统：%@", s.osVersion))
        lines.append(LF("运行时间：%@", SystemFormat.uptime(s.uptime)))
        lines.append(LF("热状态：%@", SystemFormat.thermal(s.thermalState)))
        lines.append(LF("主机名：%@", s.hostName))
        return lines.joined(separator: "\n")
    }
}
