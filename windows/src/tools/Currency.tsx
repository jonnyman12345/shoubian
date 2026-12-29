import { useEffect, useMemo, useState } from "react";
import { invoke } from "@tauri-apps/api/core";

type RatesResponse = { base: string; updated: string; rates: Record<string, number> };

const NAMES: Record<string, string> = {
  USD: "美元", CNY: "人民币", EUR: "欧元", GBP: "英镑", JPY: "日元", HKD: "港元",
  TWD: "新台币", AUD: "澳大利亚元", NZD: "新西兰元", CAD: "加拿大元", CHF: "瑞士法郎",
  SGD: "新加坡元", KRW: "韩元", THB: "泰铢", MYR: "马来西亚林吉特", IDR: "印尼盾",
  PHP: "菲律宾比索", VND: "越南盾", INR: "印度卢比", AED: "阿联酋迪拉姆",
  SAR: "沙特里亚尔", RUB: "俄罗斯卢布", TRY: "土耳其里拉", ZAR: "南非兰特",
  BRL: "巴西雷亚尔", MXN: "墨西哥比索", SEK: "瑞典克朗", NOK: "挪威克朗",
  DKK: "丹麦克朗", PLN: "波兰兹罗提", CZK: "捷克克朗", HUF: "匈牙利福林",
};

const COMMON = ["USD", "CNY", "EUR", "GBP", "JPY", "HKD", "AUD", "NZD", "CAD", "SGD", "CHF", "KRW"];

function fmtAmount(n: number, code: string): string {
  const digits = ["JPY", "KRW", "IDR", "VND"].includes(code) ? 0 : 2;
  try {
    return new Intl.NumberFormat("zh-CN", {
      minimumFractionDigits: digits,
      maximumFractionDigits: digits,
    }).format(n);
  } catch {
    return n.toFixed(digits);
  }
}

export default function Currency() {
  const [data, setData] = useState<RatesResponse | null>(null);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState("");
  const [amount, setAmount] = useState("1");
  const [from, setFrom] = useState("USD");
  const [to, setTo] = useState("CNY");
  const [updatedAt, setUpdatedAt] = useState(0);

  const load = async (force = false) => {
    setError("");
    setLoading(true);
    try {
      const cached = localStorage.getItem("shoubian.rates.v1");
      if (!force && cached) {
        const parsed = JSON.parse(cached) as { data: RatesResponse; at: number };
        if (Date.now() - parsed.at < 6 * 3600 * 1000) {
          setData(parsed.data);
          setUpdatedAt(parsed.at);
          setLoading(false);
        }
      }
      const fresh = await invoke<RatesResponse>("fetch_rates");
      setData(fresh);
      const now = Date.now();
      setUpdatedAt(now);
      localStorage.setItem("shoubian.rates.v1", JSON.stringify({ data: fresh, at: now }));
    } catch (e: any) {
      if (!data) setError(String(e?.message ?? e));
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    load(false);
  }, []);

  const codes = useMemo(() => {
    if (!data) return COMMON;
    const rest = Object.keys(data.rates).filter((c) => !COMMON.includes(c)).sort();
    return [...COMMON.filter((c) => data.rates[c] !== undefined), ...rest];
  }, [data]);

  const num = Number(amount);
  const valid = Number.isFinite(num) && num >= 0;
  const rate = data && valid ? (data.rates[to] ?? 0) / (data.rates[from] ?? 1) : 0;
  const result = data && valid ? num * rate : 0;

  const swap = () => {
    setFrom(to);
    setTo(from);
  };

  return (
    <div className="tool-page">
      <div className="tool-head">
        <div>
          <h2>货币换算</h2>
          <p>实时汇率，离线可用上次缓存</p>
        </div>
        <button className="btn ghost" onClick={() => load(true)} disabled={loading}>
          {loading ? "刷新中…" : "刷新汇率"}
        </button>
      </div>
      <div className="currency-wrap">
        <div className="card currency-card">
          <div className="currency-row">
            <label>金额</label>
            <input
              className="input big"
              value={amount}
              inputMode="decimal"
              onChange={(e) => setAmount(e.target.value.replace(/[^\d.]/g, ""))}
            />
          </div>
          <div className="currency-cols">
            <div>
              <label>从</label>
              <select className="input" value={from} onChange={(e) => setFrom(e.target.value)}>
                {codes.map((c) => (
                  <option key={c} value={c}>
                    {c} · {NAMES[c] ?? c}
                  </option>
                ))}
              </select>
            </div>
            <button className="swap-btn" onClick={swap} aria-label="交换">
              ⇄
            </button>
            <div>
              <label>到</label>
              <select className="input" value={to} onChange={(e) => setTo(e.target.value)}>
                {codes.map((c) => (
                  <option key={c} value={c}>
                    {c} · {NAMES[c] ?? c}
                  </option>
                ))}
              </select>
            </div>
          </div>
          <div className="currency-result">
            <div className="muted">
              {valid ? `${fmtAmount(num, from)} ${from}` : "—"} =
            </div>
            <div className="result-number">
              {data && valid ? fmtAmount(result, to) : "—"} <span>{to}</span>
            </div>
            <div className="muted small">
              1 {from} = {data ? rate.toFixed(6) : "—"} {to}
            </div>
          </div>
        </div>
        <div className="card note-card">
          <h3>汇率信息</h3>
          <div className="kv"><span>基准</span><b>USD</b></div>
          <div className="kv"><span>货币数量</span><b>{data ? Object.keys(data.rates).length : "—"}</b></div>
          <div className="kv"><span>更新时间</span><b>{updatedAt ? new Date(updatedAt).toLocaleString("zh-CN") : "—"}</b></div>
          {error && <div className="error-box">无法获取汇率：{error}</div>}
          <p className="muted small" style={{ marginTop: 12 }}>
            数据来自 ExchangeRate-API 免费接口，仅作参考；汇率缓存于本机。
          </p>
        </div>
      </div>
    </div>
  );
}
