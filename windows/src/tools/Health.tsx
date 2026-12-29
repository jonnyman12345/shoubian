import { useEffect, useMemo, useRef, useState } from "react";
import { marked } from "marked";
import { invoke } from "@tauri-apps/api/core";
import { listen, type UnlistenFn } from "@tauri-apps/api/event";

type Msg = { role: "user" | "assistant"; content: string; images?: string[] };
type Attachment = { id: string; dataUrl: string };

const DEFAULT_BASE = "http://166.88.99.160:3065/v1";
const DEFAULT_MODEL = "Yixue01";
const MAX_IMAGES = 4;

async function fileToDataUrl(file: File, maxEdge = 1400): Promise<string> {
  const bitmap = await createImageBitmap(file);
  const scale = Math.min(1, maxEdge / Math.max(bitmap.width, bitmap.height));
  const w = Math.max(1, Math.round(bitmap.width * scale));
  const h = Math.max(1, Math.round(bitmap.height * scale));
  const canvas = document.createElement("canvas");
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext("2d")!;
  ctx.fillStyle = "#fff";
  ctx.fillRect(0, 0, w, h);
  ctx.drawImage(bitmap, 0, 0, w, h);
  bitmap.close?.();
  return canvas.toDataURL("image/jpeg", 0.86);
}

