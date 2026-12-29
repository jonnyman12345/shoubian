use serde::Serialize;
use std::collections::{HashMap, HashSet};
use std::fs::File;
use std::io;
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
            unzip_to
        ])
        .run(tauri::generate_context!())
        .expect("error while running Shoubian");
}

#[cfg(test)]
mod tests {
    use super::*;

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
