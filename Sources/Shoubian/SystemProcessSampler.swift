import Foundation
import Darwin

struct ProcessSnapshot {
    var cpu: [ProcessSample] = []
    var memory: [ProcessSample] = []
    var network: [ProcessSample] = []
    var disk: [ProcessSample] = []
}

final class SystemProcessSampler: @unchecked Sendable {
    private var lastNetBytes: [Int32: (name: String, up: UInt64, down: UInt64)] = [:]
    private var lastNetDate: Date?
    private var lastDiskBytes: [Int32: (name: String, read: UInt64, write: UInt64)] = [:]
    private var lastDiskDate: Date?

    func sample() -> ProcessSnapshot {
        var snap = ProcessSnapshot()
        let psOut = Self.run("/bin/ps", ["-axo", "pid=,pcpu=,rss=,comm="])
        var all: [ProcessSample] = []
        for raw in psOut.split(separator: "\n") {
            let parts = raw.split(maxSplits: 3, omittingEmptySubsequences: true, whereSeparator: { $0 == " " || $0 == "\t" })
            guard parts.count >= 4, let pid = Int32(parts[0]), let cpu = Double(parts[1]), let rssKB = UInt64(parts[2]) else { continue }
            let comm = String(parts[3])
            let name = (comm as NSString).lastPathComponent
            all.append(ProcessSample(pid: pid, name: name.isEmpty ? comm : name, cpu: cpu, memory: rssKB * 1024))
        }
        snap.cpu = Array(all.sorted { $0.cpu > $1.cpu }.prefix(8))
        let footprint = sampleMemoryProcesses()
        snap.memory = footprint.isEmpty ? Array(all.sorted { $0.memory > $1.memory }.prefix(8)) : footprint
        snap.network = sampleNetwork()
        snap.disk = sampleDisk()
        return snap
    }

    private func sampleNetwork() -> [ProcessSample] {
        let now = Date()
        let out = Self.run("/usr/bin/nettop", ["-P", "-L", "1", "-x", "-J", "bytes_in,bytes_out"])
        var current: [Int32: (name: String, up: UInt64, down: UInt64)] = [:]
        for raw in out.split(separator: "\n").dropFirst() {
            let cols = raw.split(separator: ",", omittingEmptySubsequences: false)
            guard cols.count >= 3 else { continue }
            let key = String(cols[0])
            guard let dot = key.lastIndex(of: "."), let pid = Int32(key[key.index(after: dot)...]) else { continue }
            let name = String(key[..<dot])
            let bytesIn = UInt64(cols[1]) ?? 0
            let bytesOut = UInt64(cols[2]) ?? 0
            current[pid] = (name, bytesOut, bytesIn)
        }
        defer {
            lastNetBytes = current
            lastNetDate = now
        }
        guard let prevDate = lastNetDate else { return [] }
        let dt = max(0.5, now.timeIntervalSince(prevDate))
        var rows: [ProcessSample] = []
        for (pid, cur) in current {
            guard let prev = lastNetBytes[pid] else { continue }
            let up = cur.up >= prev.up ? Double(cur.up - prev.up) / dt : 0
            let down = cur.down >= prev.down ? Double(cur.down - prev.down) / dt : 0
            if up <= 0 && down <= 0 { continue }
            rows.append(ProcessSample(pid: pid, name: cur.name, cpu: 0, memory: 0, upRate: up, downRate: down))
        }
        return Array(rows.sorted { ($0.upRate + $0.downRate) > ($1.upRate + $1.downRate) }.prefix(8))
    }

    private func sampleMemoryProcesses() -> [ProcessSample] {
        var pids = [pid_t](repeating: 0, count: 8192)
        let bytes = proc_listpids(UInt32(PROC_ALL_PIDS), 0, &pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        let count = Int(bytes) / MemoryLayout<pid_t>.size
        var rows: [ProcessSample] = []
        for pid in pids.prefix(count) where pid > 0 {
            var info = rusage_info_v2()
            let kr = withUnsafeMutablePointer(to: &info) { ptr in
                ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { rp in
                    proc_pid_rusage(pid, RUSAGE_INFO_V2, rp)
                }
            }
            guard kr == 0, info.ri_phys_footprint > 0 else { continue }
            var buf = [Int8](repeating: 0, count: 256)
            proc_name(pid, &buf, 256)
            let name = String(cString: buf)
            if name.isEmpty { continue }
            rows.append(ProcessSample(pid: Int32(pid), name: name, cpu: 0, memory: info.ri_phys_footprint))
        }
        return Array(rows.sorted { $0.memory > $1.memory }.prefix(8))
    }

    private func sampleDisk() -> [ProcessSample] {
        let now = Date()
        var pids = [pid_t](repeating: 0, count: 8192)
        let bytes = proc_listpids(UInt32(PROC_ALL_PIDS), 0, &pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        let count = Int(bytes) / MemoryLayout<pid_t>.size
        var current: [Int32: (name: String, read: UInt64, write: UInt64)] = [:]
        for pid in pids.prefix(count) where pid > 0 {
            var info = rusage_info_v2()
            let kr = withUnsafeMutablePointer(to: &info) { ptr in
                ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { rp in
                    proc_pid_rusage(pid, RUSAGE_INFO_V2, rp)
                }
            }
            guard kr == 0 else { continue }
            let r = info.ri_diskio_bytesread
            let w = info.ri_diskio_byteswritten
            if r == 0 && w == 0 { continue }
            var buf = [CChar](repeating: 0, count: 256)
            proc_name(pid, &buf, 256)
            let name = String(cString: buf)
            if name.isEmpty { continue }
            current[Int32(pid)] = (name, r, w)
        }
        defer {
            lastDiskBytes = current
            lastDiskDate = now
        }
        guard let prevDate = lastDiskDate else { return [] }
        let dt = max(0.5, now.timeIntervalSince(prevDate))
        var rows: [ProcessSample] = []
        for (pid, cur) in current {
            guard let prev = lastDiskBytes[pid] else { continue }
            let r = cur.read >= prev.read ? Double(cur.read - prev.read) / dt : 0
            let w = cur.write >= prev.write ? Double(cur.write - prev.write) / dt : 0
            if r < 512 && w < 512 { continue }
            rows.append(ProcessSample(pid: pid, name: cur.name, cpu: 0, memory: 0, diskReadRate: r, diskWriteRate: w))
        }
        return Array(rows.sorted { ($0.diskReadRate + $0.diskWriteRate) > ($1.diskReadRate + $1.diskWriteRate) }.prefix(8))
    }

    private static func run(_ path: String, _ args: [String]) -> String {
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
}
