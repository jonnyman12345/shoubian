import Foundation
import SwiftUI
import Darwin

// Wi-Fi 深度排查（只读）：参考 zemul/wifi-optimizer 方法论
// 分段排查（无线最后一跳 / 宽带 / VPN / DNS）、看尾延迟（max / stddev / p95 / >30ms 尖峰）、
// 信道与邻区分析；所有命令均为查询类命令，不修改系统配置。

struct WiFiConnInfo: Codable {
    var ssid = ""
    var channel: Int? = nil
    var widthMHz: Int? = nil
    var band = ""
    var rssi: Int? = nil
    var noise: Int? = nil
    var snr: Int? = nil
    var rate = ""
    var phy = ""
    var country = ""
    var security = ""
}

struct WiFiNeighbor: Codable {
    var channel: Int? = nil
    var widthMHz: Int? = nil
    var band = ""
}

struct WiFiEnvInfo: Codable {
    var platform = "macOS"
    var connected = false
    var conn: WiFiConnInfo? = nil
    var neighbors: [WiFiNeighbor] = []
    var gateway = ""
    var iface = ""
    var dns: [String] = []
    var vpn: [String] = []
    var awdl = false
    var note = ""
}

struct PingStats: Codable {
    var host = ""
    var label = ""
    var sent = 0
    var recv = 0
    var loss = 0.0
    var min = 0.0
    var avg = 0.0
    var max = 0.0
    var stddev = 0.0
    var p95 = 0.0
    var spikes = 0
    var spikeAt: [Int] = []
    var intervalMs = 200
    var error = ""
}

struct DNSStat: Codable {
    var domain = ""
    var ms = 0.0
    var error = ""
}

struct WFFinding: Codable, Identifiable {
    var id = UUID()
    var level = "ok"
    var title = ""
    var evidence = ""
}

struct WFSuggestion: Codable, Identifiable {
    var id = UUID()
    var priority = 1
    var title = ""
    var detail = ""
    var risk = ""
    var rollback = ""
    var who = ""
}

struct WiFiReport: Codable {
    var env = WiFiEnvInfo()
    var gatewayPing: PingStats? = nil
    var bigPing: PingStats? = nil
    var netPing: PingStats? = nil
    var dns: [DNSStat] = []
    var findings: [WFFinding] = []
    var suggestions: [WFSuggestion] = []
    var score = 0
}

enum WiFiEngine {
    // MARK: 基础

    static func sh(_ path: String, _ args: [String]) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        do { try p.run() } catch { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func maskSSID(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespaces)
        if t.isEmpty || t == "<redacted>" { return "<SSID>" }
        return "<SSID-\(min(t.count, 12))字>"
    }

    static func readableSecurity(_ s: String) -> String {
        let low = s.lowercased()
        if low.contains("wpa3") { return "WPA3" }
        if low.contains("wpa2") { return "WPA2" }
        if low.contains("wpa") { return "WPA" }
        if low.contains("owe") { return "OWE" }
        if low.contains("none") { return "Open" }
        return s
    }

    static func parseChannel(_ s: String) -> (Int?, String, Int?) {
        var ch: Int? = nil
        var band = ""
        var width: Int? = nil
        for raw in s.components(separatedBy: CharacterSet(charactersIn: " (),")) {
            let t = raw.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { continue }
            if ch == nil, Int(t) != nil { ch = Int(t); continue }
            if t.hasSuffix("GHz") { band = t; continue }
            if t.hasSuffix("MHz"), let v = Int(t.replacingOccurrences(of: "MHz", with: "")) { width = v }
        }
        return (ch, band, width)
    }

    static func parseSignalNoise(_ s: String) -> (Int?, Int?) {
        var nums: [Int] = []
        for tok in s.components(separatedBy: CharacterSet(charactersIn: "0123456789-").inverted) {
            if tok.isEmpty || tok == "-" { continue }
            if let v = Int(tok) { nums.append(v) }
        }
        if nums.isEmpty { return (nil, nil) }
        return (nums[0], nums.count > 1 ? nums[1] : nil)
    }

