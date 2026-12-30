mod wifi;
use serde::{Deserialize, Serialize};
use tauri::Manager;
use tauri::Emitter;
use futures_util::StreamExt;
use std::collections::{HashMap, HashSet};
use std::fs::File;
use std::io;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::Duration;

#[derive(Serialize)]
struct RatesResponse {
    base: String,
    updated: String,
    rates: HashMap<String, f64>,
}

#[tauri::command]
async fn fetch_rates() -> Result<RatesResponse, String> {
    let resp = reqwest::get("https://open.er-api.com/v6/latest/USD")
        .await
        .map_err(|e| format!("网络请求失败：{e}"))?;
    if !resp.status().is_success() {
        return Err(format!("汇率服务返回 HTTP {}", resp.status()));
    }
    let v: serde_json::Value = resp.json().await.map_err(|e| format!("解析汇率失败：{e}"))?;
    let rates = v
        .get("rates")
        .and_then(|r| r.as_object())
        .ok_or_else(|| "汇率数据格式错误".to_string())?;
    let mut out = HashMap::new();
    for (k, val) in rates {
        if let Some(n) = val.as_f64() {
            out.insert(k.clone(), n);
        }
    }
    if out.is_empty() {
        return Err("没有拿到汇率数据".to_string());
    }
    let updated = v
        .get("time_last_update_utc")
        .and_then(|x| x.as_str())
        .unwrap_or("")
        .to_string();
    Ok(RatesResponse {
        base: "USD".to_string(),
        updated,
        rates: out,
    })
}

#[tauri::command]
fn write_file(path: String, contents: Vec<u8>) -> Result<String, String> {
    let p = PathBuf::from(&path);
    if let Some(parent) = p.parent() {
        std::fs::create_dir_all(parent).map_err(|e| format!("创建目录失败：{e}"))?;
    }
    std::fs::write(&p, &contents).map_err(|e| format!("写入失败：{e}"))?;
    Ok(path)
}

#[derive(Serialize)]
struct DirItem {
    name: String,
    is_dir: bool,
    size: u64,
}

#[tauri::command]
fn list_dir(path: String) -> Result<Vec<DirItem>, String> {
    let mut items = Vec::new();
    for entry in std::fs::read_dir(&path).map_err(|e| format!("读取目录失败：{e}"))? {
        let entry = entry.map_err(|e| e.to_string())?;
        let meta = entry.metadata().map_err(|e| e.to_string())?;
        items.push(DirItem {
            name: entry.file_name().to_string_lossy().to_string(),
            is_dir: meta.is_dir(),
            size: meta.len(),
        });
    }
    items.sort_by(|a, b| a.name.to_lowercase().cmp(&b.name.to_lowercase()));
    Ok(items)
}

#[tauri::command]
fn rename_batch(
    folder: String,
    find: String,
    replace_with: String,
    prefix: String,
) -> Result<Vec<String>, String> {
    let dir = Path::new(&folder);
    let mut renamed = Vec::new();
    let mut entries: Vec<(String, PathBuf)> = Vec::new();
    for entry in std::fs::read_dir(dir).map_err(|e| format!("读取目录失败：{e}"))? {
        let entry = entry.map_err(|e| e.to_string())?;
        let meta = entry.metadata().map_err(|e| e.to_string())?;
        if meta.is_dir() {
            continue;
        }
        let name = entry.file_name().to_string_lossy().to_string();
        entries.push((name, entry.path()));
    }
    entries.sort_by(|a, b| a.0.cmp(&b.0));

    // 先计算全部目标名，检查目标是否已存在（避免改到一半冲突）。
    let mut plans: Vec<(PathBuf, PathBuf)> = Vec::new();
    for (name, path) in &entries {
        let p = Path::new(name);
        let ext = p
            .extension()
            .map(|x| x.to_string_lossy().to_string())
            .unwrap_or_default();
        let stem = p
            .file_stem()
            .map(|x| x.to_string_lossy().to_string())
            .unwrap_or_else(|| name.clone());
        let mut new_stem = stem.clone();
        if !find.is_empty() {
            new_stem = new_stem.replace(&find, &replace_with);
        }
        let new_stem = format!("{prefix}{new_stem}");
        let new_name = if ext.is_empty() {
            new_stem
        } else {
            format!("{new_stem}.{ext}")
        };
        if new_name == *name {
            continue;
        }
        let target = dir.join(&new_name);
        if target.exists() {
            return Err(format!("目标已存在：{new_name}"));
        }
        plans.push((path.clone(), target));
    }
    for (from, to) in plans {
        std::fs::rename(&from, &to).map_err(|e| format!("重命名失败：{e}"))?;
        if let Some(name) = to.file_name() {
            renamed.push(name.to_string_lossy().to_string());
        }
    }
    Ok(renamed)
}

#[tauri::command]
fn read_text_file(path: String) -> Result<String, String> {
    let bytes = std::fs::read(&path).map_err(|e| format!("读取文件失败：{e}"))?;
    match String::from_utf8(bytes) {
        Ok(s) => Ok(s),
        Err(e) => Ok(String::from_utf8_lossy(e.as_bytes()).to_string()),
    }
}

#[tauri::command]
fn read_file_bytes(path: String) -> Result<tauri::ipc::Response, String> {
    let bytes = std::fs::read(&path).map_err(|e| format!("读取文件失败：{e}"))?;
    Ok(tauri::ipc::Response::new(bytes))
}

#[tauri::command]
fn zip_create(paths: Vec<String>, out: String) -> Result<usize, String> {
    let file = File::create(&out).map_err(|e| format!("创建压缩包失败：{e}"))?;
    let mut zw = zip::ZipWriter::new(file);
    let opts = zip::write::SimpleFileOptions::default()
        .compression_method(zip::CompressionMethod::Deflated);
    let mut used = HashSet::new();
    let mut count = 0usize;
    for p in paths {
        let path = PathBuf::from(&p);
        if !path.is_file() {
            continue;
        }
        let base = path
            .file_name()
            .map(|x| x.to_string_lossy().to_string())
            .unwrap_or_else(|| "file".to_string());
        let mut name = base.clone();
        let mut n = 1;
        while !used.insert(name.clone()) {
            n += 1;
            let stem = Path::new(&base)
                .file_stem()
                .map(|x| x.to_string_lossy().to_string())
                .unwrap_or_else(|| base.clone());
            let ext = Path::new(&base)
                .extension()
                .map(|x| format!(".{}", x.to_string_lossy()))
                .unwrap_or_default();
            name = format!("{stem} ({n}){ext}");
        }
        zw.start_file(&name, opts)
            .map_err(|e| format!("写入压缩包失败：{e}"))?;
        let mut f = File::open(&path).map_err(|e| format!("打开文件失败：{e}"))?;
        io::copy(&mut f, &mut zw).map_err(|e| format!("压缩失败：{e}"))?;
        count += 1;
    }
    zw.finish().map_err(|e| format!("完成压缩包失败：{e}"))?;
    Ok(count)
}

#[tauri::command]
fn unzip_to(archive: String, dest: String) -> Result<usize, String> {
    let file = File::open(&archive).map_err(|e| format!("打开压缩包失败：{e}"))?;
    let mut za = zip::ZipArchive::new(file).map_err(|e| format!("不是有效的 zip 文件：{e}"))?;
    let dest_path = PathBuf::from(&dest);
    std::fs::create_dir_all(&dest_path).map_err(|e| format!("创建目录失败：{e}"))?;
    let mut count = 0usize;
    for i in 0..za.len() {
        let mut f = za.by_index(i).map_err(|e| format!("读取压缩包失败：{e}"))?;
        let Some(rel) = f.enclosed_name().map(|p| p.to_path_buf()) else {
            continue;
        };
        let out = dest_path.join(rel);
        if f.is_dir() {
            std::fs::create_dir_all(&out).map_err(|e| format!("创建目录失败：{e}"))?;
            continue;
        }
        if let Some(parent) = out.parent() {
            std::fs::create_dir_all(parent).map_err(|e| format!("创建目录失败：{e}"))?;
        }
        let mut o = File::create(&out).map_err(|e| format!("解压写入失败：{e}"))?;
        io::copy(&mut f, &mut o).map_err(|e| format!("解压失败：{e}"))?;
        count += 1;
    }
    Ok(count)
}

#[derive(Deserialize, Serialize, Clone)]
struct ChatMessage {
    role: String,
    content: serde_json::Value,
}