export default function Health() {
  const [baseUrl, setBaseUrl] = useState(DEFAULT_BASE);
  const [model, setModel] = useState(DEFAULT_MODEL);
  const [apiKey, setApiKey] = useState("");
  const [showConfig, setShowConfig] = useState(false);
  const [messages, setMessages] = useState<Msg[]>([]);
  const [input, setInput] = useState("");
  const [attachments, setAttachments] = useState<Attachment[]>([]);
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

  const addFiles = async (list: FileList | null) => {
    if (!list || list.length === 0) return;
    setError("");
    const remain = MAX_IMAGES - attachments.length;
    if (remain <= 0) {
      setError(`一次最多发送 ${MAX_IMAGES} 张图片`);
      return;
    }
    const picked = Array.from(list).slice(0, remain);
    const next: Attachment[] = [];
    for (const file of picked) {
      try {
        const dataUrl = await fileToDataUrl(file);
        next.push({ id: `${file.name}-${file.size}-${Math.random().toString(36).slice(2)}`, dataUrl });
      } catch (e: any) {
        setError(`图片读取失败：${file.name}（${e?.message ?? e}）`);
      }
    }
    if (next.length) setAttachments((prev) => [...prev, ...next].slice(0, MAX_IMAGES));
  };

  const send = async (text?: string) => {
    const content = (text ?? input).trim();
    if ((!content && attachments.length === 0) || busy) return;
    setError("");
    const imgs = attachments.map((a) => a.dataUrl);
    const next: Msg[] = [...messages, { role: "user", content: content || "请帮我分析这些图片中的医学信息。", images: imgs }];
    const requestId = crypto.randomUUID();
    setMessages([...next, { role: "assistant", content: "" }]);
    setInput("");
    setAttachments([]);
    setBusy(true);
    let unlisteners: UnlistenFn[] = [];
    const cleanup = () => {
      unlisteners.forEach((fn) => fn());
      unlisteners = [];
    };
    try {
      const apiMessages = next.map((m) => {
        if (m.role === "user" && m.images && m.images.length > 0) {
          return {
            role: m.role,
            content: [
              { type: "text", text: m.content },
              ...m.images.map((url) => ({ type: "image_url", image_url: { url } })),
            ],
          };
        }
        return { role: m.role, content: m.content };
      });
      unlisteners.push(
        await listen<{ id: string; delta: string }>("health-stream", (event) => {
          if (event.payload.id !== requestId) return;
          setMessages((prev) => {
            const arr = [...prev];
            const last = arr[arr.length - 1];
            if (last && last.role === "assistant") {
              arr[arr.length - 1] = { ...last, content: last.content + event.payload.delta };
            }
            return arr;
          });
        })
      );
      unlisteners.push(
        await listen<{ id: string }>("health-done", (event) => {
          if (event.payload.id !== requestId) return;
          setBusy(false);
          cleanup();
        })
      );
      await invoke("chat_completion_stream", {
        baseUrl,
        model,
        apiKey,
        messages: apiMessages,
        requestId,
      });
    } catch (e: any) {
      setError(String(e?.message ?? e));
      setMessages((prev) => {
        const arr = [...prev];
        const last = arr[arr.length - 1];
        if (last && last.role === "assistant" && last.content === "") arr.pop();
        return arr;
      });
    } finally {
      setBusy(false);
      cleanup();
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
          <button className="btn ghost" onClick={() => { setMessages([]); setAttachments([]); setError(""); }}>清空对话</button>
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
            <span className="muted small">接口兼容 OpenAI 的 /chat/completions；图片需要模型支持视觉（多模态）</span>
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
                <p className="muted small">点下方「图片」上传体检报告、化验单或截图，可一次发多张（最多 4 张）。</p>
              </div>
            )}
            {messages.map((m, i) => (
              <div key={i} className={"health-msg " + (m.role === "user" ? "user" : "assistant")}>
                {m.role === "user" ? (
                  <div className="bubble user-bubble">
                    {m.images && m.images.length > 0 && (
                      <div className="health-msg-images">
                        {m.images.map((url, idx) => (
                          <img key={idx} src={url} alt="上传图片" />
                        ))}
                      </div>
                    )}
                    {m.content}
                  </div>
                ) : (
                  <div className="bubble assistant-bubble md-preview" dangerouslySetInnerHTML={{ __html: rendered[i] ?? m.content }} />
                )}
              </div>
            ))}
            {busy && <div className="muted" style={{ padding: "6px 4px" }}>正在思考…（医学模型可能需要 10–40 秒）</div>}
            <div ref={endRef} />
          </div>
          {error && <div className="error-box">{error}</div>}
          {attachments.length > 0 && (
            <div className="health-attach-preview">
              {attachments.map((a) => (
                <div key={a.id} className="attach-thumb">
                  <img src={a.dataUrl} alt="待发送图片" />
                  <button
                    className="attach-remove"
                    onClick={() => setAttachments((prev) => prev.filter((x) => x.id !== a.id))}
                    aria-label="移除"
                  >
                    ×
                  </button>
                </div>
              ))}
              <span className="muted small">已选 {attachments.length} 张</span>
            </div>
          )}
          <div className="health-attach-row">
            <label className="btn attach-btn">
              图片
              <input type="file" accept="image/*" multiple style={{ display: "none" }} onChange={(e) => { addFiles(e.target.files); e.target.value = ""; }} />
            </label>
            <label className="btn attach-btn">
              拍照
              <input type="file" accept="image/*" capture="environment" style={{ display: "none" }} onChange={(e) => { addFiles(e.target.files); e.target.value = ""; }} />
            </label>
          </div>
          <div className="health-input-row">
            <textarea
              className="input health-input"
              rows={2}
              value={input}
              placeholder="描述症状或健康问题；可附上检查报告图片"
              onChange={(e) => setInput(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === "Enter" && !e.shiftKey) {
                  e.preventDefault();
                  send();
                }
              }}
            />
            <button className="btn primary" onClick={() => send()} disabled={busy || (!input.trim() && attachments.length === 0)}>
              {busy ? "…" : "发送"}
            </button>
          </div>
        </div>
        <div className="card note-card">
          <h3>使用说明</h3>
          <p className="muted">先在右上角「接口设置」里填写医学大模型接口地址、模型和 API Key。</p>
          <p className="muted">支持上传检查报告、化验单、病历的照片或截图（最多 4 张，自动压缩到最长边 1400px）。</p>
          <p className="muted">图片会随问题一起发送给你配置的接口，模型需要支持视觉（多模态）；音频/视频暂不支持。</p>
          <p className="muted">回答由大模型生成，仅供参考，不能替代医生的诊断与处方。对话和 Key 只保存在本机。</p>
        </div>
      </div>
    </div>
  );
}
