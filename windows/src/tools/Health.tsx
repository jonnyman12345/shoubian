import { useEffect, useMemo, useRef, useState } from "react";
import { marked } from "marked";
import { invoke } from "@tauri-apps/api/core";

type Msg = { role: "user" | "assistant"; content: string };

const DEFAULT_BASE = "http://166.88.99.160:3065/v1";
const DEFAULT_MODEL = "Yixue01";

export default function Health() {
  const [baseUrl, setBaseUrl] = useState(DEFAULT_BASE);
  const [model, setModel] = useState(DEFAULT_MODEL);
  const [apiKey, setApiKey] = useState("");
  const [showConfig, setShowConfig] = useState(false);
  const [messages, setMessages] = useState<Msg[]>([]);
  const [input, setInput] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const endRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    const saved = localStorage.getItem("shoubian.health.config");
    if (saved) {
      try {
        const c = JSON.parse(saved);
        if (c.baseUrl) setBaseUrl(c.baseUrl);
        if (c.model) setModel(c.model);
        if (c.apiKey) setApiKey(c.apiKey);
      } catch {}
    }
  }, []);

  const saveConfig = () => {
    localStorage.setItem("shoubian.health.config", JSON.stringify({ baseUrl, model, apiKey }));
    setShowConfig(false);
  };

  useEffect(() => {
    endRef.current?.scrollIntoView({ behavior: "smooth" });
  }, [messages, busy]);

  const send = async (text?: string) => {
    const content = (text ?? input).trim();
    if (!content || busy) return;
    setError("");
    const next: Msg[] = [...messages, { role: "user", content }];
    setMessages(next);
    setInput("");
    setBusy(true);
    try {
      const reply = await invoke<string>("chat_completion", {
        baseUrl,
        model,
        apiKey,
        messages: next.map((m) => ({ role: m.role, content: m.content })),
      });
      setMessages((prev) => [...prev, { role: "assistant", content: reply }]);
    } catch (e: any) {
      setError(String(e?.message ?? e));
    } finally {
      setBusy(false);
    }
  };

  const rendered = useMemo(() => {
    return messages.map((m) => {
      if (m.role === "user") return null;
      try {
        return marked.parse(m.content, { async: false }) as string;
      } catch {
        return m.content;
      }
    });
  }, [messages]);

  return (
    <div className="tool-page">
      <div className="tool-head">
        <div>
          <h2>健康小助手</h2>
          <p>医学问答与体检报告解读（内容仅供参考，不能替代医生诊断）</p>
        </div>
        <div className="row gap">
          <button className="btn ghost" onClick={() => setShowConfig((v) => !v)}>接口设置</button>
          <button className="btn ghost" onClick={() => { setMessages([]); setError(""); }}>清空对话</button>
        </div>
      </div>

      {showConfig && (
        <div className="card form-card" style={{ marginBottom: 16 }}>
          <div className="form-grid">
            <div>
              <label>接口地址</label>
              <input className="input" value={baseUrl} onChange={(e) => setBaseUrl(e.target.value)} placeholder="https://.../v1" />
            </div>
            <div>
              <label>模型</label>
              <input className="input" value={model} onChange={(e) => setModel(e.target.value)} />
            </div>
            <div>
              <label>API Key（仅保存本机）</label>
              <input className="input" type="password" value={apiKey} onChange={(e) => setApiKey(e.target.value)} />
            </div>
          </div>
          <div className="row gap" style={{ marginTop: 12 }}>
            <button className="btn primary" onClick={saveConfig}>保存设置</button>
            <span className="muted small">接口兼容 OpenAI 的 /chat/completions 格式</span>
          </div>
        </div>
      )}

      <div className="health-wrap">
        <div className="card health-chat">
          <div className="health-messages">
            {messages.length === 0 && (
              <div className="health-empty">
                <div className="health-empty-title">可以这样问</div>
                <div className="chips">
                  {["体检报告里胆固醇偏高要注意什么？", "最近总是失眠，有哪些可能原因？", "血压 145/95 需要马上吃药吗？"].map((q) => (
                    <button key={q} className="chip" onClick={() => send(q)}>{q}</button>
                  ))}
                </div>
                <p className="muted small">上传体检报告图片的功能将在后续版本加入（需要多模态接口）。</p>
              </div>
            )}
            {messages.map((m, i) => (
              <div key={i} className={"health-msg " + (m.role === "user" ? "user" : "assistant")}>
                {m.role === "user" ? (
                  <div className="bubble user-bubble">{m.content}</div>
                ) : (
                  <div className="bubble assistant-bubble md-preview" dangerouslySetInnerHTML={{ __html: rendered[i] ?? m.content }} />
                )}
              </div>
            ))}
            {busy && <div className="muted" style={{ padding: "6px 4px" }}>正在思考…（医学模型可能需要 10–40 秒）</div>}
            <div ref={endRef} />
          </div>
          {error && <div className="error-box">{error}</div>}
          <div className="health-input-row">
            <textarea
              className="input health-input"
              rows={2}
              value={input}
              placeholder="描述症状或健康问题，Enter 发送，Shift+Enter 换行"
              onChange={(e) => setInput(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === "Enter" && !e.shiftKey) {
                  e.preventDefault();
                  send();
                }
              }}
            />
            <button className="btn primary" onClick={() => send()} disabled={busy || !input.trim()}>
              {busy ? "…" : "发送"}
            </button>
          </div>
        </div>
        <div className="card note-card">
          <h3>使用说明</h3>
          <p className="muted">先在右上角「接口设置」里填写医学大模型接口地址、模型和 API Key。</p>
          <p className="muted">回答由大模型生成，仅供参考，不能替代医生的诊断与处方。</p>
          <p className="muted">对话和 Key 只保存在本机；请求直接发给你配置的接口。</p>
        </div>
      </div>
    </div>
  );
}
