import { useState } from "react";
import { invoke } from "@tauri-apps/api/core";

type ParcelEvent = { time: string; context: string; location: string };
type ParcelResult = {
  carrier: string;
  carrier_name: string;
  number: string;
  state: string;
  status: string;
  events: ParcelEvent[];
};

export default function Parcel() {
  const [number, setNumber] = useState("");
  const [result, setResult] = useState<ParcelResult | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");

  const query = async () => {
    const n = number.trim();
    if (!n || busy) return;
    setBusy(true);
    setError("");
    setResult(null);
    try {
      const r = await invoke<ParcelResult>("parcel_query", { number: n });
      setResult(r);
      const hist = JSON.parse(localStorage.getItem("shoubian.parcel.history") || "[]");
      const merged = [n, ...hist.filter((x: string) => x !== n)].slice(0, 10);
      localStorage.setItem("shoubian.parcel.history", JSON.stringify(merged));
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
          <h2>快递查询</h2>
          <p>输入单号自动识别快递公司（快递100 接口）</p>
        </div>
      </div>
      <div className="parcel-wrap">
        <div className="card form-card">
          <div className="health-input-row">
            <input
              className="input"
              value={number}
              placeholder="粘贴或输入快递单号"
              onChange={(e) => setNumber(e.target.value)}
              onKeyDown={(e) => e.key === "Enter" && query()}
            />
            <button className="btn primary" onClick={query} disabled={busy || !number.trim()}>
              {busy ? "查询中…" : "查询"}
            </button>
          </div>
          {error && <div className="error-box">{error}</div>}
          {result && (
            <div className="parcel-result">
              <div className="parcel-summary">
                <div>
                  <div className="parcel-carrier">{result.carrier_name} · {result.number}</div>
                  <div className="muted small">{result.carrier}</div>
                </div>
                <span className="state-chip">{result.state}</span>
              </div>
              <div className="parcel-timeline">
                {result.events.map((ev, i) => (
                  <div key={i} className={"parcel-event" + (i === 0 ? " latest" : "")}>
                    <div className="parcel-dot" />
                    <div className="parcel-body">
                      <div className="parcel-context">{ev.context}</div>
                      <div className="muted small">{ev.time}{ev.location ? ` · ${ev.location}` : ""}</div>
                    </div>
                  </div>
                ))}
              </div>
            </div>
          )}
        </div>
        <div className="card note-card">
          <h3>说明</h3>
          <p className="muted">只把单号发送到快递100 查询，历史记录只保存在本机。</p>
          <p className="muted">部分单号可能因限流或接口调整暂时查不到，可稍后重试。</p>
          <p className="muted">数据仅供参考，请以快递公司官方结果为准。</p>
        </div>
      </div>
    </div>
  );
}