    // MARK: 环境

    static func collectEnv() -> WiFiEnvInfo {
        var env = WiFiEnvInfo()

        let route = sh("/sbin/route", ["-n", "get", "default"])
        for line in route.split(separator: "\n") {
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("gateway:") { env.gateway = t.replacingOccurrences(of: "gateway:", with: "").trimmingCharacters(in: .whitespaces) }
            if t.hasPrefix("interface:") { env.iface = t.replacingOccurrences(of: "interface:", with: "").trimmingCharacters(in: .whitespaces) }
        }

        let sc = sh("/usr/sbin/scutil", ["--dns"])
        for line in sc.split(separator: "\n") {
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("nameserver["), let colon = t.firstIndex(of: ":") {
                let ip = t[t.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                if !ip.isEmpty && !env.dns.contains(ip) && env.dns.count < 4 { env.dns.append(ip) }
            }
        }

        let ifs = sh("/sbin/ifconfig", ["-l"]).split(separator: " ").map(String.init)
        for name in ifs where name.hasPrefix("utun") || name.hasPrefix("ipsec") || name.hasPrefix("ppp") || name.hasPrefix("tun") {
            let info = sh("/sbin/ifconfig", [name])
            let hasV4 = info.split(separator: "\n").contains { $0.trimmingCharacters(in: .whitespaces).hasPrefix("inet ") }
            if (hasV4 || env.iface == name) && !env.vpn.contains(name) { env.vpn.append(name) }
        }

        env.awdl = sh("/sbin/ifconfig", ["awdl0"]).contains("status: active")

        let json = sh("/usr/sbin/system_profiler", ["-json", "SPAirPortDataType"])
        if let data = json.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let tops = obj["SPAirPortDataType"] as? [[String: Any]],
           let first = tops.first,
           let ifaces = first["spairport_airport_interfaces"] as? [[String: Any]] {
            for itf in ifaces {
                let name = itf["_name"] as? String ?? ""
                if name.isEmpty || name == "awdl0" || name == "llw0" { continue }
                guard itf["spairport_status_information"] as? String == "spairport_status_connected",
                      let cur = itf["spairport_current_network_information"] as? [String: Any] else { continue }
                var c = WiFiConnInfo()
                c.ssid = maskSSID(cur["_name"] as? String ?? "")
                let (ch, band, width) = parseChannel(cur["spairport_network_channel"] as? String ?? "")
                c.channel = ch; c.band = band; c.widthMHz = width
                let (rssi, noise) = parseSignalNoise(cur["spairport_signal_noise"] as? String ?? "")
                c.rssi = rssi; c.noise = noise
                if let r = rssi, let n = noise { c.snr = r - n }
                if let rt = cur["spairport_network_rate"] as? Int { c.rate = "\(rt) Mbps" }
                c.phy = cur["spairport_network_phymode"] as? String ?? ""
                c.country = cur["spairport_network_country_code"] as? String ?? ""
                c.security = readableSecurity(cur["spairport_security_mode"] as? String ?? "")
                env.connected = true
                env.conn = c
                if let others = itf["spairport_airport_other_local_wireless_networks"] as? [[String: Any]] {
                    for n in others.prefix(60) {
                        let (nch, nband, nwidth) = parseChannel(n["spairport_network_channel"] as? String ?? "")
                        env.neighbors.append(WiFiNeighbor(channel: nch, widthMHz: nwidth, band: nband))
                    }
                }
                if env.iface.isEmpty { env.iface = name }
                break
            }
        }
        if env.conn == nil {
            env.note = "未读取到当前 Wi-Fi 连接信息（可能连的是有线网络）"
        }
        return env
    }

    // MARK: ping

    static func ping(_ host: String, label: String, count: Int, intervalMs: Int, extra: [String] = []) -> PingStats {
        var r = PingStats(host: host, label: label, sent: count, intervalMs: intervalMs)
        if host.isEmpty { r.error = "缺少目标地址"; return r }
        var args = ["-c", "\(count)", "-i", String(format: "%.2f", Double(intervalMs) / 1000.0)]
        args.append(contentsOf: extra)
        args.append(host)
        let out = sh("/sbin/ping", args)
        if out.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { r.error = "ping 无法执行或没有输出"; return r }

        let regex = try? NSRegularExpression(pattern: "time[=<]\\s*([0-9.]+)\\s*ms")
        var rtts: [Double] = []
        for line in out.split(separator: "\n") {
            let s = String(line)
            if s.contains("time<1ms") || s.contains("time<1 ms") { rtts.append(0.5); continue }
            guard let regex else { continue }
            let ns = s as NSString
            if let m = regex.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)),
               let v = Double(ns.substring(with: m.range(at: 1))) { rtts.append(v) }
        }
        r.recv = rtts.count
        if rtts.isEmpty { r.loss = 100; r.error = "没有收到任何响应（目标不可达或屏蔽 ICMP）"; return r }
        r.loss = (Double(count - r.recv) / Double(count) * 1000).rounded() / 10
        let n = Double(rtts.count)
        let avg = rtts.reduce(0, +) / n
        r.avg = avg.round2
        r.min = rtts.min()!.round2
        r.max = rtts.max()!.round2
        r.stddev = sqrt(rtts.map { ($0 - avg) * ($0 - avg) }.reduce(0, +) / n).round2
        let sorted = rtts.sorted()
        let idx = max(0, min(sorted.count - 1, Int(ceil(Double(sorted.count) * 0.95)) - 1))
        r.p95 = sorted[idx].round2
        for (i, v) in rtts.enumerated() where v > 30 { r.spikes += 1; r.spikeAt.append(i + 1) }
        return r
    }

    static func dns(_ domain: String) -> DNSStat {
        var r = DNSStat(domain: domain)
        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = SOCK_STREAM
        var res: UnsafeMutablePointer<addrinfo>?
        let start = Date()
        let rc = getaddrinfo(domain, "443", &hints, &res)
        r.ms = (Date().timeIntervalSince(start) * 1000).round2
        if rc != 0 { r.error = String(cString: gai_strerror(rc)) }
        if let res { freeaddrinfo(res) }
        return r
    }

    // MARK: 结论

    static func analyze(_ env: WiFiEnvInfo, _ gw: PingStats?, _ big: PingStats?, _ net: PingStats?, _ dns: [DNSStat]) -> (findings: [WFFinding], suggestions: [WFSuggestion], score: Int) {
        var f: [WFFinding] = []
        var s: [WFSuggestion] = []
        var score = 100
        var prio = 1
        func add(_ level: String, _ title: String, _ evidence: String) { f.append(WFFinding(level: level, title: title, evidence: evidence)) }
        func suggest(_ title: String, _ detail: String, _ risk: String, _ rollback: String, _ who: String) {
            s.append(WFSuggestion(priority: prio, title: title, detail: detail, risk: risk, rollback: rollback, who: who)); prio += 1
        }

        if !env.connected {
            add("warn", "未确认已连接 Wi-Fi", env.note.isEmpty ? "未读取到无线连接信息，下面数据可能来自有线或虚拟网卡" : env.note)
            score -= 20
        }

        if let c = env.conn {
            if let rssi = c.rssi {
                if rssi >= -65 {
                    add("ok", "信号强度达标", c.snr != nil ? LF("RSSI %@ dBm，SNR %@ dB", "\(rssi)", "\(c.snr!)") : LF("RSSI %@ dBm", "\(rssi)"))
                } else if rssi >= -75 {
                    add("warn", "信号偏弱", LF("RSSI %@ dBm，先考虑靠近路由/减少遮挡，再谈信道优化", "\(rssi)"))
                    score -= 15
                } else {
                    add("bad", "信号很弱", LF("RSSI %@ dBm，属于覆盖问题，改信道收益有限", "\(rssi)"))
                    score -= 30
                }
            }
            if c.band.hasPrefix("2") {
                add("warn", "连接在 2.4GHz", LF("当前 %@，2.4GHz 信道拥挤；能连 5GHz 就优先 5GHz", c.band))
                score -= 10
                suggest("优先连接 5GHz", "忘记/停用 2.4GHz 的 SSID，或在系统里把 5GHz 设为首选；2.4GHz 留给 IoT 设备（固定 20MHz，1/6/11 之一）。", "低", "重新连接原 2.4GHz 网络", "用户")
            }
            if let ch = c.channel {
                if (52...64).contains(ch) || (100...144).contains(ch) {
                    add("warn", "当前在 DFS 雷达信道", LF("信道 %@，雷达检测会触发 CAC / 强制换信道，可能周期性断流", "\(ch)"))
                    score -= 15
                    suggest("避开 DFS 信道（52-64 / 100-144）", "路由器 5GHz 手动固定到 149（或 157），频宽 80MHz。", "低；改完所有设备会短暂断网重连", "把路由器 5GHz 信道改回「自动」", "用户（需路由器管理权限）")
                }
                let w = c.widthMHz ?? 0
                let inUNII = (36...64).contains(ch)
                let hostile = env.neighbors.filter { ($0.widthMHz ?? 0) >= 160 && $0.band.hasPrefix("5") }
                if inUNII && (w >= 160 || !hostile.isEmpty) {
                    add("warn", "36-64 段有 160MHz 占道", LF("自己 %@ / %@MHz，周边 160MHz 网络 %@ 个", "\(ch)", w > 0 ? String(w) : "?", "\(hostile.count)"))
                    score -= 15
                    suggest("5GHz 固定到 149 / 157 + 80MHz", "路由器「自动」信道常优先保 160MHz，只会落在 36-64；手动固定 149（CN 区非 DFS，最多 80MHz）通常更干净。同时关闭「自动 160MHz / 自动 DFS」。", "低；会短暂断网", "把 5GHz 信道改回自动、重新开启 160MHz", "用户（需路由器管理权限）")
                }
                let same = env.neighbors.filter { $0.channel == ch && $0.band.hasPrefix("5") == c.band.hasPrefix("5") }.count
                if same >= 2 {
                    add("warn", "同信道邻居较多", LF("信道 %@ 周边有 %@ 个网络", "\(ch)", "\(same)"))
                    score -= 5
                }
            }
        }

        var gwGood = false
        if let g = gw {
            if g.recv == 0 {
                add("bad", "网关 ping 无响应", LF("%@：%@", g.host, g.error))
                score -= 20
            } else {
                gwGood = g.max < 20 && g.loss == 0
                let healthy = g.avg <= 5 && g.max < 20 && g.stddev < 5 && g.loss == 0 && g.spikes == 0
                if healthy {
                    add("ok", "无线最后一跳稳定", LF("网关 avg %@ms / max %@ms / 抖动 %@ms / 丢包 %@%", fmt(g.avg), fmt(g.max), fmt(g.stddev), fmt(g.loss, 1)))
                } else {
                    add(g.max >= 50 || g.loss >= 2 ? "bad" : "warn", "网关 ping 有长尾",
                        LF("网关 avg %@ms / max %@ms / p95 %@ms / 抖动 %@ms / >30ms 尖峰 %@ 次 / 丢包 %@%", fmt(g.avg), fmt(g.max), fmt(g.p95), fmt(g.stddev), String(g.spikes), fmt(g.loss, 1)))
                    score -= g.max >= 50 ? 25 : 12

                    if g.spikeAt.count >= 3 {
                        let gaps = zip(g.spikeAt.dropFirst(), g.spikeAt).map { $0 - $1 }
                        let avgGap = Double(gaps.reduce(0, +)) / Double(gaps.count)
                        let variance = gaps.map { (Double($0) - avgGap) * (Double($0) - avgGap) }.reduce(0, +) / Double(gaps.count)
                        if variance.squareRoot() <= avgGap * 0.35 + 0.4 {
                            score -= 8
                            let secs = avgGap * Double(g.intervalMs) / 1000.0
                            add("warn", "尖峰有规律（疑似离频扫描 / 近场互传）", LF(">30ms 尖峰 %@ 次，约每 %@ 秒一次", String(g.spikeAt.count), String(format: "%.1f", secs)))
                            suggest("关掉近场互传 / 投屏后再复测", "这类功能（AirDrop、接力、隔空播放、Windows 附近共享 / 投影到此电脑、手机互传 / 多屏协同）会让网卡周期性离频，先关掉再复测；macOS 可在「控制中心」关 AirDrop、「通用 → 隔空投送与接力」关掉接力与隔空播放接收器。", "关掉后 AirDrop/接力/隔空播放不可用；系统可能自动重启 awdl0", "重新打开对应开关；更彻底：终端执行 sudo ifconfig awdl0 up 或重启", "用户")
                            suggest("复测时别同时开 Wi-Fi 扫描", "测延迟时不要同时跑系统信息扫描或 Wi-Fi 分析类 App，扫描本身会让网卡短暂离频。", "无", "无", "用户")
                        }
                    }
                }
            }
        }

        if let b = big {
            let abnormal = b.recv == 0 || b.loss > 0 || (b.recv > 0 && b.max > 50)
            if abnormal {
                score -= 15
                add("warn", "1472B 不分片大包异常", b.recv == 0 ? b.error : LF("大包 avg %@ms / max %@ms / 丢包 %@%（小包正常大包不正常 → MTU 或隧道/重传问题）", fmt(b.avg), fmt(b.max), fmt(b.loss, 1)))
                suggest("检查 MTU / 隧道封装", "大包异常且开着 VPN/TUN 时，多与 MTU、隧道封装或分片有关；可先关闭 VPN 复测，或把 MTU 调到 1400 左右。", "调 MTU 可能让个别站点访问异常", "改回原 MTU（1500 或路由器下发的值）", "用户")
            } else {
                add("ok", "大包正常", LF("1472B 大包 avg %@ms / max %@ms / 丢包 %@%", fmt(b.avg), fmt(b.max), fmt(b.loss, 1)))
            }
        }

        if let n = net {
            if n.recv > 0 {
                if gwGood && n.avg > 30 && n.max > 80 {
                    score -= 10
                    add("warn", "外网比网关慢很多（上层问题）", LF("外网 avg %@ms / max %@ms，而网关正常 → 宽带、代理或 DNS 问题，别改 Wi-Fi 信道", fmt(n.avg), fmt(n.max)))
                    suggest("排查宽带 / 代理 / TUN", "网关稳定、外网抖：先看是否开着 VPN 或全局代理（规则分流优于全局 TUN），再测宽带本身。", "低", "恢复原网络设置", "用户")
                } else {
                    add("ok", "外网延迟正常", LF("%@ avg %@ms / max %@ms / 丢包 %@%", n.host, fmt(n.avg), fmt(n.max), fmt(n.loss, 1)))
                }
            } else {
                add("warn", "外网 ping 不通", LF("%@：%@（可能被目标屏蔽 ICMP，不代表断网）", n.host, n.error))
            }
        }

        if !env.vpn.isEmpty || env.iface.hasPrefix("utun") || env.iface.hasPrefix("tun") {
            score -= 10
            add("warn", "检测到 VPN / TUN 虚拟接口", LF("接口：%@", env.vpn.isEmpty ? env.iface : env.vpn.joined(separator: ", ")))
            suggest("复测时暂时关闭 VPN / 加速器", "确认延迟问题是否来自代理层；长期建议改为规则分流而非全局 TUN。", "关闭期间直连，部分站点可能不可达", "重新开启 VPN 即可", "用户")
        }

        if env.awdl {
            add("warn", "AWDL（AirDrop / 接力）处于 active", "awdl0 处于 active：隔空投送/接力/隔空播放会周期性离频")
            suggest("关闭隔空投送 / 接力 / 隔空播放接收器", "「控制中心 → 隔空投送 → 关闭接收」；「系统设置 → 通用 → 隔空投送与接力」关掉接力与隔空播放接收器。更彻底：sudo ifconfig awdl0 down（不替用户执行，副作用是 AirDrop/接力/通用剪贴板/随航/Apple Watch 解锁失效，系统可能自动拉起，重启恢复）。", "AirDrop、接力、通用剪贴板、随航失效", "重新打开开关，或 sudo ifconfig awdl0 up / 重启", "用户")
        }

        if let d = dns.first(where: { $0.error.isEmpty && $0.ms > 200 }) {
            score -= 5
            add("warn", "DNS 解析偏慢", LF("%@ 解析 %@ms（解析慢不等于无线卡）", d.domain, String(format: "%.0f", d.ms)))
            suggest("更换 DNS", "DNS 只影响「打开网页的第一下」；可换运营商 DNS 或可信公共 DNS（如 223.5.5.5）。", "低", "改回自动获取 DNS", "用户")
        }

        suggest("改完复测：同设备、同位置、同命令", "一次只改一个变量，改完回到本页再测一次，对比 max / 抖动 / 尖峰次数；没有改善就回滚换下一个假设。", "无", "无", "用户")
        return (f, s, max(0, min(100, score)))
    }

    static func fmt(_ v: Double, _ digits: Int = 1) -> String { String(format: "%.\(digits)f", v) }

    static func diagnose() -> WiFiReport {
        let env = collectEnv()
        var report = WiFiReport(env: env)

        let group = DispatchGroup()
        let lock = NSLock()
        var gwRes: PingStats? = nil
        var bigRes: PingStats? = nil
        var netRes: PingStats? = nil
        var dnsRes: [DNSStat] = []

        func store(_ body: @escaping () -> Void) {
            lock.lock(); body(); lock.unlock()
        }

        if !env.gateway.isEmpty {
            let gw = env.gateway
            group.enter()
            DispatchQueue.global().async {
                let r = ping(gw, label: "网关", count: 40, intervalMs: 200)
                store { gwRes = r }; group.leave()
            }
            group.enter()
            DispatchQueue.global().async {
                let r = ping(gw, label: "大包", count: 10, intervalMs: 200, extra: ["-s", "1472", "-D"])
                store { bigRes = r }; group.leave()
            }
        }
        group.enter()
        DispatchQueue.global().async {
            let r = ping("223.5.5.5", label: "外网", count: 8, intervalMs: 200)
            store { netRes = r }; group.leave()
        }
        group.enter()
        DispatchQueue.global().async {
            let list = ["www.baidu.com", "www.apple.com"].map { dns($0) }
            store { dnsRes = list }; group.leave()
        }
        group.wait()

        report.gatewayPing = gwRes
        report.bigPing = bigRes
        report.netPing = netRes
        report.dns = dnsRes
        let result = analyze(env, gwRes, bigRes, netRes, dnsRes)
        report.findings = result.findings
        report.suggestions = result.suggestions
        report.score = result.score
        return report
    }
}

private extension Double {
    var round2: Double { (self * 100).rounded() / 100 }
}

@MainActor
final class WiFiStore: ObservableObject {
    @Published var busy = false
    @Published var report: WiFiReport?
    @Published var previous: WiFiReport?
    @Published var error = ""

    private let key = "shoubian.wifi.last"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let r = try? JSONDecoder().decode(WiFiReport.self, from: data) {
            previous = r
        }
    }

    func run() {
        guard !busy else { return }
        busy = true
        error = ""
        DispatchQueue.global().async {
            let r = WiFiEngine.diagnose()
            DispatchQueue.main.async {
                if let cur = self.report { self.previous = cur }
                self.report = r
                if let data = try? JSONEncoder().encode(r) {
                    UserDefaults.standard.set(data, forKey: self.key)
                }
                self.busy = false
            }
        }
    }
}
