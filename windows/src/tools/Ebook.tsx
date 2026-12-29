import { useEffect, useState } from "react";
import { invoke } from "@tauri-apps/api/core";
import { open } from "@tauri-apps/plugin-dialog";

type CmdResult = { status: number; stdout: string; stderr: string };
type Book = { id: string; name: string; authors?: string[]; year?: string; extension?: string; size?: string };
type Profile = { name?: string; email?: string; premium?: boolean; daily_remaining?: number; daily_allowed?: number; quota_known?: boolean };

export default function Ebook() {
  const [profile, setProfile] = useState<Profile | null>(null);
  const [domain, setDomain] = useState("https://z-lib.gd");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [query, setQuery] = useState("");
  const [books, setBooks] = useState<Book[]>([]);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [message, setMessage] = useState("");

  const run = async (args: string[]): Promise<CmdResult> => invoke<CmdResult>("zlib_cmd", { args });

  const refreshProfile = async () => {
    try {
      const r = await run(["profile", "--json"]);
      if (r.status === 0) {
        const p = JSON.parse(r.stdout);
        setProfile(p);
        setError("");
        return true;
      }
      setProfile(null);
      return false;
    } catch {
      setProfile(null);
      return false;
    }
  };

  useEffect(() => {
    refreshProfile();
  }, []);

  const login = async () => {
    if (!email || !password) return;
    setBusy(true);
    setError("");
    setMessage("");
    try {
      const r = await run(["login", "--domain", domain, "--email", email, "--password", password]);
      if (r.status !== 0) {
        setError((r.stderr || r.stdout || "登录失败").trim());
      } else if (await refreshProfile()) {
        setMessage("登录成功");
        setPassword("");
      } else {
        setError("登录命令完成，但没有读取到账户信息");
      }
    } catch (e: any) {
      setError(String(e?.message ?? e));
    } finally {
      setBusy(false);
    }
  };

  const search = async () => {
    if (!query.trim()) return;
    setBusy(true);
    setError("");
    setMessage("");
    setBooks([]);
    try {
      const r = await run(["search", query.trim(), "--json", "--count", "20", "--page", "1"]);
      if (r.status !== 0) {
        setError((r.stderr || r.stdout || "搜索失败").trim());
      } else {
        const data = JSON.parse(r.stdout);
        setBooks(data.books || []);
        if ((data.books || []).length === 0) setMessage("没有找到结果");
      }
    } catch (e: any) {
      setError(String(e?.message ?? e));
    } finally {
      setBusy(false);
    }
  };

  const logout = async () => {
    await run(["logout"]).catch(() => {});
    setProfile(null);
    setBooks([]);
    setMessage("已退出登录");
  };

  const download = async (b: Book) => {
    const dir = await open({ directory: true, multiple: false, title: "选择下载目录" });
    if (typeof dir !== "string") return;
    setBusy(true);
    setError("");
    setMessage("");
    try {
      const r = await run(["download", b.id, "--dir", dir, "--json"]);
      if (r.status !== 0) {
        setError((r.stderr || r.stdout || "下载失败").trim());
      } else {
        let path = dir;
        try {
          const j = JSON.parse(r.stdout);
          path = j.path || j.name || dir;
        } catch {}
        setMessage(`下载完成：${path}`);
        refreshProfile();
      }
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
          <h2>电子书</h2>
          <p>Z-Library 搜索与下载（需登录自己的账号）</p>
        </div>
        {profile && <button className="btn ghost" onClick={logout}>退出登录</button>}
      </div>

      {!profile ? (
        <div className="card form-card" style={{ maxWidth: 560 }}>
          <h3 style={{ fontSize: 15, marginBottom: 10 }}>登录 Z-Library</h3>
          <label>域名</label>
          <input className="input" value={domain} onChange={(e) => setDomain(e.target.value)} />
          <label style={{ marginTop: 12 }}>邮箱</label>
          <input className="input" value={email} onChange={(e) => setEmail(e.target.value)} />
          <label style={{ marginTop: 12 }}>密码</label>
          <input className="input" type="password" value={password} onChange={(e) => setPassword(e.target.value)} />
          <div className="row gap" style={{ marginTop: 16 }}>
            <button className="btn primary" onClick={login} disabled={busy || !email || !password}>{busy ? "登录中…" : "登录"}</button>
            <button className="btn ghost" onClick={refreshProfile}>检查登录状态</button>
          </div>
          <p className="muted small" style={{ marginTop: 12 }}>密码只在登录时传给内置 zlib，不保存在手边；会话由 zlib 保存在本机。如域名不可用可在设置里换一个。</p>
          {error && <div className="error-box">{error}</div>}
          {message && <div className="ok-box">{message}</div>}
        </div>
      ) : (
        <div className="pdf-wrap">
          <div className="card form-card">
            <div className="row gap" style={{ marginBottom: 12 }}>
              <span className="muted small">{profile.name || profile.email} · {profile.premium ? "Premium" : "普通用户"}{profile.quota_known ? ` · 今日剩余 ${profile.daily_remaining}/${profile.daily_allowed}` : ""}</span>
            </div>
            <div className="row gap">
              <input className="input" value={query} placeholder="书名、作者或 ISBN" onChange={(e) => setQuery(e.target.value)} onKeyDown={(e) => e.key === "Enter" && search()} />
              <button className="btn primary" onClick={search} disabled={busy || !query.trim()}>{busy ? "搜索中…" : "搜索"}</button>
            </div>
            {message && <div className="ok-box">{message}</div>}
            {error && <div className="error-box">{error}</div>}
            <ul className="ebook-list">
              {books.map((b) => (
                <li key={b.id}>
                  <div className="ebook-info">
                    <b>{b.name}</b>
                    <span className="muted small">{(b.authors || []).join(", ")}{b.year ? ` · ${b.year}` : ""}{b.extension ? ` · ${b.extension.toUpperCase()}` : ""}{b.size ? ` · ${b.size}` : ""}</span>
                  </div>
                  <button className="btn" onClick={() => download(b)} disabled={busy}>下载…</button>
                </li>
              ))}
            </ul>
          </div>
          <div className="card note-card">
            <h3>说明</h3>
            <p className="muted">搜索和下载都需要登录自己的 Z-Library 账号；匿名只能看登录页。</p>
            <p className="muted">下载会消耗账号额度；文件保存到你选择的目录。</p>
            <p className="muted">内容仅供个人学习，请遵守版权规定。</p>
          </div>
        </div>
      )}
    </div>
  );
}
