import { useState } from "react";
import { invoke } from "@tauri-apps/api/core";

type WifiConn = {
  ssid: string;
  bssid: string;
  channel: number | null;
  width_mhz: number | null;
  band: string;
  rssi: number | null;
  noise: number | null;
  snr: number | null;
  rate: string;
  phy: string;
  country: string;
  security: string;
};

type Neighbor = {
  ssid: string;
  channel: number | null;
  width_mhz: number | null;
  band: string;
  rssi: number | null;
};

type WifiEnv = {
  platform: string;
  connected: boolean;
  conn: WifiConn | null;
  neighbors: Neighbor[];
  gateway: string;
  iface: string;
  dns: string[];
  vpn: string[];
  awdl: boolean;
  wifi_direct: boolean;
  radio_types: string;
  note: string;
};

type PingResult = {
  host: string;
  label: string;
  sent: number;
  recv: number;
  loss_pct: number;
  min: number;
  avg: number;
  max: number;
  stddev: number;
  p95: number;
  spikes: number;
  spike_at: number[];
  interval_ms: number;
  error: string;
};

type DnsResult = { domain: string; ms: number; ips: string[]; error: string };
type Finding = { level: string; title: string; evidence: string };
type Suggestion = { priority: number; title: string; detail: string; risk: string; rollback: string; who: string };

type WifiReport = {
  generated_at: string;
  env: WifiEnv;
  gateway_ping: PingResult | null;
  big_ping: PingResult | null;
  internet_ping: PingResult | null;
  dns: DnsResult[];
  findings: Finding[];
  suggestions: Suggestion[];
  score: number;
};

const KEY = "shoubian.wifi.last";

function maskIp(ip: string) {
  const parts = ip.split(".");
  if (parts.length !== 4) return ip || "—";
  return `${parts[0]}.${parts[1]}.x.${parts[3] === "1" ? "1" : "x"}`;
}

function fmt(n: number | null | undefined, unit = "ms") {
  if (n === null || n === undefined) return "—";
  return `${n.toFixed(1)}${unit}`;
}