#[tauri::command]
async fn chat_completion(
    base_url: String,
    model: String,
    api_key: String,
    messages: Vec<ChatMessage>,
) -> Result<String, String> {
    let base = base_url.trim().trim_end_matches('/');
    if base.is_empty() {
        return Err("请先填写接口地址".to_string());
    }
    let model = if model.trim().is_empty() { "Yixue01".to_string() } else { model.trim().to_string() };
    let url = format!("{base}/chat/completions");
    let client = reqwest::Client::builder()
        .timeout(Duration::from_secs(200))
        .build()
        .map_err(|e| format!("初始化请求失败：{e}"))?;
    let mut req = client.post(&url).json(&serde_json::json!({
        "model": model,
        "messages": messages,
        "stream": false,
        "max_tokens": 2200,
        "temperature": 0.25,
    }));
    if !api_key.trim().is_empty() {
        req = req.bearer_auth(api_key.trim());
    }
    let resp = req.send().await.map_err(|e| format!("请求失败：{e}"))?;
    let status = resp.status();
    let text = resp.text().await.map_err(|e| format!("读取响应失败：{e}"))?;
    if !status.is_success() {
        return Err(format!("接口返回 HTTP {}：{}", status.as_u16(), text.chars().take(300).collect::<String>()));
    }
    let v: serde_json::Value = serde_json::from_str(&text).map_err(|e| format!("解析响应失败：{e}"))?;
    let content = v["choices"][0]["message"]["content"]
        .as_str()
        .ok_or_else(|| "响应里没有 choices[0].message.content".to_string())?;
    Ok(content.to_string())
}

#[derive(Serialize, Clone)]
struct HealthStreamPayload {
    id: String,
    delta: String,
}

