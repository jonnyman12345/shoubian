import { useEffect, useMemo, useRef, useState } from "react";
import { marked } from "marked";
import { invoke } from "@tauri-apps/api/core";
import { listen, type UnlistenFn } from "@tauri-apps/api/event";
import {
  MAX_IMAGES,
  MAX_TEXT_FILES,
  buildUserContent,
  extractAttachment,
  type Attachment,
} from "../lib/healthFiles";

type Msg = {
  role: "user" | "assistant";
  content: string;
  /** 气泡里显示的文字（不含文件正文） */
  display?: string;
  images?: string[];
  files?: string[];
};

const DEFAULT_BASE = "http://166.88.99.160:3065/v1";
const DEFAULT_MODEL = "Yixue01";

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
  const [probeMsg, setProbeMsg] = useState("");
  const [probing, setProbing] = useState(false);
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
    let imgs = attachments.filter((a) => a.kind === "image").length;
    let texts = attachments.filter((a) => a.kind === "text").length;
    const next: Attachment[] = [];
    for (const file of Array.from(list)) {
      try {
        const parts = await extractAttachment(file);
        for (const part of parts) {
          if (part.kind === "image") {
            if (imgs >= MAX_IMAGES) {
              setError(`一次最多发送 ${MAX_IMAGES} 张图片`);
              continue;
            }
            imgs += 1;
          } else {
            if (texts >= MAX_TEXT_FILES) {
              setError(`一次最多发送 ${MAX_TEXT_FILES} 个文档`);
              continue;
            }
            texts += 1;
          }
          next.push(part);
        }
      } catch (e: any) {
        setError(`${file.name}：${e?.message ?? e}`);
      }
    }
    if (next.length) setAttachments((prev) => [...prev, ...next]);
  };

  const probe = async () => {
    setProbing(true);
    setProbeMsg("");
    try {
      const msg = await invoke<string>("http_probe", { baseUrl, apiKey });
      setProbeMsg(msg);
    } catch (e: any) {
      setProbeMsg(String(e?.message ?? e));
    } finally {
      setProbing(false);
    }
  };

  const send = async (text?: string) => {
    const content = (text ?? input).trim();
    if ((!content && attachments.length === 0) || busy) return;
    setError("");
    const imgs = attachments.filter((a) => a.kind === "image" && a.dataUrl).map((a) => a.dataUrl!);
    const textFiles = attachments.filter((a) => a.kind === "text");
    const prompt =
      content ||
      (textFiles.length
        ? "请帮我分析这个文件中的医学信息。"
        : "请帮我分析这些图片中的医学信息。");
    const next: Msg[] = [
      ...messages,
      {
        role: "user",
        content: buildUserContent(prompt, attachments),
        display: prompt,
        images: imgs,
        files: textFiles.map((a) => a.name),
      },
    ];
    setMessages([...next, { role: "assistant", content: "" }]);
    setInput("");
    setAttachments([]);
    setBusy(true);
    let unlisteners: UnlistenFn[] = [];
    let receivedDelta = false;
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

      const requestOnce = async (rid: string) => {
        receivedDelta = false;
        unlisteners.push(
          await listen<{ id: string; delta: string }>("health-stream", (event) => {
            if (event.payload.id !== rid) return;
            receivedDelta = true;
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
            if (event.payload.id !== rid) return;
            cleanup();
          })
        );
        await invoke("chat_completion_stream", {
          baseUrl,
          model,
          apiKey,
          messages: apiMessages,
          requestId: rid,
        });
      };

      let failure: any = null;
      for (let attempt = 0; attempt < 2; attempt++) {
        try {
          await requestOnce(crypto.randomUUID());
          failure = null;
          break;
        } catch (e: any) {
          failure = e;
          cleanup();
          if (attempt === 0 && !receivedDelta) {
            setError("连接中断，正在自动重试…");
            setMessages((prev) => {
              const arr = [...prev];
              const last = arr[arr.length - 1];
              if (last && last.role === "assistant") arr[arr.length - 1] = { ...last, content: "" };
              return arr;
            });
            continue;
          }
          break;
        }
      }
      if (failure) throw failure;
      setError("");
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
            <button className="btn" onClick={probe} disabled={probing}>{probing ? "测试中…" : "测试连接"}</button>
            <span className="muted small">接口兼容 OpenAI 的 /chat/completions；图片需要模型支持视觉（多模态）</span>
          </div>
          {probeMsg && (
            <div className={probeMsg.startsWith("连接成功") ? "ok-box" : "error-box"} style={{ marginTop: 10 }}>
              {probeMsg}
            </div>
          )}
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
                <p className="muted small">点下方「图片」或「文件」上传体检报告、化验单、病历（图片最多 4 张，文档最多 3 个：PDF / Word .docx / TXT）。</p>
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
                    {m.files && m.files.length > 0 && (
                      <div className="health-msg-files">
                        {m.files.map((name, idx) => (
                          <span key={idx} className="msg-file-chip">📄 {name}</span>
                        ))}
                      </div>
                    )}
                    {m.display ?? m.content}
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
              {attachments.map((a) =>
                a.kind === "image" ? (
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
                ) : (
                  <div key={a.id} className="attach-file">
                    <span className="attach-file-name">📄 {a.name}</span>
                    <span className="muted small">{a.text?.length ?? 0} 字</span>
                    <button
                      className="attach-remove attach-remove-file"
                      onClick={() => setAttachments((prev) => prev.filter((x) => x.id !== a.id))}
                      aria-label="移除"
                    >
                      ×
                    </button>
                  </div>
                )
              )}
              <span className="muted small">
                已选 {attachments.filter((a) => a.kind === "image").length} 张图片
                {attachments.some((a) => a.kind === "text") &&
                  `、${attachments.filter((a) => a.kind === "text").length} 个文档`}
              </span>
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
            <label className="btn attach-btn">
              文件
              <input type="file" accept="*/*" multiple style={{ display: "none" }} onChange={(e) => { addFiles(e.target.files); e.target.value = ""; }} />
            </label>
          </div>
          <div className="health-input-row">
            <textarea
              className="input health-input"
              rows={2}
              value={input}
              placeholder="描述症状或健康问题；可附上报告图片或文件"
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
          <p className="muted">支持上传检查报告、化验单、病历的图片/截图（最多 4 张，自动压缩到最长边 1400px），也可上传文件：PDF（文字型提取文字，扫描件按页转图）、Word .docx、TXT/MD/CSV。</p>
          <p className="muted">图片会随问题一起发送给你配置的接口，模型需要支持视觉（多模态）；音频/视频暂不支持。</p>
          <p className="muted">回答由大模型生成，仅供参考，不能替代医生的诊断与处方。对话和 Key 只保存在本机。</p>
        </div>
      </div>
    </div>
  );
}