export default function Wifi() {
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState("");
  const [report, setReport] = useState<WifiReport | null>(null);
  const [prev, setPrev] = useState<WifiReport | null>(() => {
    try {
      const raw = localStorage.getItem(KEY);
      return raw ? (JSON.parse(raw) as WifiReport) : null;
    } catch {
      return null;
    }
  });
  const [showCompare, setShowCompare] = useState(false);

  const run = async () => {
    setBusy(true);
    setErr("");
    try {
      const r = await invoke<WifiReport>("wifi_diagnose");
      setReport(r);
      const old = localStorage.getItem(KEY);
      if (old) {
        try {
          setPrev(JSON.parse(old) as WifiReport);
        } catch {
          /* 忽略 */
        }
      }
      try {
        localStorage.setItem(KEY, JSON.stringify(r));
      } catch {
        /* 忽略 */
      }
    } catch (e: any) {
      setErr(typeof e === "string" ? e : e?.message ?? String(e));
    } finally {
      setBusy(false);
    }
  };

  const env = report?.env;
  const conn = env?.conn ?? null;
  const gw = report?.gateway_ping ?? null;
  const big = report?.big_ping ?? null;
  const net = report?.internet_ping ?? null;
  const neighbors = env?.neighbors ?? [];
  const sameChannel = conn?.channel ? neighbors.filter((n) => n.channel === conn.channel).length : 0;
  const wide160 = neighbors.filter((n) => (n.width_mhz ?? 0) >= 160).length;

  const cmp = (() => {
    if (!report || !prev) return null;
    const a = prev.gateway_ping;
    const b = report.gateway_ping;
    if (!a || !b) return null;
    const rows = [
      { name: "网关 ping avg", a: fmt(a.avg), b: fmt(b.avg) },
      { name: "网关 ping max", a: fmt(a.max), b: fmt(b.max) },
      { name: "网关 ping stddev", a: fmt(a.stddev), b: fmt(b.stddev) },
      { name: "p95", a: fmt(a.p95), b: fmt(b.p95) },
      { name: ">30ms 尖峰次数", a: String(a.spikes), b: String(b.spikes) },
      { name: "丢包", a: `${a.loss_pct}%`, b: `${b.loss_pct}%` },
      { name: "RSSI", a: prev.env.conn?.rssi != null ? `${prev.env.conn.rssi} dBm` : "—", b: conn?.rssi != null ? `${conn.rssi} dBm` : "—" },
      {
        name: "信道 / 频宽",
        a: prev.env.conn?.channel ? `${prev.env.conn.channel} / ${prev.env.conn.width_mhz ?? "?"}MHz` : "—",
        b: conn?.channel ? `${conn.channel} / ${conn.width_mhz ?? "?"}MHz` : "—",
      },
      { name: "评分", a: String(prev.score), b: String(report.score) },
    ];
    return rows;
  })();

  return (
    <div className="tool-page">
      <div className="tool-head">
        <div>
          <h2>Wi-Fi 排查</h2>
          <p>只读诊断 · 尾延迟 · 信道干扰 · VPN / DNS</p>
        </div>
        <div className="row gap">
          <button className="btn primary" onClick={run} disabled={busy}>
            {busy ? "诊断中…（约 15 秒）" : report ? "重新诊断" : "开始诊断"}
          </button>
        </div>
      </div>

      <div className="wifi-wrap">
        <div className="card form-card">
          <p className="muted small" style={{ margin: 0 }}>
            全程只读：只跑查询命令与 ping，不改任何系统 / 路由器配置，也不需要 sudo。
            报告里 SSID、BSSID 均已打码。
          </p>
          {err && <div className="error-box">{err}</div>}
          {busy && <div className="muted small" style={{ marginTop: 8 }}>正在采集无线信息、网关 ping（40 次）、大包、外网与 DNS…</div>}
          {!report && !busy && !err && (
            <p className="muted small" style={{ marginTop: 10 }}>
              点「开始诊断」：先测「设备 ↔ 网关」这一跳的尾延迟（avg / max / p95 / 抖动 / &gt;30ms 尖峰），
              再大包与外部对比，然后按信道、频宽、VPN、DNS 逐条给出结论和建议。
            </p>
          )}
        </div>

        {report && env && (
          <>
            <div className="card form-card">
              <div className="wf-score-row">
                <div className={"wf-score " + (report.score >= 80 ? "ok" : report.score >= 60 ? "warn" : "bad")}>
                  {report.score}
                </div>
                <div>
                  <div className="wf-score-title">无线体检评分</div>
                  <div className="muted small">
                    {report.findings.find((f) => f.level === "bad")?.title ||
                      report.findings.find((f) => f.level === "warn")?.title ||
                      "未发现明显问题"}
                  </div>
                </div>
              </div>

              <div className="divider" />
              <div className="wf-sec">结论</div>
              {report.findings.map((f, i) => (
                <div key={i} className={"wf-finding " + f.level}>
                  <span className="wf-dot" />
                  <div>
                    <b>{f.title}</b>
                    <div className="wf-ev">{f.evidence}</div>
                  </div>
                </div>
              ))}
            </div>

            <div className="card form-card">
              <div className="wf-sec" style={{ marginTop: 0 }}>
                关键数据
              </div>
              <div className="wf-grid">
                <div>
                  <span>平台</span>
                  <b>{env.platform}</b>
                </div>
                <div>
                  <span>接口 / 默认路由</span>
                  <b>{env.iface || "—"}</b>
                </div>
                <div>
                  <span>网关</span>
                  <b>{maskIp(env.gateway)}</b>
                </div>
                <div>
                  <span>已连 Wi-Fi</span>
                  <b>{env.connected ? conn?.ssid || "已连接" : "未检测到"}</b>
                </div>
                <div>
                  <span>频段 / 信道 / 频宽</span>
                  <b>
                    {conn
                      ? `${conn.band || "—"} / ${conn.channel ?? "—"} / ${conn.width_mhz != null ? conn.width_mhz + "MHz" : "—"}`
                      : "—"}
                  </b>
                </div>
                <div>
                  <span>RSSI / SNR</span>
                  <b>
                    {conn && conn.rssi != null ? `${conn.rssi} dBm` : "—"}
                    {conn && conn.snr != null ? ` / ${conn.snr} dB` : ""}
                  </b>
                </div>
                <div>
                  <span>PHY / 协商速率</span>
                  <b>{conn ? `${conn.phy || "—"} ${conn.rate ? "· " + conn.rate : ""}` : "—"}</b>
                </div>
                <div>
                  <span>加密 / 国家码</span>
                  <b>{conn ? `${conn.security || "—"}${conn.country ? " · " + conn.country : ""}` : "—"}</b>
                </div>
                <div>
                  <span>邻区 / 同信道 / 160MHz</span>
                  <b>
                    {neighbors.length} / {sameChannel} / {wide160}
                  </b>
                </div>
                <div>
                  <span>VPN / TUN</span>
                  <b>{env.vpn.length ? env.vpn.join(", ") : "无"}</b>
                </div>
              </div>
              {env.note && (
                <p className="muted small" style={{ marginTop: 10 }}>
                  {env.note}
                </p>
              )}
              {env.radio_types && (
                <p className="muted small" style={{ marginTop: 6 }}>
                  网卡支持：{env.radio_types}
                </p>
              )}
            </div>

            <div className="card form-card">
              <div className="wf-sec" style={{ marginTop: 0 }}>
                延迟体检（尾延迟优先）
              </div>
              {[
                { p: gw, name: "网关（无线最后一跳）" },
                { p: big, name: "1472B 不分片大包" },
                { p: net, name: "外网 223.5.5.5" },
              ].map(({ p, name }) =>
                p ? (
                  <div key={name} className="wf-ping">
                    <div className="wf-ping-name">{name}</div>
                    {p.recv === 0 ? (
                      <div className="wf-ev">{p.error || "无响应"}</div>
                    ) : (
                      <>
                        <div className="wf-ping-nums">
                          <span>
                            avg <b>{fmt(p.avg)}</b>
                          </span>
                          <span>
                            max <b>{fmt(p.max)}</b>
                          </span>
                          <span>
                            p95 <b>{fmt(p.p95)}</b>
                          </span>
                          <span>
                            抖动 <b>{fmt(p.stddev)}</b>
                          </span>
                          <span>
                            尖峰 <b>{p.spikes}</b>
                          </span>
                          <span>
                            丢包 <b>{p.loss_pct}%</b>
                          </span>
                        </div>
                        {p.spike_at.length > 0 && (
                          <div className="wf-ev">尖峰出现在第 {p.spike_at.join("、")} 个包（每 {p.interval_ms}ms 一个）</div>
                        )}
                      </>
                    )}
                  </div>
                ) : null
              )}
              {report.dns.length > 0 && (
                <div className="wf-ping">
                  <div className="wf-ping-name">DNS 解析</div>
                  <div className="wf-ping-nums">
                    {report.dns.map((d) => (
                      <span key={d.domain}>
                        {d.domain.replace("www.", "")} <b>{d.error ? "失败" : `${Math.round(d.ms)}ms`}</b>
                      </span>
                    ))}
                  </div>
                </div>
              )}
            </div>

            <div className="card form-card">
              <div className="wf-sec" style={{ marginTop: 0 }}>
                优化建议（按优先级）
              </div>
              {report.suggestions.map((s, i) => (
                <div key={i} className="wf-sug">
                  <div className="wf-sug-title">
                    <span className="wf-pri">{s.priority}</span>
                    {s.title}
                  </div>
                  <div className="wf-sug-detail">{s.detail}</div>
                  <div className="wf-sug-meta">
                    谁来做：{s.who} · 风险：{s.risk} · 回滚：{s.rollback}
                  </div>
                </div>
              ))}
              <p className="muted small" style={{ marginTop: 6 }}>
                一次只改一个变量，改完回到本页再测一次；没改善就回滚，换下一个假设。
              </p>
            </div>

            {prev && (
              <div className="card form-card">
                <div className="row between">
                  <div className="wf-sec" style={{ marginTop: 0 }}>
                    同口径复测对比
                  </div>
                  <button className="btn ghost" onClick={() => setShowCompare((v) => !v)}>
                    {showCompare ? "收起" : "对比上次"}
                  </button>
                </div>
                {showCompare && cmp && (
                  <table className="wf-table">
                    <thead>
                      <tr>
                        <th>指标</th>
                        <th>上次</th>
                        <th>本次</th>
                      </tr>
                    </thead>
                    <tbody>
                      {cmp.map((r) => (
                        <tr key={r.name}>
                          <td>{r.name}</td>
                          <td>{r.a}</td>
                          <td>
                            <b>{r.b}</b>
                          </td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                )}
                {showCompare && !cmp && <p className="muted small">上次记录不完整，无法对比。</p>}
              </div>
            )}
          </>
        )}
      </div>
    </div>
  );
}