fn describe_reqwest_error(e: &reqwest::Error) -> String {
    use std::error::Error;
    let mut out = e.to_string();
    let mut src: Option<&(dyn Error + 'static)> = e.source();
    while let Some(s) = src {
        let msg = s.to_string();
        if !out.contains(&msg) {
            out.push_str(" → ");
            out.push_str(&msg);
        }
        src = s.source();
    }
    if e.is_timeout() {
        out.push_str("（超时）");
    } else if e.is_connect() {
        out.push_str("（连接失败）");
    }
    out
}

#[tauri::command]
async fn http_probe(base_url: String, api_key: String) -> Result<String, String> {
    let base = base_url.trim().trim_end_matches('/');
    if base.is_empty() {
        return Err("请先填写接口地址".to_string());
    }
    let url = format!("{base}/models");
    let client = reqwest::Client::builder()
        .connect_timeout(Duration::from_secs(20))
        .timeout(Duration::from_secs(35))
        .build()
        .map_err(|e| describe_reqwest_error(&e))?;
    let mut req = client.get(&url);
    if !api_key.trim().is_empty() {
        req = req.bearer_auth(api_key.trim());
    }
    match req.send().await {
        Ok(resp) => {
            let status = resp.status();
            let text = resp.text().await.unwrap_or_default();
            let snippet: String = text.chars().take(300).collect();
            if status.is_success() {
                Ok(format!("连接成功（HTTP {}）：{}", status.as_u16(), snippet))
            } else {
                Err(format!("接口返回 HTTP {}：{}", status.as_u16(), snippet))
            }
        }
        Err(e) => Err(describe_reqwest_error(&e)),
    }
}

#[tauri::command]
async fn chat_completion_stream(
    app: tauri::AppHandle,
    base_url: String,
    model: String,
    api_key: String,
    messages: Vec<ChatMessage>,
    request_id: String,
) -> Result<(), String> {
    let base = base_url.trim().trim_end_matches('/');
    if base.is_empty() {
        return Err("请先填写接口地址".to_string());
    }
    let model = if model.trim().is_empty() { "Yixue01".to_string() } else { model.trim().to_string() };
    let url = format!("{base}/chat/completions");
    let client = reqwest::Client::builder()
        .connect_timeout(Duration::from_secs(40))
        .read_timeout(Duration::from_secs(300))
        .build()
        .map_err(|e| format!("初始化请求失败：{}", describe_reqwest_error(&e)))?;
    let mut req = client.post(&url).json(&serde_json::json!({
        "model": model,
        "messages": messages,
        "stream": true,
        "max_tokens": 2200,
        "temperature": 0.25,
    }));
    if !api_key.trim().is_empty() {
        req = req.bearer_auth(api_key.trim());
    }
    let resp = req.send().await.map_err(|e| format!("请求失败：{}", describe_reqwest_error(&e)))?;
    let status = resp.status();
    if !status.is_success() {
        let text = resp.text().await.unwrap_or_default();
        return Err(format!("接口返回 HTTP {}：{}", status.as_u16(), text.chars().take(300).collect::<String>()));
    }
    let mut stream = resp.bytes_stream();
    let mut buf = String::new();
    let mut sent_any = false;
    while let Some(chunk) = stream.next().await {
        let bytes = chunk.map_err(|e| format!("读取流失败：{}", describe_reqwest_error(&e)))?;
        buf.push_str(&String::from_utf8_lossy(&bytes));
        while let Some(pos) = buf.find('\n') {
            let line = buf[..pos].trim().to_string();
            buf = buf[pos + 1..].to_string();
            let Some(data) = line.strip_prefix("data:") else { continue };
            let data = data.trim();
            if data.is_empty() || data == "[DONE]" {
                continue;
            }
            if let Ok(v) = serde_json::from_str::<serde_json::Value>(data) {
                if let Some(delta) = v["choices"][0]["delta"]["content"].as_str() {
                    if !delta.is_empty() {
                        sent_any = true;
                        let _ = app.emit("health-stream", HealthStreamPayload { id: request_id.clone(), delta: delta.to_string() });
                    }
                }
            }
        }
    }
    if !sent_any {
        let err = if buf.trim().is_empty() { "接口没有返回内容".to_string() } else { buf.trim().chars().take(300).collect::<String>() };
        return Err(err);
    }
    let _ = app.emit("health-done", serde_json::json!({ "id": request_id }));
    Ok(())
}

#[derive(Serialize)]
struct ParcelEvent {
    time: String,
    context: String,
    location: String,
}

#[derive(Serialize)]
struct ParcelResult {
    carrier: String,
    carrier_name: String,
    number: String,
    state: String,
    status: String,
    events: Vec<ParcelEvent>,
}

fn parcel_state(code: &str) -> String {
    match code {
        "0" => "运输中",
        "1" => "已揽收",
        "2" => "疑难件",
        "3" => "已签收",
        "4" => "退签",
        "5" => "派件中",
        "6" => "退回",
        "7" => "转投",
        "14" => "拒签",
        _ => "未知",
    }
    .to_string()
}

#[tauri::command]
async fn parcel_query(number: String) -> Result<ParcelResult, String> {
    let number = number.trim().to_string();
    if number.is_empty() {
        return Err("请输入快递单号".to_string());
    }
    let client = reqwest::Client::builder()
        .user_agent("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36")
        .cookie_store(true)
        .timeout(Duration::from_secs(15))
        .build()
        .map_err(|e| format!("初始化请求失败：{e}"))?;
    let _ = client.get("https://www.kuaidi100.com/").send().await;
    let auto_url = format!(
        "https://www.kuaidi100.com/autonumber/autoComNum?resultv2=1&text={}",
        number
    );
    let auto: serde_json::Value = client
        .get(&auto_url)
        .header("Referer", "https://www.kuaidi100.com/")
        .send()
        .await
        .map_err(|e| format!("查询承运商失败：{e}"))?
        .json()
        .await
        .map_err(|e| format!("解析承运商失败：{e}"))?;
    let first = auto["auto"][0].clone();
    let carrier = first["comCode"].as_str().unwrap_or("").to_string();
    let carrier_name = first["name"].as_str().unwrap_or("").to_string();
    if carrier.is_empty() {
        return Err("识别不出快递公司，请检查单号".to_string());
    }
    let temp = format!("{}.{}", std::process::id(), number.len());
    let q: serde_json::Value = client
        .get("https://www.kuaidi100.com/query")
        .query(&[("type", carrier.as_str()), ("postid", number.as_str()), ("temp", temp.as_str())])
        .header("Referer", "https://www.kuaidi100.com/")
        .send()
        .await
        .map_err(|e| format!("查询物流失败：{e}"))?
        .json()
        .await
        .map_err(|e| format!("解析物流失败：{e}"))?;
    let msg = q["message"].as_str().unwrap_or("");
    if msg != "ok" {
        let detail = q["returnCode"]
            .as_str()
            .map(|s| s.to_string())
            .unwrap_or_else(|| q["returnCode"].as_i64().map(|n| n.to_string()).unwrap_or_default());
        return Err(format!("物流接口返回：{} {}", msg, detail).trim().to_string());
    }
    let data = q["data"].as_array().cloned().unwrap_or_default();
    if data.is_empty() || data.iter().any(|x| x["context"].as_str().unwrap_or("").contains("查无结果")) {
        return Err("没有查到物流信息（可能单号有误，或还没揽收）".to_string());
    }
    let events: Vec<ParcelEvent> = data
        .iter()
        .map(|x| ParcelEvent {
            time: x["ftime"].as_str().or(x["time"].as_str()).unwrap_or("").to_string(),
            context: x["context"].as_str().unwrap_or("").to_string(),
            location: x["location"].as_str().unwrap_or("").to_string(),
        })
        .collect();
    let state_code = q["state"].as_str().unwrap_or("");
    Ok(ParcelResult {
        carrier,
        carrier_name,
        number,
        state: parcel_state(state_code),
        status: q["status"].as_str().unwrap_or("").to_string(),
        events,
    })
}

fn find_ytdlp(app: &tauri::AppHandle) -> Option<PathBuf> {
    if let Ok(p) = std::env::var("SHOUBIAN_YTDLP") {
        let pb = PathBuf::from(p);
        if pb.is_file() {
            return Some(pb);
        }
    }
    if let Ok(res) = app.path().resource_dir() {
        let candidates = [
            res.join("bin").join("yt-dlp.exe"),
            res.join("resources").join("bin").join("yt-dlp.exe"),
            res.join("yt-dlp.exe"),
            res.join("bin").join("yt-dlp"),
            res.join("resources").join("bin").join("yt-dlp"),
        ];
        for c in candidates {
            if c.is_file() {
                return Some(c);
            }
        }
    }
    let name = if cfg!(windows) { "yt-dlp.exe" } else { "yt-dlp" };
    for dir in std::env::var("PATH").unwrap_or_default().split(if cfg!(windows) { ';' } else { ':' }) {
        let p = Path::new(dir).join(name);
        if p.is_file() {
            return Some(p);
        }
    }
    None
}

fn find_ffmpeg(app: &tauri::AppHandle) -> Option<PathBuf> {
    if let Ok(p) = std::env::var("SHOUBIAN_FFMPEG") {
        let pb = PathBuf::from(p);
        if pb.is_file() {
            return Some(pb);
        }
    }
    if let Ok(res) = app.path().resource_dir() {
        for c in [
            res.join("bin").join("ffmpeg.exe"),
            res.join("resources").join("bin").join("ffmpeg.exe"),
            res.join("ffmpeg.exe"),
            res.join("bin").join("ffmpeg"),
        ] {
            if c.is_file() {
                return Some(c);
            }
        }
    }
    let name = if cfg!(windows) { "ffmpeg.exe" } else { "ffmpeg" };
    for dir in std::env::var("PATH").unwrap_or_default().split(if cfg!(windows) { ';' } else { ':' }) {
        let p = Path::new(dir).join(name);
        if p.is_file() {
            return Some(p);
        }
    }
    None
}

#[derive(Serialize)]
struct VideoDownloadResult {
    path: String,
    log: String,
}

#[tauri::command]
async fn video_download(
    app: tauri::AppHandle,
    url: String,
    out_dir: String,
) -> Result<VideoDownloadResult, String> {
    let url = url.trim().to_string();
    if url.is_empty() {
        return Err("请输入视频链接".to_string());
    }
    let bin = find_ytdlp(&app).ok_or_else(|| "找不到 yt-dlp 组件，请重新安装或把 yt-dlp 加入 PATH".to_string())?;
    let ffmpeg = find_ffmpeg(&app);
    let dir = if out_dir.trim().is_empty() {
        let home = std::env::var("USERPROFILE")
            .or_else(|_| std::env::var("HOME"))
            .unwrap_or_else(|_| ".".to_string());
        PathBuf::from(home).join("Downloads").join("手边视频")
    } else {
        PathBuf::from(out_dir.trim())
    };
    std::fs::create_dir_all(&dir).map_err(|e| format!("创建下载目录失败：{e}"))?;
    let output_tpl = dir.join("%(title).150s.%(ext)s").to_string_lossy().to_string();
    let url2 = url.clone();
    let res = tauri::async_runtime::spawn_blocking(move || {
        let mut cmd = Command::new(&bin);
        cmd.args(["--no-playlist", "--no-warnings", "--newline", "--no-mtime", "-o", &output_tpl]);
        if let Some(ff) = &ffmpeg {
            if let Some(parent) = ff.parent() {
                cmd.arg("--ffmpeg-location").arg(parent);
            }
            cmd.arg("-f").arg("bv*[ext=mp4][vcodec^=avc1]+ba[ext=m4a]/b[ext=mp4]/b");
        } else {
            cmd.arg("-f").arg("b[ext=mp4][vcodec^=avc1]/b[ext=mp4]/b");
        }
        cmd.arg("--print").arg("after_move:filepath").arg(&url2);
        #[cfg(windows)]
        {
            use std::os::windows::process::CommandExt;
            cmd.creation_flags(0x0800_0000);
        }
        let out = cmd.output().map_err(|e| format!("启动 yt-dlp 失败：{e}"))?;
        let stdout = String::from_utf8_lossy(&out.stdout).to_string();
        let stderr = String::from_utf8_lossy(&out.stderr).to_string();
        if !out.status.success() {
            return Err(format!("下载失败：{}", stderr.chars().rev().take(600).collect::<String>().chars().rev().collect::<String>()));
        }
        let path = stdout
            .lines()
            .rev()
            .map(|l| l.trim().to_string())
            .find(|l| !l.is_empty() && Path::new(l).is_file())
            .ok_or_else(|| "下载完成但没找到输出文件".to_string())?;
        Ok(VideoDownloadResult { path, log: stdout.chars().rev().take(400).collect::<String>().chars().rev().collect() })
    })
    .await
    .map_err(|e| format!("任务失败：{e}"))?;
    res
}

#[derive(Serialize)]
struct DiskInfo {
    name: String,
    mount: String,
    total: u64,
    available: u64,
}

#[derive(Serialize)]
struct SystemInfo {
    os: String,
    host: String,
    cpu_brand: String,
    cores: usize,
    cpu_usage: f32,
    total_mem: u64,
    used_mem: u64,
    disks: Vec<DiskInfo>,
    uptime: u64,
}

#[tauri::command]
fn system_info() -> Result<SystemInfo, String> {
    let mut sys = sysinfo::System::new_all().map_err(|e| format!("读取系统信息失败：{e}"))?;
    sys.refresh_all();
    let cpu_brand = sys
        .cpus()
        .first()
        .map(|c| c.brand().to_string())
        .unwrap_or_default();
    let mut disks = Vec::new();
    let disks_list = sysinfo::Disks::new_with_refreshed_list()
        .map_err(|e| format!("读取磁盘失败：{e}"))?;
    for d in &disks_list {
        disks.push(DiskInfo {
            name: d.name().to_string_lossy().to_string(),
            mount: d.mount_point().to_string_lossy().to_string(),
            total: d.total_space(),
            available: d.available_space(),
        });
    }
    Ok(SystemInfo {
        os: format!(
            "{} {}",
            sysinfo::System::name().unwrap_or_default(),
            sysinfo::System::os_version().unwrap_or_default()
        ),
        host: sysinfo::System::host_name().unwrap_or_default(),
        cpu_brand,
        cores: sys.cpus().len(),
        cpu_usage: sys.global_cpu_usage(),
        total_mem: sys.total_memory(),
        used_mem: sys.used_memory(),
        disks,
        uptime: sysinfo::System::uptime().unwrap_or(0),
    })
}

fn path_size(path: &Path) -> u64 {
    let meta = match std::fs::symlink_metadata(path) {
        Ok(m) => m,
        Err(_) => return 0,
    };
    if meta.is_file() {
        return meta.len();
    }
    if !meta.is_dir() {
        return 0;
    }
    let mut total = 0u64;
    let mut stack = vec![path.to_path_buf()];
    while let Some(dir) = stack.pop() {
        let Ok(rd) = std::fs::read_dir(&dir) else { continue };
        for entry in rd.flatten() {
            let Ok(m) = entry.metadata() else { continue };
            if m.is_dir() {
                stack.push(entry.path());
            } else if m.is_file() {
                total += m.len();
            }
        }
    }
    total
}

#[derive(Serialize)]
struct OptimizeItem {
    label: String,
    path: String,
    size: u64,
    kind: String,
}

fn optimize_candidates() -> Vec<(String, String, PathBuf)> {
    let mut out = Vec::new();
    let home = std::env::var("USERPROFILE")
        .or_else(|_| std::env::var("HOME"))
        .unwrap_or_else(|_| ".".to_string());
    let home = PathBuf::from(&home);
    #[cfg(windows)]
    {
        let local = std::env::var("LOCALAPPDATA").map(PathBuf::from).unwrap_or_else(|_| home.join("AppData").join("Local"));
        out.push(("npm 缓存".into(), "cache".into(), home.join("AppData").join("Roaming").join("npm-cache").join("_cacache")));
        out.push(("pip 缓存".into(), "cache".into(), local.join("pip").join("Cache")));
        out.push(("Gradle 缓存".into(), "cache".into(), home.join(".gradle").join("caches")));
        out.push(("HuggingFace 缓存".into(), "cache".into(), home.join(".cache").join("huggingface")));
        out.push(("Edge 浏览器缓存".into(), "browser".into(), local.join("Microsoft").join("Edge").join("User Data").join("Default").join("Cache")));
        out.push(("Chrome 浏览器缓存".into(), "browser".into(), local.join("Google").join("Chrome").join("User Data").join("Default").join("Cache")));
        out.push(("崩溃转储".into(), "temp".into(), local.join("CrashDumps")));
        out.push(("临时文件（用户 Temp）".into(), "temp".into(), local.join("Temp")));
    }
    #[cfg(not(windows))]
    {
        out.push(("npm 缓存".into(), "cache".into(), home.join(".npm").join("_cacache")));
        out.push(("Homebrew 缓存".into(), "cache".into(), home.join("Library").join("Caches").join("Homebrew")));
        out.push(("Gradle 缓存".into(), "cache".into(), home.join(".gradle").join("caches")));
        out.push(("HuggingFace 缓存".into(), "cache".into(), home.join(".cache").join("huggingface")));
    }
    out
}

#[tauri::command]
fn optimize_scan() -> Vec<OptimizeItem> {
    let mut items = Vec::new();
    for (label, kind, path) in optimize_candidates() {
        if !path.exists() {
            continue;
        }
        let size = path_size(&path);
        if size == 0 {
            continue;
        }
        items.push(OptimizeItem {
            label,
            path: path.to_string_lossy().to_string(),
            size,
            kind,
        });
    }
    items.sort_by(|a, b| b.size.cmp(&a.size));
    items
}

#[derive(Serialize)]
struct QuarantineResult {
    count: usize,
    bytes: u64,
    quarantine_dir: String,
    errors: Vec<String>,
}

fn app_data_dir() -> PathBuf {
    if let Ok(p) = std::env::var("LOCALAPPDATA") {
        return PathBuf::from(p).join("ShoubianWin");
    }
    if let Ok(h) = std::env::var("HOME") {
        return PathBuf::from(h).join("Library").join("Application Support").join("ShoubianWin");
    }
    PathBuf::from(".").join(".shoubian-win")
}

#[tauri::command]
fn optimize_quarantine(paths: Vec<String>) -> Result<QuarantineResult, String> {
    let stamp = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0);
    let qdir = app_data_dir().join("quarantine").join(stamp.to_string());
    std::fs::create_dir_all(&qdir).map_err(|e| format!("创建隔离区失败：{e}"))?;
    let mut count = 0usize;
    let mut bytes = 0u64;
    let mut errors = Vec::new();
    for p in paths {
        let path = PathBuf::from(&p);
        if !path.exists() {
            continue;
        }
        let size = path_size(&path);
        let base = path
            .file_name()
            .map(|x| x.to_string_lossy().to_string())
            .unwrap_or_else(|| "item".to_string());
        let dest = qdir.join(&base);
        match std::fs::rename(&path, &dest) {
            Ok(_) => {
                count += 1;
                bytes += size;
            }
            Err(e) => errors.push(format!("{}：{}", base, e)),
        }
    }
    Ok(QuarantineResult {
        count,
        bytes,
        quarantine_dir: qdir.to_string_lossy().to_string(),
        errors,
    })
}

