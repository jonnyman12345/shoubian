import { useEffect, useState } from "react";
import { invoke } from "@tauri-apps/api/core";

type Disk = { name: string; mount: string; total: number; available: number };
type Info = {
  os: string;
  host: string;
  cpu_brand: string;
  cores: number;
  cpu_usage: number;
  total_mem: number;
  used_mem: number;
  disks: Disk[];
  uptime: number;
};

function gb(n: number) {
  return (n / 1024 / 1024 / 1024).toFixed(1);
}
function fmtUptime(sec: number) {
  const d = Math.floor(sec / 86400);
  const h = Math.floor((sec % 86400) / 3600);
  const m = Math.floor((sec % 3600) / 60);
  return `${d} 天 ${h} 小时 ${m} 分钟`;
}

export default function SystemInfoView() {
  const [info, setInfo] = useState<Info | null>(null);
  const [error, setError] = useState("");
  const [loading, setLoading] = useState(false);

  const load = async () => {
    setLoading(true);
    setError("");
    try {
      setInfo(await invoke<Info>("system_info"));
    } catch (e: any) {
      setError(String(e?.message ?? e));
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    load();
  }, []);

  const memPct = info && info.total_mem ? (info.used_mem / info.total_mem) * 100 : 0;

  return (
    <div className="tool-page">
      <div className="tool-head">
        <div>
          <h2>系统信息</h2>
          <p>CPU、内存、磁盘与系统概况</p>
        </div>
        <button className="btn ghost" onClick={load} disabled={loading}>{loading ? "刷新中…" : "刷新"}</button>
      </div>
      {error && <div className="error-box">{error}</div>}
      {info && (
        <>
          <div className="stat-grid">
            <div className="card stat-card">
              <div className="stat-label">CPU</div>
              <div className="stat-big">{info.cpu_usage.toFixed(1)}%</div>
              <div className="stat-sub">{info.cpu_brand || "CPU"}</div>
              <div className="bar"><div className="bar-fill" style={{ width: `${Math.min(100, info.cpu_usage)}%` }} /></div>
              <div className="stat-sub">{info.cores} 个逻辑核心</div>
            </div>
            <div className="card stat-card">
              <div className="stat-label">内存</div>
              <div className="stat-big">{memPct.toFixed(1)}%</div>
              <div className="stat-sub">{gb(info.used_mem)} GB / {gb(info.total_mem)} GB</div>
              <div className="bar"><div className="bar-fill" style={{ width: `${Math.min(100, memPct)}%` }} /></div>
              <div className="stat-sub">已用 / 总计</div>
            </div>
            <div className="card stat-card">
              <div className="stat-label">系统</div>
              <div className="stat-big" style={{ fontSize: 20 }}>{info.os}</div>
              <div className="stat-sub">主机名：{info.host}</div>
              <div className="stat-sub">已运行：{fmtUptime(info.uptime)}</div>
            </div>
          </div>
          <div className="card" style={{ marginTop: 16 }}>
            <h3 style={{ fontSize: 15, marginBottom: 10 }}>磁盘</h3>
            {info.disks.map((d, i) => {
              const used = d.total - d.available;
              const pct = d.total ? (used / d.total) * 100 : 0;
              return (
                <div key={i} className="disk-row">
                  <div className="disk-head">
                    <b>{d.mount}</b>
                    <span className="muted small">{d.name}</span>
                    <span className="muted small" style={{ marginLeft: "auto" }}>{gb(used)} GB / {gb(d.total)} GB（{pct.toFixed(0)}%）</span>
                  </div>
                  <div className="bar"><div className="bar-fill" style={{ width: `${pct}%` }} /></div>
                </div>
              );
            })}
            {info.disks.length === 0 && <p className="muted">没有读取到磁盘信息</p>}
          </div>
          <p className="muted small" style={{ marginTop: 14 }}>
            数据来自系统接口；完整的温度/风扇/SMART 监控需要额外硬件组件，后续版本接入。
          </p>
        </>
      )}
    </div>
  );
}
