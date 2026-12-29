use serde::{Deserialize, Serialize};
use tauri::Manager;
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
    content: String,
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
            zip_create,
            unzip_to,
            chat_completion,
            parcel_query,
            video_download,
            system_info,
            optimize_scan,
            optimize_quarantine,
            video_process,
            zlib_cmd,
            ofd_to_pdf,
            transcribe_audio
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