#[tauri::command]
async fn video_process(
    app: tauri::AppHandle,
    input: String,
    output: String,
    mode: String,
    start: Option<String>,
    duration: Option<String>,
) -> Result<String, String> {
    if input.trim().is_empty() || output.trim().is_empty() {
        return Err("请选择输入视频和输出文件".to_string());
    }
    let ff = find_ffmpeg(&app).ok_or_else(|| "找不到 ffmpeg 组件".to_string())?;
    let mut args: Vec<String> = vec!["-y".into()];
    if mode == "trim" {
        if let Some(s) = start {
            if !s.trim().is_empty() {
                args.push("-ss".into());
                args.push(s.trim().to_string());
            }
        }
    }
    args.push("-i".into());
    args.push(input.clone());
    match mode.as_str() {
        "mp3" => args.extend(["-vn", "-c:a", "libmp3lame", "-b:a", "192k"].iter().map(|s| s.to_string())),
        "mute" => args.extend(["-c:v", "copy", "-an"].iter().map(|s| s.to_string())),
        "compress" => args.extend(["-c:v", "libx264", "-preset", "medium", "-crf", "27", "-c:a", "aac", "-b:a", "128k"].iter().map(|s| s.to_string())),
        "trim" => {
            if let Some(d) = duration {
                if !d.trim().is_empty() {
                    args.push("-t".into());
                    args.push(d.trim().to_string());
                }
            }
            args.extend(["-c:v", "libx264", "-preset", "veryfast", "-crf", "22", "-c:a", "aac", "-b:a", "160k"].iter().map(|s| s.to_string()));
        }
        _ => args.extend(["-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart"].iter().map(|s| s.to_string())),
    }
    args.push(output.clone());
    let out_path = output.clone();
    let res = tauri::async_runtime::spawn_blocking(move || {
        let mut cmd = Command::new(&ff);
        cmd.args(&args);
        #[cfg(windows)]
        {
            use std::os::windows::process::CommandExt;
            cmd.creation_flags(0x0800_0000);
        }
        let out = cmd.output().map_err(|e| format!("启动 ffmpeg 失败：{e}"))?;
        if !out.status.success() {
            let err = String::from_utf8_lossy(&out.stderr);
            return Err(format!("ffmpeg 失败：{}", err.chars().rev().take(600).collect::<String>().chars().rev().collect::<String>()));
        }
        Ok(out_path)
    })
    .await
    .map_err(|e| format!("任务失败：{e}"))?;
    res
}

fn find_zlib(app: &tauri::AppHandle) -> Option<PathBuf> {
    if let Ok(p) = std::env::var("SHOUBIAN_ZLIB") {
        let pb = PathBuf::from(p);
        if pb.is_file() {
            return Some(pb);
        }
    }
    if let Ok(res) = app.path().resource_dir() {
        for c in [
            res.join("bin").join("zlib.exe"),
            res.join("resources").join("bin").join("zlib.exe"),
            res.join("bin").join("zlib"),
            res.join("resources").join("bin").join("zlib"),
        ] {
            if c.is_file() {
                return Some(c);
            }
        }
    }
    let name = if cfg!(windows) { "zlib.exe" } else { "zlib" };
    for dir in std::env::var("PATH").unwrap_or_default().split(if cfg!(windows) { ';' } else { ':' }) {
        let p = Path::new(dir).join(name);
        if p.is_file() {
            return Some(p);
        }
    }
    None
}

#[derive(Serialize)]
struct CmdResult {
    status: i32,
    stdout: String,
    stderr: String,
}

#[tauri::command]
async fn zlib_cmd(app: tauri::AppHandle, args: Vec<String>) -> Result<CmdResult, String> {
    let bin = find_zlib(&app).ok_or_else(|| "找不到 zlib 组件".to_string())?;
    let res = tauri::async_runtime::spawn_blocking(move || {
        let mut cmd = Command::new(&bin);
        cmd.args(&args);
        #[cfg(windows)]
        {
            use std::os::windows::process::CommandExt;
            cmd.creation_flags(0x0800_0000);
        }
        let out = cmd.output().map_err(|e| format!("启动 zlib 失败：{e}"))?;
        Ok::<CmdResult, String>(CmdResult {
            status: out.status.code().unwrap_or(-1),
            stdout: String::from_utf8_lossy(&out.stdout).to_string(),
            stderr: String::from_utf8_lossy(&out.stderr).to_string(),
        })
    })
    .await
    .map_err(|e| format!("任务失败：{e}"))?;
    res
}

fn find_java(app: &tauri::AppHandle) -> Option<PathBuf> {
    if let Ok(p) = std::env::var("SHOUBIAN_JAVA") {
        let pb = PathBuf::from(p);
        if pb.is_file() {
            return Some(pb);
        }
    }
    if let Ok(res) = app.path().resource_dir() {
        for c in [
            res.join("ofd").join("jre").join("bin").join("java.exe"),
            res.join("resources").join("ofd").join("jre").join("bin").join("java.exe"),
            res.join("ofd").join("jre").join("bin").join("java"),
            res.join("resources").join("ofd").join("jre").join("bin").join("java"),
        ] {
            if c.is_file() {
                return Some(c);
            }
        }
    }
    None
}

fn find_ofd_lib(app: &tauri::AppHandle) -> Option<PathBuf> {
    if let Ok(p) = std::env::var("SHOUBIAN_OFD_LIB") {
        let pb = PathBuf::from(p);
        if pb.is_dir() {
            return Some(pb);
        }
    }
    if let Ok(res) = app.path().resource_dir() {
        for c in [
            res.join("ofd").join("lib"),
            res.join("resources").join("ofd").join("lib"),
        ] {
            if c.is_dir() {
                return Some(c);
            }
        }
    }
    None
}

