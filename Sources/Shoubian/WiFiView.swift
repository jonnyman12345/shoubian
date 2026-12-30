import SwiftUI

struct WiFiView: View {
    @StateObject private var store = WiFiStore()
    @State private var showCompare = false

    var body: some View {
        VStack(spacing: 0) {
            topbar
            Rectangle().fill(Theme.hairline).frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    intro
                    if store.busy { busyRow }
                    if !store.error.isEmpty {
                        Text(store.error)
                            .font(.system(size: 12))
                            .foregroundColor(Color(hex: 0xB42318))
                    }
                    if let r = store.report {
                        reportBody(r)
                    }
                }
                .padding(22)
                .frame(maxWidth: 860, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(Color.white)
    }

    // MARK: 顶部

    private var topbar: some View {
        HStack(spacing: 10) {
            Text("Wi-Fi 排查").font(.system(size: 19, weight: .semibold))
            Text("只读诊断 · 尾延迟 · 信道干扰 · VPN / DNS")
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
            Spacer()
            ChipView(icon: "lock.shield", text: "只读诊断 · 不改系统设置")
            Button {
                store.run()
            } label: {
                Text(store.busy ? "诊断中…（约 15 秒）" : (store.report == nil ? "开始诊断" : "重新诊断"))
                    .font(.system(size: 12.5, weight: .medium))
                    .padding(.horizontal, 14)
                    .frame(height: 30)
                    .background(store.busy ? Color(hex: 0xB9D9FF) : Color(hex: 0x0B7BEA), in: Capsule())
                    .foregroundColor(.white)
            }
            .buttonStyle(.plain)
            .disabled(store.busy)
        }
        .padding(.horizontal, 22)
        .frame(height: 56)
    }

    private var intro: some View {
        Text("全程只读：只跑查询命令与 ping，不改任何系统 / 路由器配置，也不需要管理员权限。报告里 SSID、BSSID 均已打码。")
            .font(.system(size: 12))
            .foregroundColor(Theme.sub)
    }

    private var busyRow: some View {
        HStack(spacing: 10) {
            ProgressView().controlSize(.small)
            Text("正在采集无线信息、网关 ping（40 次）、大包、外网与 DNS…")
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
        }
    }

    // MARK: 卡片

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: 0xFAFAFC), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xEBEBEF), lineWidth: 1))
    }

    private func sectionTitle(_ t: String) -> some View {
        Text(t).font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x8C8C92))
    }

    @ViewBuilder
    private func reportBody(_ r: WiFiReport) -> some View {
        // 评分
        card {
            HStack(spacing: 14) {
                Text("\(r.score)")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(scoreColor(r.score))
                    .frame(width: 64, height: 64)
                    .background(scoreColor(r.score).opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text("无线体检评分").font(.system(size: 14, weight: .semibold))
                    Text(summary(r)).font(.system(size: 12)).foregroundColor(Theme.sub)
                }
                Spacer()
            }
        }

        // 结论
        card {
            sectionTitle("结论")
            ForEach(r.findings) { f in
                HStack(alignment: .top, spacing: 9) {
                    Circle().fill(levelColor(f.level)).frame(width: 8, height: 8).padding(.top, 5)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(LocalizedStringKey(f.title)).font(.system(size: 13, weight: .semibold))
                        Text(LocalizedStringKey(f.evidence)).font(.system(size: 11.5)).foregroundColor(Theme.sub).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }

        // 关键数据
        card {
            sectionTitle("关键数据")
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 12) {
                kv("平台", r.env.platform)
                kv("接口 / 默认路由", r.env.iface.isEmpty ? "—" : r.env.iface)
                kv("网关", maskIp(r.env.gateway))
                kv("已连 Wi-Fi", r.env.connected ? (r.env.conn?.ssid ?? "—") : "未检测到")
                kv("频段 / 信道 / 频宽", channelText(r.env.conn))
                kv("RSSI / SNR", signalText(r.env.conn))
                kv("PHY / 速率", phyText(r.env.conn))
                kv("加密 / 国家码", securityText(r.env.conn))
                kv("邻区 / 同信道 / 160MHz", "\(r.env.neighbors.count) / \(sameChannelCount(r)) / \(wideCount(r))")
                kv("VPN / TUN", r.env.vpn.isEmpty ? "无" : r.env.vpn.joined(separator: ", "))
                kv("DNS", r.env.dns.isEmpty ? "—" : r.env.dns.joined(separator: ", "))
            }
            if !r.env.note.isEmpty {
                Text(r.env.note).font(.system(size: 11.5)).foregroundColor(Theme.faint)
            }
        }

        // 延迟
        card {
            sectionTitle("延迟体检（尾延迟优先）")
            if let g = r.gatewayPing { pingBlock("网关（无线最后一跳）", g) }
            if let b = r.bigPing { pingBlock("1472B 不分片大包", b) }
            if let n = r.netPing { pingBlock("外网 223.5.5.5", n) }
            if !r.dns.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("DNS 解析").font(.system(size: 12.5, weight: .semibold))
                    HStack(spacing: 14) {
                        ForEach(r.dns, id: \.domain) { d in
                            Text("\(d.domain.replacingOccurrences(of: "www.", with: "")) \(d.error.isEmpty ? "\(Int(d.ms))ms" : "失败")")
                                .font(.system(size: 11.5))
                                .foregroundColor(Theme.sub)
                        }
                    }
                }
            }
        }

        // 建议
        card {
            sectionTitle("优化建议（按优先级）")
            ForEach(r.suggestions) { s in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 7) {
                        Text("\(s.priority)")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(Color(hex: 0x0369A1))
                            .frame(width: 20, height: 20)
                            .background(Color(hex: 0xE0F2FE), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        Text(LocalizedStringKey(s.title)).font(.system(size: 13, weight: .semibold))
                    }
                    Text(LocalizedStringKey(s.detail)).font(.system(size: 12)).foregroundColor(Color(hex: 0x334155)).fixedSize(horizontal: false, vertical: true)
                    Text(LF("谁来做：%@ · 风险：%@ · 回滚：%@", L(s.who), L(s.risk), L(s.rollback)))
                        .font(.system(size: 11)).foregroundColor(Theme.faint).fixedSize(horizontal: false, vertical: true)
                }
            }
            Text("一次只改一个变量，改完回到本页再测一次；没改善就回滚，换下一个假设。")
                .font(.system(size: 11.5)).foregroundColor(Theme.faint)
        }

        // 对比
        if let prev = store.previous, prev.gatewayPing != nil, r.gatewayPing != nil {
            compareCard(prev: prev, cur: r)
        }
    }

    @ViewBuilder
    private func compareCard(prev: WiFiReport, cur: WiFiReport) -> some View {
        card {
            HStack {
                sectionTitle("同口径复测对比")
                Spacer()
                Button { showCompare.toggle() } label: {
                    Text(showCompare ? "收起" : "对比上次").font(.system(size: 12, weight: .medium)).foregroundColor(Color(hex: 0x0B7BEA))
                }.buttonStyle(.plain)
            }
            if showCompare {
                ForEach(Array(compareRows(prev: prev, cur: cur).enumerated()), id: \.offset) { _, row in
                    HStack {
                        Text(LocalizedStringKey(row.0)).font(.system(size: 12)).foregroundColor(Theme.sub)
                        Spacer()
                        Text(row.1).font(.system(size: 12)).foregroundColor(Theme.faint).frame(width: 110, alignment: .trailing)
                        Image(systemName: "arrow.right").font(.system(size: 9)).foregroundColor(Theme.faint)
                        Text(row.2).font(.system(size: 12, weight: .semibold)).frame(width: 110, alignment: .trailing)
                    }
                }
            }
        }
    }

    private func kv(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(LocalizedStringKey(title)).font(.system(size: 10.5)).foregroundColor(Theme.faint)
            Text(value).font(.system(size: 12.5, weight: .medium)).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func pingBlock(_ name: String, _ p: PingStats) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(LocalizedStringKey(name)).font(.system(size: 12.5, weight: .semibold))
            if p.recv == 0 {
                Text(p.error).font(.system(size: 11.5)).foregroundColor(Theme.sub)
            } else {
                HStack(spacing: 12) {
                    stat("avg", String(format: "%.1f ms", p.avg))
                    stat("max", String(format: "%.1f ms", p.max))
                    stat("p95", String(format: "%.1f ms", p.p95))
                    stat("抖动", String(format: "%.1f ms", p.stddev))
                    stat("尖峰", "\(p.spikes)")
                    stat("丢包", String(format: "%.1f%%", p.loss))
                }
                if !p.spikeAt.isEmpty {
                    Text(LF("尖峰出现在第 %@ 个包（每 %@ms 一个）", p.spikeAt.map(String.init).joined(separator: "、"), String(p.intervalMs)))
                        .font(.system(size: 11)).foregroundColor(Theme.sub)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }

    private func stat(_ name: String, _ value: String) -> some View {
        HStack(spacing: 3) {
            Text(LocalizedStringKey(name)).font(.system(size: 11)).foregroundColor(Theme.faint)
            Text(value).font(.system(size: 11.5, weight: .semibold)).foregroundColor(Color(hex: 0x0F172A))
        }
    }

    // MARK: 数据与对比

    private func scoreColor(_ score: Int) -> Color {
        score >= 80 ? Color(hex: 0x157347) : (score >= 60 ? Color(hex: 0xB45309) : Color(hex: 0xB42318))
    }

    private func levelColor(_ level: String) -> Color {
        switch level {
        case "ok": return Color(hex: 0x16A34A)
        case "bad": return Color(hex: 0xDC2626)
        default: return Color(hex: 0xF59E0B)
        }
    }

    private func summary(_ r: WiFiReport) -> String {
        if let bad = r.findings.first(where: { $0.level == "bad" }) { return L(bad.title) }
        if let warn = r.findings.first(where: { $0.level == "warn" }) { return L(warn.title) }
        return L("未发现明显问题")
    }

    private func maskIp(_ ip: String) -> String {
        let parts = ip.split(separator: ".").map(String.init)
        guard parts.count == 4 else { return ip.isEmpty ? "—" : ip }
        return "\(parts[0]).\(parts[1]).x.\(parts[3] == "1" ? "1" : "x")"
    }

    private func channelText(_ c: WiFiConnInfo?) -> String {
        guard let c else { return "—" }
        let w = c.widthMHz.map { "\($0)MHz" } ?? "—"
        return "\(c.band.isEmpty ? "—" : c.band) / \(c.channel.map(String.init) ?? "—") / \(w)"
    }

    private func signalText(_ c: WiFiConnInfo?) -> String {
        guard let c else { return "—" }
        var s = c.rssi.map { "\($0) dBm" } ?? "—"
        if let snr = c.snr { s += " / \(snr) dB" }
        return s
    }

    private func phyText(_ c: WiFiConnInfo?) -> String {
        guard let c else { return "—" }
        return "\(c.phy.isEmpty ? "—" : c.phy)\(c.rate.isEmpty ? "" : " · " + c.rate)"
    }

    private func securityText(_ c: WiFiConnInfo?) -> String {
        guard let c else { return "—" }
        return "\(c.security.isEmpty ? "—" : c.security)\(c.country.isEmpty ? "" : " · " + c.country)"
    }

    private func sameChannelCount(_ r: WiFiReport) -> Int {
        guard let ch = r.env.conn?.channel else { return 0 }
        return r.env.neighbors.filter { $0.channel == ch }.count
    }

    private func wideCount(_ r: WiFiReport) -> Int {
        r.env.neighbors.filter { ($0.widthMHz ?? 0) >= 160 }.count
    }

    private func compareRows(prev: WiFiReport, cur: WiFiReport) -> [(String, String, String)] {
        var rows: [(String, String, String)] = []
        if let a = prev.gatewayPing, let b = cur.gatewayPing {
            rows.append(("网关 avg", String(format: "%.1f ms", a.avg), String(format: "%.1f ms", b.avg)))
            rows.append(("网关 max", String(format: "%.1f ms", a.max), String(format: "%.1f ms", b.max)))
            rows.append(("网关抖动", String(format: "%.1f ms", a.stddev), String(format: "%.1f ms", b.stddev)))
            rows.append(("尖峰次数", "\(a.spikes)", "\(b.spikes)"))
            rows.append(("丢包", String(format: "%.1f%%", a.loss), String(format: "%.1f%%", b.loss)))
        }
        rows.append(("RSSI", prev.env.conn?.rssi.map { "\($0) dBm" } ?? "—", cur.env.conn?.rssi.map { "\($0) dBm" } ?? "—"))
        rows.append(("信道 / 频宽", channelText(prev.env.conn), channelText(cur.env.conn)))
        rows.append(("评分", "\(prev.score)", "\(cur.score)"))
        return rows
    }
}
