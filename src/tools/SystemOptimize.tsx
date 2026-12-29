import { useEffect, useState } from "react";
import { invoke } from "@tauri-apps/api/core";

type Item = { label: string; path: string; size: number; kind: string };
type QResult = { count: number; bytes: number; quarantine_dir: string; errors: string[] };

export default function SystemOptimize() {
  const [items, setItems] = useState<Item[]>([]);
  const [selected, setSelected] = useState<Set<string>>(new Set());
  const [scanning, setScanning] = useState(false);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");
  const [qdir, setQdir] = useState("");

  const scan = async () => {
    setScanning(true);
    setError("");
    setMessage("");
    try {
      const list = await invoke<Item[]>("optimize_scan");
      setItems(list);
      setSelected(new Set(list.map((x) => x.path)));
    } catch (e: any) {
      setError(String(e?.message ?? e));
    } finally {
      setScanning(false);
    }
  };

  useEffect(() => {
    scan();
  }, []);

  const total = items.filter((x) => selected.has(x.path)).reduce((s, x) => s + x.size, 0);
  const totalAll = items.reduce((s, x) => s + x.size, 0);

  const toggle = (p: string) => {
    setSelected((prev) => {
      const next = new Set(prev);
      if (next.has(p)) next.delete(p);
      else next.add(p);
      return next;
    });
  };

  const clean = async () => {
    if (selected.size === 0) return;
    setBusy(true);
    setError("");
    setMessage("");
    try {
      const paths = items.filter((x) => selected.has(x.path)).map((x) => x.path);
      const r = await invoke<QResult>("optimize_quarantine", { paths });
      setQdir(r.quarantine_dir);
      setMessage(`已移入隔离区 ${r.count} 项，释放约 ${formatBytes(r.bytes)}`);
      if (r.errors.length) setError("部分项目未能移动（可能被占用）：" + r.errors.join("；"));
      await scan();
    } catch (e: any) {
      setError(String(e?.message ?? e));
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="tool-page">
      <div className="tool-head">
        <div>
          <h2>系统优化</h2>
          <p>扫描缓存并移入隔离区（不直接删除）</p>
        </div>
        <button className="btn ghost" onClick={scan} disabled={scanning}>{scanning ? "扫描中…" : "重新扫描"}</button>
      </div>
      <div className="card form-card">
        <div className="row gap" style={{ marginBottom: 12 }}>
          <b>可清理项 {items.length} 个</b>
          <span className="muted small">合计 {formatBytes(totalAll)} · 已选 {formatBytes(total)}</span>
          <button className="btn" style={{ marginLeft: "auto" }} onClick={() => setSelected(new Set(items.map((x) => x.path)))}>全选</button>
          <button className="btn" onClick={() => setSelected(new Set())}>全不选</button>
        </div>
        {items.length === 0 && !scanning && <p className="muted">没有找到可清理的缓存。</p>}
        <ul className="optimize-list">
          {items.map((it) => (
            <li key={it.path}>
              <label className="opt-label">
                <input type="checkbox" checked={selected.has(it.path)} onChange={() => toggle(it.path)} />
                <span className="opt-name">{it.label}</span>
                <span className="muted small opt-path">{it.path}</span>
                <span className="opt-size">{formatBytes(it.size)}</span>
              </label>
            </li>
          ))}
        </ul>
        <div className="row gap" style={{ marginTop: 16 }}>
          <button className="btn primary" onClick={clean} disabled={busy || selected.size === 0}>
            {busy ? "处理中…" : `移入隔离区（${selected.size} 项）`}
          </button>
          <span className="muted small">清理前请关闭正在使用的浏览器 / 构建工具</span>
        </div>
        {message && <div className="ok-box">{message}{qdir ? `（隔离区：${qdir}）` : ""}</div>}
        {error && <div className="error-box">{error}</div>}
      </div>
      <div className="card note-card" style={{ marginTop: 16 }}>
        <h3>说明</h3>
        <p className="muted">只扫描 npm / pip / Gradle / HuggingFace / 浏览器缓存 / 崩溃转储等可再生成的数据。</p>
        <p className="muted">移入隔离区后原位置不再占用空间；被占用的文件会跳过并提示。</p>
        <p className="muted">本版本未提供一键恢复/清空隔离区界面，路径会在完成后显示。</p>
      </div>
    </div>
  );
}

function formatBytes(n: number) {
  if (n < 1024) return `${n} B`;
  if (n < 1024 * 1024) return `${(n / 1024).toFixed(1)} KB`;
  if (n < 1024 * 1024 * 1024) return `${(n / 1024 / 1024).toFixed(1)} MB`;
  return `${(n / 1024 / 1024 / 1024).toFixed(2)} GB`;
}