#[tauri::command]
async fn ofd_to_pdf(
    app: tauri::AppHandle,
    input: String,
    output: String,
) -> Result<String, String> {
    let java = find_java(&app).ok_or_else(|| "找不到内置 Java 运行时".to_string())?;
    let lib = find_ofd_lib(&app).ok_or_else(|| "找不到 OFD 转换组件".to_string())?;
    let input2 = input.clone();
    let output2 = output.clone();
    let res = tauri::async_runtime::spawn_blocking(move || {
        let mut cmd = Command::new(&java);
        cmd.arg("-Djava.awt.headless=true")
            .arg("-cp")
            .arg(format!("{}/*", lib.to_string_lossy()))
            .arg("local.shoubian.OfdConvert")
            .arg("toPdf")
            .arg(&input2)
            .arg(&output2);
        #[cfg(windows)]
        {
            use std::os::windows::process::CommandExt;
            cmd.creation_flags(0x0800_0000);
        }
        let out = cmd.output().map_err(|e| format!("启动 Java 失败：{e}"))?;
        if !out.status.success() {
            let err = String::from_utf8_lossy(&out.stderr);
            let log = String::from_utf8_lossy(&out.stdout);
            return Err(format!("OFD 转换失败：{} {}", log.chars().rev().take(300).collect::<String>().chars().rev().collect::<String>(), err.chars().rev().take(600).collect::<String>().chars().rev().collect::<String>()));
        }
        Ok(output2)
    })
    .await
    .map_err(|e| format!("任务失败：{e}"))?;
    res
}

#[tauri::command]
async fn transcribe_audio(
    base_url: String,
    model: String,
    api_key: String,
    filename: String,
    audio: Vec<u8>,
) -> Result<String, String> {
    let base = base_url.trim().trim_end_matches('/');
    if base.is_empty() {
        return Err("请先填写转写接口地址".to_string());
    }
    let url = format!("{base}/audio/transcriptions");
    let client = reqwest::Client::builder()
        .timeout(Duration::from_secs(300))
        .build()
        .map_err(|e| format!("初始化请求失败：{e}"))?;
    let mime = if filename.to_lowercase().ends_with(".mp3") {
        "audio/mpeg"
    } else if filename.to_lowercase().ends_with(".wav") {
        "audio/wav"
    } else if filename.to_lowercase().ends_with(".m4a") {
        "audio/mp4"
    } else {
        "audio/webm"
    };
    let part = reqwest::multipart::Part::bytes(audio)
        .file_name(filename)
        .mime_str(mime)
        .map_err(|e| format!("构造上传失败：{e}"))?;
    let form = reqwest::multipart::Form::new()
        .text("model", if model.trim().is_empty() { "whisper-1".to_string() } else { model.trim().to_string() })
        .part("file", part);
    let mut req = client.post(&url).multipart(form);
    if !api_key.trim().is_empty() {
        req = req.bearer_auth(api_key.trim());
    }
    let resp = req.send().await.map_err(|e| format!("请求失败：{e}"))?;
    let status = resp.status();
    let text = resp.text().await.map_err(|e| format!("读取响应失败：{e}"))?;
    if !status.is_success() {
        return Err(format!("转写接口返回 HTTP {}：{}", status.as_u16(), text.chars().take(300).collect::<String>()));
    }
    if let Ok(v) = serde_json::from_str::<serde_json::Value>(&text) {
        if let Some(t) = v["text"].as_str() {
            return Ok(t.to_string());
        }
    }
    Ok(text)
}

fn parse_duration(stderr: &str) -> Option<f64> {
    let idx = stderr.find("Duration: ")?;
    let rest = &stderr[idx + 10..];
    let token = rest.split(',').next()?.trim();
    let parts: Vec<&str> = token.split(':').collect();
    if parts.len() != 3 {
        return None;
    }
    let h: f64 = parts[0].parse().ok()?;
    let m: f64 = parts[1].parse().ok()?;
    let s: f64 = parts[2].parse().ok()?;
    Some(h * 3600.0 + m * 60.0 + s)
}

fn parse_silences(stderr: &str, duration: f64, min_silence: f64) -> Vec<(f64, f64)> {
    let mut out = Vec::new();
    let mut start: Option<f64> = None;
    for line in stderr.lines() {
        if let Some(i) = line.find("silence_start: ") {
            if let Ok(v) = line[i + 15..].trim().parse::<f64>() {
                start = Some(v.max(0.0));
            }
        } else if let Some(i) = line.find("silence_end: ") {
            if let Some(s) = start.take() {
                let tail = &line[i + 14..];
                if let Some(v) = tail.split_whitespace().next().and_then(|x| x.parse::<f64>().ok()) {
                    if v - s >= min_silence * 0.8 {
                        out.push((s, v.min(duration)));
                    }
                }
            }
        }
    }
    if let Some(s) = start {
        if duration - s >= min_silence * 0.8 {
            out.push((s, duration));
        }
    }
    out
}

#[derive(Serialize)]
struct PauseCutResult {
    output: String,
    segments: usize,
    kept_seconds: f64,
    removed_seconds: f64,
}

#[tauri::command]
async fn video_cut_pauses(
    app: tauri::AppHandle,
    input: String,
    output: String,
    threshold_db: Option<f32>,
    min_silence: Option<f32>,
    padding: Option<f32>,
) -> Result<PauseCutResult, String> {
    let ff = find_ffmpeg(&app).ok_or_else(|| "找不到 ffmpeg 组件".to_string())?;
    let threshold = threshold_db.unwrap_or(-35.0) as f64;
    let min_sil = min_silence.unwrap_or(0.6).max(0.1) as f64;
    let pad = padding.unwrap_or(0.08).max(0.0) as f64;
    let input2 = input.clone();
    let output2 = output.clone();
    tauri::async_runtime::spawn_blocking(move || {
        let mut cmd = Command::new(&ff);
        cmd.args(["-hide_banner", "-i", &input2, "-af", &format!("silencedetect=noise={}dB:d={}", threshold, min_sil), "-f", "null", "-"]);
        #[cfg(windows)]
        {
            use std::os::windows::process::CommandExt;
            cmd.creation_flags(0x0800_0000);
        }
        let probe = cmd.output().map_err(|e| format!("启动 ffmpeg 失败：{e}"))?;
        let log = String::from_utf8_lossy(&probe.stderr).to_string();
        let duration = parse_duration(&log).ok_or_else(|| "读取视频时长失败".to_string())?;
        let silences = parse_silences(&log, duration, min_sil);
        if silences.is_empty() {
            return Err("没有检测到可去除的停顿（可以调低阈值或缩短最短停顿）".to_string());
        }
        let mut segments: Vec<(f64, f64)> = Vec::new();
        let mut cur = 0.0f64;
        for (s, e) in &silences {
            let end = (s - pad).max(cur);
            if end - cur > 0.05 {
                segments.push((cur, end));
            }
            cur = (e + pad).min(duration);
        }
        if duration - cur > 0.05 {
            segments.push((cur, duration));
        }
        if segments.len() < 2 {
            return Err("去除停顿后内容过短".to_string());
        }
        let mut filter = String::new();
        for (i, (a, b)) in segments.iter().enumerate() {
            filter.push_str(&format!(
                "[0:v]trim=start={a:.3}:end={b:.3},setpts=PTS-STARTPTS[v{i}];[0:a]atrim=start={a:.3}:end={b:.3},asetpts=PTS-STARTPTS[a{i}];"
            ));
        }
        for (i, _) in segments.iter().enumerate() {
            filter.push_str(&format!("[v{i}][a{i}]"));
        }
        filter.push_str(&format!("concat=n={}:v=1:a=1[vout][aout]", segments.len()));
        let mut cut = Command::new(&ff);
        cut.arg("-y")
            .arg("-i")
            .arg(&input2)
            .arg("-filter_complex")
            .arg(&filter)
            .arg("-map")
            .arg("[vout]")
            .arg("-map")
            .arg("[aout]")
            .args(["-c:v", "libx264", "-preset", "veryfast", "-crf", "23", "-c:a", "aac", "-b:a", "128k"])
            .arg(&output2);
        #[cfg(windows)]
        {
            use std::os::windows::process::CommandExt;
            cut.creation_flags(0x0800_0000);
        }
        let out = cut.output().map_err(|e| format!("启动 ffmpeg 失败：{e}"))?;
        if !out.status.success() {
            let err = String::from_utf8_lossy(&out.stderr);
            return Err(format!("去停顿失败：{}", err.chars().rev().take(500).collect::<String>().chars().rev().collect::<String>()));
        }
        let kept: f64 = segments.iter().map(|(a, b)| b - a).sum();
        Ok(PauseCutResult {
            output: output2,
            segments: segments.len(),
            kept_seconds: kept,
            removed_seconds: (duration - kept).max(0.0),
        })
    })
    .await
    .map_err(|e| format!("任务失败：{e}"))?
}

