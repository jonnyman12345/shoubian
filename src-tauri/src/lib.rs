use serde::Serialize;
use std::collections::HashMap;
use std::path::{Path, PathBuf};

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

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .plugin(tauri_plugin_dialog::init())
        .invoke_handler(tauri::generate_handler![
            fetch_rates,
            write_file,
            list_dir,
            rename_batch
        ])
        .run(tauri::generate_context!())
        .expect("error while running Shoubian");
}
