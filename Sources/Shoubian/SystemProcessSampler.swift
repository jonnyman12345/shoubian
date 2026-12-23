import Foundation

struct ProcessSnapshot {
    var cpu: [ProcessSample] = []
    var memory: [ProcessSample] = []
    var network: [ProcessSample] = []
}

final class SystemProcessSampler: @unchecked Sendable {
    private var lastNetBytes: [Int32: (name: String, up: UInt64, down: UInt64)] = [:]
    private var lastNetDate: Date?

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
        snap.memory = Array(all.sorted { $0.memory > $1.memory }.prefix(8))
        snap.network = sampleNetwork()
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