fn make_temp_dir(prefix: &str) -> PathBuf {
    let dir = std::env::temp_dir().join(format!("{prefix}-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&dir);
    let _ = std::fs::create_dir_all(&dir);
    dir
}

#[tauri::command]
async fn video_burn_subtitle(
    app: tauri::AppHandle,
    input: String,
    output: String,
    srt: String,
) -> Result<String, String> {
    let ff = find_ffmpeg(&app).ok_or_else(|| "找不到 ffmpeg 组件".to_string())?;
    let tmp = make_temp_dir("shoubian-sub");
    std::fs::copy(&srt, tmp.join("sub.srt")).map_err(|e| format!("读取字幕文件失败：{e}"))?;
    let output2 = output.clone();
    tauri::async_runtime::spawn_blocking(move || {
        let mut cmd = Command::new(&ff);
        cmd.current_dir(&tmp)
            .arg("-y")
            .arg("-i")
            .arg(&input)
            .arg("-vf")
            .arg("subtitles=sub.srt:force_style='FontName=Microsoft YaHei,FontSize=18,Outline=1,Shadow=0.5'")
            .args(["-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-c:a", "copy"])
            .arg(&output2);
        #[cfg(windows)]
        {
            use std::os::windows::process::CommandExt;
            cmd.creation_flags(0x0800_0000);
        }
        let out = cmd.output().map_err(|e| format!("启动 ffmpeg 失败：{e}"))?;
        if !out.status.success() {
            let err = String::from_utf8_lossy(&out.stderr);
            return Err(format!("字幕烧录失败：{}", err.chars().rev().take(600).collect::<String>().chars().rev().collect::<String>()));
        }
        let _ = std::fs::remove_dir_all(&tmp);
        Ok(output2)
    })
    .await
    .map_err(|e| format!("任务失败：{e}"))?
}

#[tauri::command]
async fn video_watermark(
    app: tauri::AppHandle,
    input: String,
    output: String,
    text: String,
    font_size: Option<u32>,
    position: Option<String>,
) -> Result<String, String> {
    if text.trim().is_empty() {
        return Err("请输入水印文字".to_string());
    }
    let ff = find_ffmpeg(&app).ok_or_else(|| "找不到 ffmpeg 组件".to_string())?;
    let tmp = make_temp_dir("shoubian-wm");
    std::fs::write(tmp.join("wm.txt"), text.trim()).map_err(|e| format!("写入水印文字失败：{e}"))?;
    let font_candidates = [
        "C:/Windows/Fonts/msyh.ttc",
        "C:/Windows/Fonts/msyhbd.ttc",
        "C:/Windows/Fonts/simhei.ttf",
        "C:/Windows/Fonts/arial.ttf",
        "/System/Library/Fonts/Supplemental/Arial Unicode.ttf",
        "/Library/Fonts/Arial Unicode.ttf",
    ];
    let mut font_name = "font.ttf".to_string();
    for f in font_candidates {
        if Path::new(f).is_file() {
            let ext = Path::new(f).extension().map(|x| x.to_string_lossy().to_string()).unwrap_or_else(|| "ttf".to_string());
            font_name = format!("font.{ext}");
            std::fs::copy(f, tmp.join(&font_name)).map_err(|e| format!("复制字体失败：{e}"))?;
            break;
        }
    }
    let size = font_size.unwrap_or(36).clamp(12, 200);
    let pos = position.unwrap_or_else(|| "右下".to_string());
    let xy = match pos.as_str() {
        "左上" => "x=30:y=30",
        "右上" => "x=w-tw-30:y=30",
        "左下" => "x=30:y=h-th-30",
        "居中" => "x=(w-tw)/2:y=(h-th)/2",
        _ => "x=w-tw-30:y=h-th-30",
    };
    let filter = format!(
        "drawtext=textfile=wm.txt:fontfile={font_name}:fontsize={size}:fontcolor=white@0.85:borderw=2:bordercolor=black@0.5:{xy}"
    );
    let output2 = output.clone();
    tauri::async_runtime::spawn_blocking(move || {
        let mut cmd = Command::new(&ff);
        cmd.current_dir(&tmp)
            .arg("-y")
            .arg("-i")
            .arg(&input)
            .arg("-vf")
            .arg(&filter)
            .args(["-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-c:a", "copy"])
            .arg(&output2);
        #[cfg(windows)]
        {
            use std::os::windows::process::CommandExt;
            cmd.creation_flags(0x0800_0000);
        }
        let out = cmd.output().map_err(|e| format!("启动 ffmpeg 失败：{e}"))?;
        if !out.status.success() {
            let err = String::from_utf8_lossy(&out.stderr);
            return Err(format!("水印失败：{}", err.chars().rev().take(600).collect::<String>().chars().rev().collect::<String>()));
        }
        let _ = std::fs::remove_dir_all(&tmp);
        Ok(output2)
    })
    .await
    .map_err(|e| format!("任务失败：{e}"))?
}

#[derive(Serialize)]
struct ReviewResult {
    duration: f64,
    lufs: Option<f64>,
    black_seconds: f64,
    black_count: usize,
    freeze_seconds: f64,
    freeze_count: usize,
    silence_seconds: f64,
}

#[tauri::command]
async fn video_review(app: tauri::AppHandle, input: String) -> Result<ReviewResult, String> {
    let ff = find_ffmpeg(&app).ok_or_else(|| "找不到 ffmpeg 组件".to_string())?;
    tauri::async_runtime::spawn_blocking(move || {
        let mut cmd = Command::new(&ff);
        cmd.args([
            "-hide_banner",
            "-i",
            &input,
            "-vf",
            "blackdetect=d=0.3:pix_th=0.10,freezedetect=n=-50dB:d=1",
            "-af",
            "silencedetect=noise=-40dB:d=2.5,ebur128=peak=true",
            "-f",
            "null",
            "-",
        ]);
        #[cfg(windows)]
        {
            use std::os::windows::process::CommandExt;
            cmd.creation_flags(0x0800_0000);
        }
        let out = cmd.output().map_err(|e| format!("启动 ffmpeg 失败：{e}"))?;
        let log = String::from_utf8_lossy(&out.stderr).to_string();
        let duration = parse_duration(&log).unwrap_or(0.0);
        let mut lufs: Option<f64> = None;
        for line in log.lines() {
            if let Some(i) = line.find("I: ") {
                if let Some(j) = line[i..].find(" LUFS") {
                    if let Ok(v) = line[i + 3..i + j].trim().parse::<f64>() {
                        lufs = Some(v);
                    }
                }
            }
        }
        let mut black_seconds = 0.0;
        let mut black_count = 0;
        let mut freeze_seconds = 0.0;
        let mut freeze_count = 0;
        let mut silence_seconds = 0.0;
        let mut sil_start: Option<f64> = None;
        for line in log.lines() {
            if line.contains("black_start:") {
                black_count += 1;
                if let Some(i) = line.find("black_duration:") {
                    if let Ok(v) = line[i + 15..].split_whitespace().next().unwrap_or("").parse::<f64>() {
                        black_seconds += v;
                    }
                }
            } else if line.contains("freeze_start:") {
                freeze_count += 1;
            } else if line.contains("freeze_duration:") {
                if let Some(i) = line.find("freeze_duration:") {
                    if let Ok(v) = line[i + 16..].split_whitespace().next().unwrap_or("").parse::<f64>() {
                        freeze_seconds += v;
                    }
                }
            } else if let Some(i) = line.find("silence_start: ") {
                if let Ok(v) = line[i + 15..].trim().parse::<f64>() {
                    sil_start = Some(v);
                }
            } else if let Some(i) = line.find("silence_end: ") {
                if let Some(s) = sil_start.take() {
                    if let Ok(v) = line[i + 14..].split_whitespace().next().unwrap_or("").parse::<f64>() {
                        silence_seconds += (v - s).max(0.0);
                    }
                }
            }
        }
        if let Some(s) = sil_start {
            silence_seconds += (duration - s).max(0.0);
        }
        Ok(ReviewResult {
            duration,
            lufs,
            black_seconds,
            black_count,
            freeze_seconds,
            freeze_count,
            silence_seconds,
        })
    })
    .await
    .map_err(|e| format!("任务失败：{e}"))?
}

#[cfg(target_os = "android")]
fn save_android_public_download(filename: &str, contents: &[u8]) -> Result<String, String> {
    use jni::objects::{JObject, JValue};
    use jni::JavaVM;
    let ctx = ndk_context::android_context();
    let vm = unsafe { JavaVM::from_raw(ctx.vm().cast()) }.map_err(|e| format!("JNI VM: {e}"))?;
    let mut env = vm.attach_current_thread().map_err(|e| format!("JNI attach: {e}"))?;
    let activity = unsafe { JObject::from_raw(ctx.context().cast()) };
    let resolver: JObject = env
        .call_method(&activity, "getContentResolver", "()Landroid/content/ContentResolver;", &[])
        .map_err(|e| e.to_string())?
        .l()
        .map_err(|e| e.to_string())?;
    let cv = env.new_object("android/content/ContentValues", "()V", &[]).map_err(|e| e.to_string())?;
    let lower = filename.to_lowercase();
    let mime = if lower.ends_with(".pdf") {
        "application/pdf"
    } else if lower.ends_with(".png") {
        "image/png"
    } else if lower.ends_with(".jpg") || lower.ends_with(".jpeg") {
        "image/jpeg"
    } else if lower.ends_with(".webp") {
        "image/webp"
    } else if lower.ends_with(".md") || lower.ends_with(".txt") {
        "text/plain"
    } else if lower.ends_with(".zip") {
        "application/zip"
    } else {
        "application/octet-stream"
    };
    for (k, v) in [("_display_name", filename), ("mime_type", mime), ("relative_path", "Download")] {
        let key: JObject = env.new_string(k).map_err(|e| e.to_string())?.into();
        let val: JObject = env.new_string(v).map_err(|e| e.to_string())?.into();
        env.call_method(
            &cv,
            "put",
            "(Ljava/lang/String;Ljava/lang/String;)V",
            &[JValue::Object(&key), JValue::Object(&val)],
        )
        .map_err(|e| format!("ContentValues: {e}"))?;
    }
    let collection: JObject = env
        .get_static_field(
            "android/provider/MediaStore$Downloads",
            "EXTERNAL_CONTENT_URI",
            "Landroid/net/Uri;",
        )
        .map_err(|e| format!("MediaStore: {e}"))?
        .l()
        .map_err(|e| e.to_string())?;
    let uri: JObject = env
        .call_method(
            &resolver,
            "insert",
            "(Landroid/net/Uri;Landroid/content/ContentValues;)Landroid/net/Uri;",
            &[JValue::Object(&collection), JValue::Object(&cv)],
        )
        .map_err(|e| format!("insert: {e}"))?
        .l()
        .map_err(|e| e.to_string())?;
    let os: JObject = env
        .call_method(
            &resolver,
            "openOutputStream",
            "(Landroid/net/Uri;)Ljava/io/OutputStream;",
            &[JValue::Object(&uri)],
        )
        .map_err(|e| format!("openOutputStream: {e}"))?
        .l()
        .map_err(|e| e.to_string())?;
    let arr = env.byte_array_from_slice(contents).map_err(|e| e.to_string())?;
    env.call_method(&os, "write", "([B)V", &[JValue::Object(&arr)])
        .map_err(|e| format!("write: {e}"))?;
    env.call_method(&os, "flush", "()V", &[]).map_err(|e| e.to_string())?;
    env.call_method(&os, "close", "()V", &[]).map_err(|e| e.to_string())?;
    Ok(format!("Download/{filename}"))
}

#[tauri::command]
fn save_to_downloads(app: tauri::AppHandle, filename: String, contents: Vec<u8>) -> Result<String, String> {
    let safe: String = filename
        .chars()
        .map(|c| if "\\/:*?\"<>|".contains(c) { '_' } else { c })
        .collect();
    let safe = if safe.trim().is_empty() { "export.bin".to_string() } else { safe };
    #[cfg(target_os = "android")]
    {
        if let Ok(path) = save_android_public_download(&safe, &contents) {
            return Ok(path);
        }
    }
    let dir = app
        .path()
        .download_dir()
        .or_else(|_| app.path().app_data_dir())
        .map_err(|e| format!("找不到保存目录：{e}"))?
        .join("Shoubian");
    std::fs::create_dir_all(&dir).map_err(|e| format!("创建目录失败：{e}"))?;
    let path = dir.join(&safe);
    std::fs::write(&path, &contents).map_err(|e| format!("写入失败：{e}"))?;
    Ok(path.to_string_lossy().to_string())
}

#[derive(Serialize)]
struct AppUpdate {
    version: String,
    url: String,
    filename: String,
}

fn parse_asset_version(name: &str) -> Option<String> {
    for part in name.replace('_', "-").split('-') {
        if part.chars().next().map(|c| c.is_ascii_digit()).unwrap_or(false)
            && part.contains('.')
            && part.chars().all(|c| c.is_ascii_digit() || c == '.')
        {
            return Some(part.to_string());
        }
    }
    None
}

fn version_gt(a: &str, b: &str) -> bool {
    let pa: Vec<u32> = a.split('.').filter_map(|x| x.parse().ok()).collect();
    let pb: Vec<u32> = b.split('.').filter_map(|x| x.parse().ok()).collect();
    for i in 0..pa.len().max(pb.len()) {
        let x = *pa.get(i).unwrap_or(&0);
        let y = *pb.get(i).unwrap_or(&0);
        if x != y {
            return x > y;
        }
    }
    false
}

async fn fetch_text(url: &str) -> Result<String, String> {
    let client = reqwest::Client::builder()
        .user_agent("Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/124.0 Mobile Safari/537.36")
        .timeout(Duration::from_secs(20))
        .build()
        .map_err(|e| e.to_string())?;
    let resp = client.get(url).send().await.map_err(|e| e.to_string())?;
    if !resp.status().is_success() {
        return Err(format!("HTTP {}", resp.status()));
    }
    resp.text().await.map_err(|e| e.to_string())
}

fn want_update_asset(name: &str) -> bool {
    if cfg!(target_os = "android") {
        name.ends_with(".apk") && name.contains("android")
    } else if cfg!(target_os = "windows") {
        name.ends_with(".exe") && name.contains("x64-setup")
    } else {
        false
    }
}

#[tauri::command]
async fn check_app_update() -> Result<Option<AppUpdate>, String> {
    let current = env!("CARGO_PKG_VERSION").to_string();
    let client = reqwest::Client::builder()
        .user_agent("Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/124.0 Mobile Safari/537.36")
        .timeout(Duration::from_secs(15))
        .build()
        .map_err(|e| e.to_string())?;

    let mut errs: Vec<String> = Vec::new();

    // 1) 镜像优先 + 直连兜底：HTML 流程
    for prefix in ["https://gh-proxy.org/", "https://ghproxy.net/", ""] {
        let latest_url = format!("{prefix}https://github.com/jonnyman12345/shoubian/releases/latest");
        let resp = match client.get(&latest_url).send().await {
            Ok(r) => r,
            Err(e) => {
                errs.push(format!("{prefix}: {e}"));
                continue;
            }
        };
        let final_url = resp.url().to_string();
        let tag = final_url
            .split("/tag/")
            .nth(1)
            .unwrap_or("")
            .split('?')
            .next()
            .unwrap_or("")
            .trim_end_matches('/')
            .to_string();
        if tag.is_empty() {
            errs.push(format!("{prefix}: 没有拿到版本号"));
            continue;
        }
        let exp_url = format!(
            "{prefix}https://github.com/jonnyman12345/shoubian/releases/expanded_assets/{tag}"
        );
        let html = match fetch_text(&exp_url).await {
            Ok(h) => h,
            Err(e) => {
                errs.push(format!("{prefix}: {e}"));
                continue;
            }
        };
        let mut best: Option<(String, String)> = None;
        let mut rest = html.as_str();
        while let Some(i) = rest.find("href=\"") {
            rest = &rest[i + 6..];
            let Some(end) = rest.find('"') else { break };
            let href = &rest[..end];
            rest = &rest[end..];
            let name = href.rsplit('/').next().unwrap_or("").trim();
            if !want_update_asset(name) {
                continue;
            }
            let Some(ver) = parse_asset_version(name) else { continue };
            if !version_gt(&ver, &current) {
                continue;
            }
            if best.as_ref().map(|(v, _)| version_gt(&ver, v)).unwrap_or(true) {
                best = Some((ver, name.to_string()));
            }
        }
        return Ok(best.map(|(version, filename)| AppUpdate {
            version,
            url: format!(
                "https://github.com/jonnyman12345/shoubian/releases/download/{tag}/{filename}"
            ),
            filename,
        }));
    }

    // 2) GitHub API 兜底
    match fetch_text("https://api.github.com/repos/jonnyman12345/shoubian/releases/latest").await {
        Ok(body) => {
            let v: serde_json::Value =
                serde_json::from_str(&body).map_err(|e| format!("检查更新失败：解析失败 {e}"))?;
            let assets = v["assets"].as_array().cloned().unwrap_or_default();
            let mut best: Option<(String, String, String)> = None;
            for a in assets {
                let name = a["name"].as_str().unwrap_or("");
                let url = a["browser_download_url"].as_str().unwrap_or("").to_string();
                if !want_update_asset(name) {
                    continue;
                }
                let Some(ver) = parse_asset_version(name) else { continue };
                if !version_gt(&ver, &current) {
                    continue;
                }
                if best.as_ref().map(|(v, _, _)| version_gt(&ver, v)).unwrap_or(true) {
                    best = Some((ver, name.to_string(), url));
                }
            }
            Ok(best.map(|(version, filename, url)| AppUpdate {
                version,
                url,
                filename,
            }))
        }
        Err(e) => {
            errs.push(format!("api.github.com: {e}"));
            Err(format!(
                "检查更新失败：无法连接更新服务器（已尝试 {} 个地址），请检查网络后重试",
                errs.len()
            ))
        }
    }
}

#[tauri::command]
async fn download_update(app: tauri::AppHandle, url: String, filename: String) -> Result<String, String> {
    let dir = if cfg!(target_os = "android") {
        app.path().app_cache_dir().map_err(|e| format!("找不到缓存目录：{e}"))?
    } else {
        std::env::temp_dir()
    }
    .join("shoubian-update");
    std::fs::create_dir_all(&dir).map_err(|e| format!("创建更新目录失败：{e}"))?;
    let safe: String = filename.chars().map(|c| if "\\/:*?\"<>|".contains(c) { '_' } else { c }).collect();
    let path = dir.join(if safe.is_empty() { "update.apk".to_string() } else { safe });
    let client = reqwest::Client::builder()
        .user_agent("Shoubian-Update")
        .timeout(Duration::from_secs(300))
        .build()
        .map_err(|e| e.to_string())?;
    let candidates = [
        format!("https://gh-proxy.org/{}", url),
        format!("https://ghproxy.net/{}", url),
        url.clone(),
    ];
    let mut last_err = String::new();
    for u in candidates {
        match client.get(&u).send().await {
            Ok(resp) if resp.status().is_success() => {
                let total = resp.content_length().unwrap_or(0);
                let mut file = match std::fs::File::create(&path) {
                    Ok(f) => f,
                    Err(e) => {
                        last_err = format!("创建安装包失败：{e}");
                        continue;
                    }
                };
                use std::io::Write;
                let mut stream = resp.bytes_stream();
                let mut downloaded: u64 = 0;
                let mut last_emit: u64 = 0;
                let mut failed: Option<String> = None;
                while let Some(chunk) = stream.next().await {
                    match chunk {
                        Ok(bytes) => {
                            if let Err(e) = file.write_all(&bytes) {
                                failed = Some(format!("写入安装包失败：{e}"));
                                break;
                            }
                            downloaded += bytes.len() as u64;
                            if downloaded - last_emit > 200_000 || downloaded == total {
                                last_emit = downloaded;
                                let percent = if total > 0 { (downloaded as f64 / total as f64 * 100.0).min(100.0) } else { 0.0 };
                                let _ = app.emit(
                                    "update-download-progress",
                                    serde_json::json!({
                                        "downloaded": downloaded,
                                        "total": total,
                                        "percent": percent,
                                    }),
                                );
                            }
                        }
                        Err(e) => {
                            failed = Some(format!("下载中断：{e}"));
                            break;
                        }
                    }
                }
                if let Some(e) = failed {
                    last_err = e;
                    continue;
                }
                let _ = file.flush();
                let _ = app.emit(
                    "update-download-progress",
                    serde_json::json!({ "downloaded": total, "total": total, "percent": 100.0 }),
                );
                return Ok(path.to_string_lossy().to_string());
            }
            Ok(resp) => last_err = format!("HTTP {}", resp.status()),
            Err(e) => last_err = e.to_string(),
        }
    }
    Err(format!("下载更新失败：{last_err}"))
}

#[cfg(target_os = "android")]
fn install_apk_android(path: &str) -> Result<(), String> {
    use jni::objects::{JObject, JValue};
    use jni::JavaVM;
    let ctx = ndk_context::android_context();
    let vm = unsafe { JavaVM::from_raw(ctx.vm().cast()) }.map_err(|e| format!("JNI VM: {e}"))?;
    let mut env = vm.attach_current_thread().map_err(|e| format!("JNI attach: {e}"))?;
    let activity = unsafe { JObject::from_raw(ctx.context().cast()) };
    let path_obj: JObject = env.new_string(path).map_err(|e| e.to_string())?.into();
    let file = env
        .new_object("java/io/File", "(Ljava/lang/String;)V", &[JValue::Object(&path_obj)])
        .map_err(|e| format!("File: {e}"))?;
    let pkg_obj: JObject = env
        .call_method(&activity, "getPackageName", "()Ljava/lang/String;", &[])
        .map_err(|e| e.to_string())?
        .l()
        .map_err(|e| e.to_string())?;
    let pkg_js = jni::objects::JString::from(pkg_obj);
    let pkg: String = env.get_string(&pkg_js).map_err(|e| e.to_string())?.into();
    let authority_obj: JObject = env
        .new_string(format!("{}.fileprovider", pkg))
        .map_err(|e| e.to_string())?
        .into();
    let provider = env
        .find_class("androidx/core/content/FileProvider")
        .map_err(|e| format!("FileProvider: {e}"))?;
    let uri = env
        .call_static_method(
            provider,
            "getUriForFile",
            "(Landroid/content/Context;Ljava/lang/String;Ljava/io/File;)Landroid/net/Uri;",
            &[
                JValue::Object(&activity),
                JValue::Object(&authority_obj),
                JValue::Object(&file),
            ],
        )
        .map_err(|e| format!("getUriForFile: {e}"))?
        .l()
        .map_err(|e| e.to_string())?;
    let action_obj: JObject = env.new_string("android.intent.action.VIEW").map_err(|e| e.to_string())?.into();
    let intent = env
        .new_object(
            "android/content/Intent",
            "(Ljava/lang/String;Landroid/net/Uri;)V",
            &[JValue::Object(&action_obj), JValue::Object(&uri)],
        )
        .map_err(|e| format!("Intent: {e}"))?;
    let mime_obj: JObject = env
        .new_string("application/vnd.android.package-archive")
        .map_err(|e| e.to_string())?
        .into();
    env.call_method(
        &intent,
        "setDataAndType",
        "(Landroid/net/Uri;Ljava/lang/String;)Landroid/content/Intent;",
        &[JValue::Object(&uri), JValue::Object(&mime_obj)],
    )
    .map_err(|e| format!("setDataAndType: {e}"))?;
    env.call_method(
        &intent,
        "addFlags",
        "(I)Landroid/content/Intent;",
        &[JValue::Int(1 | 0x1000_0000)],
    )
    .map_err(|e| format!("addFlags: {e}"))?;
    env.call_method(&activity, "startActivity", "(Landroid/content/Intent;)V", &[JValue::Object(&intent)])
        .map_err(|e| format!("startActivity: {e}"))?;
    Ok(())
}

#[tauri::command]
fn install_update(app: tauri::AppHandle, path: String) -> Result<String, String> {
    let _ = &app;
    #[cfg(target_os = "android")]
    {
        install_apk_android(&path)?;
        return Ok("已打开系统安装界面".to_string());
    }
    #[cfg(target_os = "windows")]
    {
        Command::new(&path)
            .arg("/S")
            .spawn()
            .map_err(|e| format!("启动安装程序失败：{e}"))?;
        let app2 = app.clone();
        std::thread::spawn(move || {
            std::thread::sleep(Duration::from_millis(1200));
            app2.exit(0);
        });
        return Ok("安装程序已启动，手边会自动退出".to_string());
    }
    #[allow(unreachable_code)]
    Err("当前平台不支持应用内更新".to_string())
}

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .plugin(tauri_plugin_dialog::init())
        .invoke_handler(tauri::generate_handler![
            fetch_rates,
            write_file,
            list_dir,
            rename_batch,
            read_text_file,
            read_file_bytes,
            zip_create,
            unzip_to,
            chat_completion,
            chat_completion_stream,
            http_probe,
            parcel_query,
            video_download,
            system_info,
            optimize_scan,
            optimize_quarantine,
            video_process,
            zlib_cmd,
            ofd_to_pdf,
            transcribe_audio,
            video_cut_pauses,
            video_burn_subtitle,
            video_watermark,
            video_review,
            save_to_downloads,
            check_app_update,
            wifi::wifi_diagnose,
            download_update,
            install_update
        ])
        .run(tauri::generate_context!())
        .expect("error while running Shoubian");
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sysinfo_smoke() {
        let info = system_info().unwrap();
        assert!(info.cores > 0);
        assert!(info.total_mem > 0);
    }

    #[test]
    fn zip_roundtrip() {
        let base = std::env::temp_dir().join(format!("shoubian-zip-test-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&base);
        std::fs::create_dir_all(base.join("src")).unwrap();
        let src = base.join("src").join("hello.txt");
        std::fs::write(&src, b"hello shoubian").unwrap();
        let archive = base.join("out.zip");
        let n = zip_create(vec![src.to_string_lossy().to_string()], archive.to_string_lossy().to_string()).unwrap();
        assert_eq!(n, 1);
        let dest = base.join("dest");
        let m = unzip_to(archive.to_string_lossy().to_string(), dest.to_string_lossy().to_string()).unwrap();
        assert_eq!(m, 1);
        let content = std::fs::read_to_string(dest.join("hello.txt")).unwrap();
        assert_eq!(content, "hello shoubian");
        let _ = std::fs::remove_dir_all(&base);
    }
}
