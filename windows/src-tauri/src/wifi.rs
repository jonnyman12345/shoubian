//! Wi-Fi 深度排查（只读诊断）
//! 参考 zemul/wifi-optimizer 的方法论：分段（无线最后一跳 / 宽带 / VPN / DNS）、
//! 看尾延迟（max / stddev / p95 / >30ms 尖峰次数）、信道与邻区分析、同口径复测。
//! 所有命令都是查询类命令，不修改系统配置。

use serde::Serialize;
use std::process::{Command, Stdio};
use std::time::{Duration, Instant};

#[derive(Serialize, Clone, Default)]
pub struct WifiConn {
    pub ssid: String,
    pub bssid: String,
    pub channel: Option<u32>,
    pub width_mhz: Option<u32>,
    pub band: String,
    pub rssi: Option<i32>,
    pub noise: Option<i32>,
    pub snr: Option<i32>,
    pub rate: String,
    pub phy: String,
    pub country: String,
    pub security: String,
}

#[derive(Serialize, Clone, Default)]
pub struct Neighbor {
    pub ssid: String,
    pub channel: Option<u32>,
    pub width_mhz: Option<u32>,
    pub band: String,
    pub rssi: Option<i32>,
}

#[derive(Serialize, Clone, Default)]
pub struct WifiEnv {
    pub platform: String,
    pub connected: bool,
    pub conn: Option<WifiConn>,
    pub neighbors: Vec<Neighbor>,
    pub gateway: String,
    pub iface: String,
    pub dns: Vec<String>,
    pub vpn: Vec<String>,
    pub awdl: bool,
    pub wifi_direct: bool,
    pub radio_types: String,
    pub note: String,
}

#[derive(Serialize, Clone, Default)]
pub struct PingResult {
    pub host: String,
    pub label: String,
    pub sent: u32,
    pub recv: u32,
    pub loss_pct: f64,
    pub min: f64,
    pub avg: f64,
    pub max: f64,
    pub stddev: f64,
    pub p95: f64,
    pub spikes: u32,
    pub spike_at: Vec<u32>,
    pub interval_ms: u32,
    pub error: String,
}

#[derive(Serialize, Clone, Default)]
pub struct DnsResult {
    pub domain: String,
    pub ms: f64,
    pub ips: Vec<String>,
    pub error: String,
}

#[derive(Serialize, Clone, Default)]
pub struct Finding {
    pub level: String,
    pub title: String,
    pub evidence: String,
}

#[derive(Serialize, Clone, Default)]
pub struct Suggestion {
    pub priority: u32,
    pub title: String,
    pub detail: String,
    pub risk: String,
    pub rollback: String,
    pub who: String,
}

#[derive(Serialize, Clone, Default)]
pub struct WifiReport {
    pub generated_at: String,
    pub env: WifiEnv,
    pub gateway_ping: Option<PingResult>,
    pub big_ping: Option<PingResult>,
    pub internet_ping: Option<PingResult>,
    pub dns: Vec<DnsResult>,
    pub findings: Vec<Finding>,
    pub suggestions: Vec<Suggestion>,
    pub score: u32,
}

// ---------------------------------------------------------------- 基础工具

fn run(cmd: &mut Command, timeout_secs: u64) -> String {
    cmd.stdout(Stdio::piped()).stderr(Stdio::piped()).stdin(Stdio::null());
    #[cfg(target_os = "windows")]
    {
        use std::os::windows::process::CommandExt;
        cmd.creation_flags(0x0800_0000); // CREATE_NO_WINDOW
    }
    let Ok(mut child) = cmd.spawn() else { return String::new() };
    let deadline = Instant::now() + Duration::from_secs(timeout_secs);
    loop {
        match child.try_wait() {
            Ok(Some(_)) => break,
            Ok(None) => {
                if Instant::now() > deadline {
                    let _ = child.kill();
                    break;
                }
                std::thread::sleep(Duration::from_millis(80));
            }
            Err(_) => break,
        }
    }
    match child.wait_with_output() {
        Ok(o) => String::from_utf8_lossy(&o.stdout).to_string(),
        Err(_) => String::new(),
    }
}

fn sh(prog: &str, args: &[&str], timeout_secs: u64) -> String {
    run(Command::new(prog).args(args), timeout_secs)
}

fn mask_ssid(s: &str) -> String {
    let s = s.trim();
    if s.is_empty() || s == "<redacted>" {
        return "<SSID>".to_string();
    }
    let n = s.chars().count();
    format!("<SSID-{}字>", n.min(12))
}

fn mask_mac(m: &str) -> String {
    if m.trim().is_empty() {
        return String::new();
    }
    "xx:xx:xx:xx:xx:xx".to_string()
}

// ---------------------------------------------------------------- 平台环境

#[cfg(target_os = "macos")]
fn collect_env() -> WifiEnv {
    let mut env = WifiEnv {
        platform: "macOS".to_string(),
        ..Default::default()
    };

    // 路由 / DNS / awdl
    let route = sh("route", &["-n", "get", "default"], 5);
    for line in route.lines() {
        let l = line.trim();
        if let Some(v) = l.strip_prefix("gateway:") {
            env.gateway = v.trim().to_string();
        }
        if let Some(v) = l.strip_prefix("interface:") {
            env.iface = v.trim().to_string();
        }
    }

    let sc = sh("scutil", &["--dns"], 5);
    for line in sc.lines() {
        if let Some(v) = line.trim().strip_prefix("nameserver[") {
            if let Some(ip) = v.split(':').nth(1) {
                let ip = ip.trim().to_string();
                if !ip.is_empty() && !env.dns.contains(&ip) {
                    env.dns.push(ip);
                }
            }
        }
    }
    env.dns.truncate(4);

    let ifs = sh("ifconfig", &["-l"], 5);
    for name in ifs.split_whitespace() {
        let is_vpn_name = name.starts_with("utun") || name.starts_with("ipsec") || name.starts_with("ppp") || name.starts_with("tun");
        if !is_vpn_name {
            continue;
        }
        // 系统自带的 utun0/1/2 通常没有 IPv4 地址，只有真正在用的隧道才保留
        let info = sh("ifconfig", &[name], 4);
        let has_ipv4 = info.lines().any(|l| l.trim_start().starts_with("inet "));
        let is_default = env.iface == name;
        if (has_ipv4 || is_default) && !env.vpn.contains(&name.to_string()) {
            env.vpn.push(name.to_string());
        }
    }

    let aw = sh("ifconfig", &["awdl0"], 5);
    env.awdl = aw.contains("status: active");

    // 机场信息
    let json = sh("system_profiler", &["-json", "SPAirPortDataType"], 15);
    if let Ok(v) = serde_json::from_str::<serde_json::Value>(&json) {
        let ifaces = v["SPAirPortDataType"][0]["spairport_airport_interfaces"]
            .as_array()
            .cloned()
            .unwrap_or_default();
        for itf in &ifaces {
            let name = itf["_name"].as_str().unwrap_or("");
            if name.is_empty() || name == "awdl0" || name == "llw0" {
                continue;
            }
            if let Some(cur) = itf.get("spairport_current_network_information") {
                let connected = itf["spairport_status_information"].as_str().map(|s| s.ends_with("connected")).unwrap_or(false)
                    || cur.is_object();
                if !connected || cur.is_null() {
                    continue;
                }
                let mut c = WifiConn::default();
                c.ssid = mask_ssid(cur["_name"].as_str().unwrap_or(""));
                c.bssid = mask_mac(cur["spairport_network_bssid"].as_str().unwrap_or(""));
                let (ch, band, width) = parse_channel(cur["spairport_network_channel"].as_str().unwrap_or(""));
                c.channel = ch;
                c.width_mhz = width;
                c.band = band;
                let (rssi, noise) = parse_signal_noise(cur["spairport_signal_noise"].as_str().unwrap_or(""));
                c.rssi = rssi;
                c.noise = noise;
                c.snr = match (rssi, noise) {
                    (Some(r), Some(n)) => Some(r - n),
                    _ => None,
                };
                c.rate = cur["spairport_network_rate"].as_u64().map(|r| format!("{r} Mbps")).unwrap_or_default();
                c.phy = cur["spairport_network_phymode"].as_str().unwrap_or("").to_string();
                c.country = cur["spairport_network_country_code"].as_str().unwrap_or("").to_string();
                c.security = readable_security(cur["spairport_security_mode"].as_str().unwrap_or(""));
                env.connected = true;
                env.conn = Some(c);

                if let Some(others) = itf["spairport_airport_other_local_wireless_networks"].as_array() {
                    for n in others.iter().take(60) {
                        let (nch, nband, nwidth) = parse_channel(n["spairport_network_channel"].as_str().unwrap_or(""));
                        env.neighbors.push(Neighbor {
                            ssid: mask_ssid(n["_name"].as_str().unwrap_or("")),
                            channel: nch,
                            width_mhz: nwidth,
                            band: nband,
                            rssi: None,
                        });
                    }
                }
                if env.iface.is_empty() {
                    env.iface = name.to_string();
                }
                break;
            }
        }
    }

    if env.conn.is_none() {
        env.note = "未读取到当前 Wi-Fi 连接信息（可能连的是有线网络，或未授予定位权限）".to_string();
    }
    env
}

#[cfg(target_os = "windows")]
fn collect_env() -> WifiEnv {
    let mut env = WifiEnv {
        platform: "Windows".to_string(),
        ..Default::default()
    };

    // 默认路由（PowerShell）
    let rt = sh(
        "powershell",
        &[
            "-NoProfile",
            "-Command",
            "$r = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object RouteMetric | Select-Object -First 1; if ($r) { $r.NextHop + '|' + $r.InterfaceAlias }",
        ],
        10,
    );
    for line in rt.lines() {
        let l = line.trim();
        if let Some((gw, alias)) = l.split_once('|') {
            env.gateway = gw.trim().to_string();
            env.iface = alias.trim().to_string();
        }
    }

    let dnsout = sh(
        "powershell",
        &[
            "-NoProfile",
            "-Command",
            "(Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | ForEach-Object { $_.ServerAddresses }) -join \",\"",
        ],
        10,
    );
    for ip in dnsout.trim().split(',') {
        let ip = ip.trim().to_string();
        if !ip.is_empty() && !env.dns.contains(&ip) {
            env.dns.push(ip);
        }
    }
    env.dns.truncate(4);

    let vpnout = sh(
        "powershell",
        &[
            "-NoProfile",
            "-Command",
            "Get-NetAdapter -IncludeHidden -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' -and ($_.Name -match 'VPN|TAP|TUN|WireGuard|Wintun' -or $_.InterfaceDescription -match 'VPN|TAP|TUN|WireGuard|Wintun') } | ForEach-Object { $_.Name }",
        ],
        10,
    );
    for l in vpnout.lines() {
        let s = l.trim().to_string();
        if !s.is_empty() {
            env.vpn.push(s);
        }
    }

    let direct = sh(
        "powershell",
        &[
            "-NoProfile",
            "-Command",
            "Get-NetAdapter -IncludeHidden -ErrorAction SilentlyContinue | Where-Object { $_.InterfaceDescription -like '*Wi-Fi Direct*' -and $_.Status -eq 'Up' } | ForEach-Object { $_.Name }",
        ],
        10,
    );
    env.wifi_direct = !direct.trim().is_empty();

    // 网卡驱动
    let drv = sh("netsh", &["wlan", "show", "drivers"], 10);
    for line in drv.lines() {
        if let Some((k, v)) = split_kv(line) {
            if k.contains("无线电类型") || k.to_lowercase().contains("radio types") {
                env.radio_types = v;
            }
        }
    }

    // 当前连接
    let out = sh("netsh", &["wlan", "show", "interfaces"], 10);
    let mut conn = WifiConn::default();
    let mut state_ok = false;
    let mut cur: Option<WifiConn> = None;
    for line in out.lines() {
        let Some((k, v)) = split_kv(line) else { continue };
        let kl = k.to_lowercase();
        if kl == "state" || k.contains("状态") {
            state_ok = v.to_lowercase().contains("connected") || v.contains("已连接");
            if state_ok && cur.is_none() {
                cur = Some(WifiConn::default());
            }
        }
        let Some(c) = cur.as_mut() else { continue };
        if kl == "ssid" || k == "SSID" {
            c.ssid = mask_ssid(&v);
        } else if kl.contains("bssid") {
            c.bssid = mask_mac(&v);
        } else if k.contains("信号") || kl == "signal" {
            // "62%" → RSSI ≈ 百分比/2 - 100
            let pct: f32 = v.trim_end_matches('%').parse().unwrap_or(0.0);
            c.rssi = Some((pct / 2.0 - 100.0).round() as i32);
        } else if k.contains("信道") || kl == "channel" {
            c.channel = v.parse().ok();
        } else if k.contains("频带") || kl == "band" {
            c.band = v;
        } else if k.contains("接收速率") || kl.contains("receive rate") {
            c.rate = v;
        } else if k.contains("无线电类型") || kl.contains("radio type") {
            c.phy = v;
        } else if k.contains("身份验证") || kl.contains("authentication") {
            c.security = v;
        }
    }
    if state_ok {
        env.connected = true;
        if conn.ssid.is_empty() {
            conn = cur.unwrap_or_default();
        }
        if env.iface.to_lowercase().contains("wi-fi") || env.iface.to_lowercase().contains("wlan") || env.iface.contains("无线") {
            // 默认路由确实走 Wi-Fi
            conn.width_mhz = infer_width_from_noise_band(&conn.band, &env.radio_types);
            env.conn = Some(conn);
        } else if !env.iface.is_empty() {
            env.conn = Some(conn);
            env.note = format!("默认路由走的是「{}」，不是 Wi-Fi，延迟测试结果会偏向有线/虚拟网卡", env.iface);
        }
    }

    // 邻区
    let nets = sh("netsh", &["wlan", "show", "networks", "mode=bssid"], 15);
    let mut neighbors: Vec<Neighbor> = Vec::new();
    let mut nb: Option<Neighbor> = None;
    for line in nets.lines() {
        let Some((k, v)) = split_kv(line) else { continue };
        let kl = k.to_lowercase();
        if kl.starts_with("ssid ") {
            if let Some(n) = nb.take() {
                neighbors.push(n);
            }
            nb = Some(Neighbor {
                ssid: mask_ssid(&v),
                ..Default::default()
            });
        } else if let Some(n) = nb.as_mut() {
            if kl.starts_with("bssid") {
                if n.channel.is_some() {
                    neighbors.push(nb.take().unwrap());
                    continue;
                }
            } else if k.contains("信号") || kl == "signal" {
                let pct: f32 = v.trim_end_matches('%').parse().unwrap_or(0.0);
                n.rssi = Some((pct / 2.0 - 100.0).round() as i32);
            } else if k.contains("信道") || kl == "channel" {
                n.channel = v.parse().ok();
            } else if k.contains("频带") || kl == "band" {
                n.band = v;
            }
        }
    }
    if let Some(n) = nb.take() {
        neighbors.push(n);
    }
    env.neighbors = neighbors;

    if env.conn.is_none() && env.note.is_empty() {
        env.note = "未检测到 Wi-Fi 连接（可能使用有线或已关闭 WLAN）".to_string();
    }
    env
}

#[cfg(not(any(target_os = "macos", target_os = "windows")))]
fn collect_env() -> WifiEnv {
    // 其它平台（含其它 Linux 桌面）
    let mut env = WifiEnv {
        platform: "Linux".to_string(),
        ..Default::default()
    };
    let (gw, iface) = linux_gateway();
    env.gateway = gw;
    env.iface = iface;
    env.note = "当前平台只能测延迟/DNS，无法读取信道与邻区".to_string();
    env
}

#[cfg(target_os = "android")]
#[allow(dead_code)]
fn android_env() -> WifiEnv {
    let mut env = WifiEnv {
        platform: "Android".to_string(),
        ..Default::default()
    };
    let (gw, iface) = linux_gateway();
    env.gateway = gw;
    env.iface = iface;

    if let Ok(entries) = std::fs::read_dir("/sys/class/net") {
        for e in entries.flatten() {
            let n = e.file_name().to_string_lossy().to_string();
            if n.starts_with("tun") || n.starts_with("wg") || n.starts_with("ppp") {
                env.vpn.push(n);
            }
        }
    }
    if let Ok(res) = std::fs::read_to_string("/etc/resolv.conf") {
        for line in res.lines() {
            if let Some(ip) = line.trim().strip_prefix("nameserver") {
                let ip = ip.trim().to_string();
                if !ip.is_empty() && !env.dns.contains(&ip) {
                    env.dns.push(ip);
                }
            }
        }
    }
    env.note = "Android 受系统权限限制，无法读取信道、信号强度与邻区；本页测延迟、DNS 与 VPN 检测".to_string();
    env
}

#[cfg(any(target_os = "android", not(any(target_os = "macos", target_os = "windows"))))]
fn linux_gateway() -> (String, String) {
    let mut gw = String::new();
    let mut iface = String::new();
    if let Ok(content) = std::fs::read_to_string("/proc/net/route") {
        for line in content.lines().skip(1) {
            let cols: Vec<&str> = line.split_whitespace().collect();
            if cols.len() > 3 && cols[1] == "00000000" {
                iface = cols[0].to_string();
                if let Ok(v) = u32::from_str_radix(cols[2], 16) {
                    let b = v.to_le_bytes();
                    gw = format!("{}.{}.{}.{}", b[0], b[1], b[2], b[3]);
                }
                break;
            }
        }
    }
    (gw, iface)
}

fn split_kv(line: &str) -> Option<(String, String)> {
    let idx = line.find(':')?;
    let k = line[..idx].trim().to_string();
    let v = line[idx + 1..].trim().to_string();
    if k.is_empty() || v.is_empty() {
        return None;
    }
    Some((k, v))
}

fn readable_security(s: &str) -> String {
    let low = s.to_lowercase();
    if low.contains("wpa3") {
        "WPA3".into()
    } else if low.contains("wpa2") {
        "WPA2".into()
    } else if low.contains("wpa") {
        "WPA".into()
    } else if low.contains("owe") {
        "OWE".into()
    } else if low.contains("none") {
        "开放".into()
    } else {
        s.to_string()
    }
}

/// "161 (5GHz, 80MHz)" → (161, "5GHz", 80)
fn parse_channel(s: &str) -> (Option<u32>, String, Option<u32>) {
    let mut ch = None;
    let mut band = String::new();
    let mut width = None;
    for tok in s.split(|c: char| c == ' ' || c == '(' || c == ',' || c == ')') {
        let t = tok.trim();
        if t.is_empty() {
            continue;
        }
        if ch.is_none() && t.chars().all(|c| c.is_ascii_digit()) {
            ch = t.parse().ok();
        } else if t.ends_with("GHz") {
            band = t.to_string();
        } else if t.ends_with("MHz") {
            width = t.trim_end_matches("MHz").parse().ok();
        }
    }
    (ch, band, width)
}

fn parse_signal_noise(s: &str) -> (Option<i32>, Option<i32>) {
    let nums: Vec<i32> = s
        .split(|c: char| !(c.is_ascii_digit() || c == '-'))
        .filter(|x| !x.is_empty() && *x != "-")
        .filter_map(|x| x.parse::<i32>().ok())
        .collect();
    match nums.len() {
        0 => (None, None),
        1 => (Some(nums[0]), None),
        _ => (Some(nums[0]), Some(nums[1])),
    }
}

#[cfg(target_os = "windows")]
fn infer_width_from_noise_band(_band: &str, _radio: &str) -> Option<u32> {
    None
}

// ---------------------------------------------------------------- ping

fn ping_cmd(host: &str, count: u32, interval_ms: u32, size: Option<u32>, df: bool) -> Command {
    let mut c = Command::new("ping");
    if cfg!(target_os = "windows") {
        c.args(["-n", &count.to_string(), "-w", "1000"]);
        if let Some(s) = size {
            c.args(["-l", &s.to_string()]);
            if df {
                c.arg("-f");
            }
        }
    } else {
        c.args(["-c", &count.to_string(), "-i", &format!("{:.2}", (interval_ms as f64) / 1000.0)]);
        if let Some(s) = size {
            c.args(["-s", &s.to_string()]);
            if df {
                c.arg("-D");
            }
        }
    }
    c.arg(host);
    c
}

fn ping_stats(host: &str, label: &str, count: u32, interval_ms: u32, size: Option<u32>, df: bool) -> PingResult {
    let mut res = PingResult {
        host: host.to_string(),
        label: label.to_string(),
        sent: count,
        interval_ms,
        ..Default::default()
    };
    if host.is_empty() {
        res.error = "缺少目标地址".into();
        return res;
    }
    let timeout = ((count as f64) * (interval_ms as f64 / 1000.0) + 8.0).ceil() as u64;
    let mut cmd = ping_cmd(host, count, interval_ms, size, df);
    let out = run(&mut cmd, timeout.max(10));
    if out.trim().is_empty() {
        res.error = "ping 无法执行或没有输出".into();
        return res;
    }

    let mut rtts: Vec<f64> = Vec::new();
    for line in out.lines() {
        let low = line.to_lowercase();
        let markers = ["time=", "time<", "时间=", "时间<"];
        let mut found: Option<(usize, usize)> = None;
        for m in markers {
            if let Some(i) = low.find(m) {
                found = Some((i, m.len()));
                break;
            }
        }
        let Some((i, len)) = found else { continue };
        let rest = &low[i + len..];
        let num: String = rest
            .chars()
            .take_while(|c| c.is_ascii_digit() || *c == '.')
            .collect();
        if let Ok(v) = num.parse::<f64>() {
            rtts.push(if low[i + len..].starts_with('<') || low.contains("<1ms") { 0.5 } else { v });
        }
    }

    res.recv = rtts.len() as u32;
    if rtts.is_empty() {
        res.loss_pct = 100.0;
        res.error = "没有收到任何响应（目标不可达或屏蔽 ICMP）".into();
        return res;
    }
    res.loss_pct = ((count.saturating_sub(res.recv)) as f64 / count as f64 * 1000.0).round() / 10.0;
    let n = rtts.len() as f64;
    let sum: f64 = rtts.iter().sum();
    let avg = sum / n;
    res.avg = round2(avg);
    res.min = round2(rtts.iter().cloned().fold(f64::INFINITY, f64::min));
    res.max = round2(rtts.iter().cloned().fold(f64::NEG_INFINITY, f64::max));
    let var: f64 = rtts.iter().map(|x| (x - avg).powi(2)).sum::<f64>() / n;
    res.stddev = round2(var.sqrt());
    let mut sorted = rtts.clone();
    sorted.sort_by(|a, b| a.partial_cmp(b).unwrap_or(std::cmp::Ordering::Equal));
    let idx = (((sorted.len() as f64) * 0.95).ceil() as usize).saturating_sub(1).min(sorted.len() - 1);
    res.p95 = round2(sorted[idx]);
    for (i, v) in rtts.iter().enumerate() {
        if *v > 30.0 {
            res.spikes += 1;
            res.spike_at.push(i as u32 + 1);
        }
    }
    res
}

fn round2(x: f64) -> f64 {
    (x * 100.0).round() / 100.0
}

fn dns_bench(domain: &str) -> DnsResult {
    use std::net::ToSocketAddrs;
    let mut r = DnsResult {
        domain: domain.to_string(),
        ..Default::default()
    };
    let started = Instant::now();
    match (domain, 443u16).to_socket_addrs() {
        Ok(iter) => {
            r.ms = round2(started.elapsed().as_secs_f64() * 1000.0);
            for a in iter.take(3) {
                r.ips.push(a.ip().to_string());
            }
        }
        Err(e) => {
            r.ms = round2(started.elapsed().as_secs_f64() * 1000.0);
            r.error = e.to_string();
        }
    }
    r
}

// ---------------------------------------------------------------- 结论与建议

fn analyze(env: &WifiEnv, gw: &Option<PingResult>, big: &Option<PingResult>, net: &Option<PingResult>, dns: &[DnsResult]) -> (Vec<Finding>, Vec<Suggestion>, u32) {
    let mut f: Vec<Finding> = Vec::new();
    let mut s: Vec<Suggestion> = Vec::new();
    let mut score: i32 = 100;
    let mut prio = 1u32;

    // 连接状态
    if !env.connected {
        f.push(Finding {
            level: "warn".into(),
            title: "未确认已连接 Wi-Fi".into(),
            evidence: if env.note.is_empty() { "未读取到无线连接信息，下面数据可能来自有线或虚拟网卡".into() } else { env.note.clone() },
        });
        score -= 20;
    }

    // 信号
    if let Some(c) = &env.conn {
        if let Some(rssi) = c.rssi {
            let snr = c.snr;
            if rssi >= -65 && snr.map(|x| x >= 25).unwrap_or(true) {
                f.push(Finding {
                    level: "ok".into(),
                    title: "信号强度达标".into(),
                    evidence: format!("RSSI {rssi} dBm{}", snr.map(|x| format!("，SNR {x} dB")).unwrap_or_default()),
                });
            } else if rssi >= -75 {
                f.push(Finding {
                    level: "warn".into(),
                    title: "信号偏弱".into(),
                    evidence: format!("RSSI {rssi} dBm{}，先考虑靠近路由/减少遮挡，再谈信道优化", snr.map(|x| format!("，SNR {x} dB")).unwrap_or_default()),
                });
                score -= 15;
            } else {
                f.push(Finding {
                    level: "bad".into(),
                    title: "信号很弱".into(),
                    evidence: format!("RSSI {rssi} dBm，属于覆盖问题，改信道收益有限"),
                });
                score -= 30;
            }
        }
        // 频段与信道
        if c.band.starts_with("2") {
            f.push(Finding {
                level: "warn".into(),
                title: "连接在 2.4GHz".into(),
                evidence: format!("当前 {}，2.4GHz 信道拥挤；能连 5GHz 就优先 5GHz", c.band),
            });
            score -= 10;
            s.push(Suggestion {
                priority: prio,
                title: "优先连接 5GHz".into(),
                detail: "忘记/停用 2.4GHz 的 SSID，或在系统里把 5GHz 设为首选；2.4GHz 留给 IoT 设备（固定 20MHz，1/6/11 之一）。".into(),
                risk: "低；若 5GHz 覆盖不足可能频繁掉回 2.4GHz".into(),
                rollback: "重新连接原 2.4GHz 网络即可".into(),
                who: "用户".into(),
            });
            prio += 1;
        }
        if let Some(ch) = c.channel {
            if (52..=64).contains(&ch) || (100..=144).contains(&ch) {
                f.push(Finding {
                    level: "warn".into(),
                    title: "当前在 DFS 雷达信道".into(),
                    evidence: format!("信道 {ch}，雷达检测会触发 CAC / 强制换信道，可能周期性断流"),
                });
                score -= 15;
                s.push(Suggestion {
                    priority: prio,
                    title: "避开 DFS 信道（52-64 / 100-144）".into(),
                    detail: "路由器 5GHz 手动固定到 149（或 157），频宽 80MHz。".into(),
                    risk: "低；改完所有设备会短暂断网重连".into(),
                    rollback: "把路由器 5GHz 信道改回「自动」".into(),
                    who: "用户（需路由器管理权限）".into(),
                });
                prio += 1;
            }
            let w = c.width_mhz.unwrap_or(0);
            let in_unii = (36..=64).contains(&ch);
            let hostile_160: Vec<&Neighbor> = env
                .neighbors
                .iter()
                .filter(|n| n.width_mhz.map(|x| x >= 160).unwrap_or(false) && n.band.starts_with("5"))
                .collect();
            if in_unii && (w >= 160 || !hostile_160.is_empty()) {
                f.push(Finding {
                    level: "warn".into(),
                    title: "36-64 段有 160MHz 占道".into(),
                    evidence: format!(
                        "自己 {ch} / {}MHz，周边 160MHz 网络 {} 个{}",
                        if w > 0 { w.to_string() } else { "?".into() },
                        hostile_160.len(),
                        if hostile_160.is_empty() { String::new() } else { format!("（主信道 {:?}）", hostile_160.iter().filter_map(|n| n.channel).collect::<Vec<_>>()) }
                    ),
                });
                score -= 15;
                s.push(Suggestion {
                    priority: prio,
                    title: "5GHz 固定到 149 / 157 + 80MHz".into(),
                    detail: "路由器「自动」信道常优先保 160MHz，只会落在 36-64；手动固定 149（CN 区非 DFS，最多 80MHz）通常更干净。同时关闭「自动 160MHz / 自动 DFS」。".into(),
                    risk: "低；会短暂断网，老设备可能只认 20/40MHz".into(),
                    rollback: "把 5GHz 信道改回自动、重新开启 160MHz".into(),
                    who: "用户（需路由器管理权限）".into(),
                });
                prio += 1;
            }
            let same = env.neighbors.iter().filter(|n| n.channel == Some(ch) && n.band.starts_with("5") == c.band.starts_with("5")).count();
            if same >= 2 {
                f.push(Finding {
                    level: "warn".into(),
                    title: "同信道邻居较多".into(),
                    evidence: format!("信道 {ch} 周边有 {same} 个网络"),
                });
                score -= 5;
            }
        }
        if c.security == "WPA" {
            f.push(Finding {
                level: "warn".into(),
                title: "加密方式较旧（WPA）".into(),
                evidence: "建议 WPA2/WPA3；WPA 会影响速率与兼容性".into(),
            });
        }
    }

    // 网关尾延迟
    let mut gw_good = false;
    if let Some(g) = gw {
        if g.recv == 0 {
            f.push(Finding {
                level: "bad".into(),
                title: "网关 ping 无响应".into(),
                evidence: format!("{}：{}", g.host, g.error),
            });
            score -= 20;
        } else {
            let healthy = g.avg <= 5.0 && g.max < 20.0 && g.stddev < 5.0 && g.loss_pct == 0.0 && g.spikes == 0;
            gw_good = g.max < 20.0 && g.loss_pct == 0.0;
            if healthy {
                f.push(Finding {
                    level: "ok".into(),
                    title: "无线最后一跳稳定".into(),
                    evidence: format!("网关 avg {:.1}ms / max {:.1}ms / 抖动 {:.1}ms / 丢包 {:.1}%", g.avg, g.max, g.stddev, g.loss_pct),
                });
            } else {
                f.push(Finding {
                    level: if g.max >= 50.0 || g.loss_pct >= 2.0 { "bad".into() } else { "warn".into() },
                    title: "网关 ping 有长尾".into(),
                    evidence: format!(
                        "网关 avg {:.1}ms / max {:.1}ms / p95 {:.1}ms / stddev {:.1}ms / >30ms 尖峰 {} 次 / 丢包 {:.1}%",
                        g.avg, g.max, g.p95, g.stddev, g.spikes, g.loss_pct
                    ),
                });
                score -= if g.max >= 50.0 { 25 } else { 12 };

                // 规律性尖峰 → 离频扫描 / 近场互传
                if g.spike_at.len() >= 3 {
                    let gaps: Vec<f64> = g.spike_at.windows(2).map(|w| (w[1] - w[0]) as f64).collect();
                    let avg_gap = gaps.iter().sum::<f64>() / gaps.len() as f64;
                    let var = gaps.iter().map(|x| (x - avg_gap).powi(2)).sum::<f64>() / gaps.len() as f64;
                    let periodic = var.sqrt() <= avg_gap * 0.35 + 0.4;
                    if periodic {
                        score -= 8;
                        let secs = avg_gap * (g.interval_ms as f64 / 1000.0);
                        f.push(Finding {
                            level: "warn".into(),
                            title: "尖峰有规律（疑似离频扫描 / 近场互传）".into(),
                            evidence: format!(
                                ">30ms 尖峰 {} 次，约每 {:.1} 秒一次（间隔 {:?}）",
                                g.spike_at.len(), secs, g.spike_at.windows(2).map(|w| w[1] - w[0]).collect::<Vec<_>>()
                            ),
                        });
                        s.push(Suggestion {
                            priority: prio,
                            title: "关掉近场互传 / 投屏后再复测".into(),
                            detail: "这类功能（AirDrop、接力、隔空播放、Windows 附近共享 / 投影到此电脑、手机互传 / 多屏协同）会让网卡周期性离频，先关掉再复测；macOS 可在「控制中心」关 AirDrop、「通用 → 隔空投送与接力」关掉接力与隔空播放接收器。".into(),
                            risk: "关掉后 AirDrop/接力/隔空播放不可用；系统可能自动重启 awdl0".into(),
                            rollback: "重新打开对应开关；更彻底：终端执行 sudo ifconfig awdl0 up 或重启".into(),
                            who: "用户".into(),
                        });
                        prio += 1;
                        s.push(Suggestion {
                            priority: prio,
                            title: "复测时别同时开 Wi-Fi 扫描".into(),
                            detail: "测延迟时不要同时跑系统信息扫描或 Wi-Fi 分析类 App，扫描本身会让网卡短暂离频。".into(),
                            risk: "无".into(),
                            rollback: "无".into(),
                            who: "用户".into(),
                        });
                        prio += 1;
                    }
                }
                if g.loss_pct >= 2.0 {
                    s.push(Suggestion {
                        priority: prio,
                        title: "无线重传/丢包排查".into(),
                        detail: "先看信号强度与遮挡，再试固定信道 149 + 80MHz；仍丢包考虑换 USB 网卡或靠近 AP。".into(),
                        risk: "低".into(),
                        rollback: "恢复原路由器设置".into(),
                        who: "用户".into(),
                    });
                    prio += 1;
                }
            }
        }
    }

    // 大包
    if let Some(b) = big {
        let abnormal = b.recv == 0 || b.loss_pct > 0.0 || (b.recv > 0 && b.max > 50.0);
        if abnormal {
            score -= 15;
            f.push(Finding {
                level: "warn".into(),
                title: "1472B 不分片大包异常".into(),
                evidence: if b.recv == 0 {
                    format!("{}", b.error)
                } else {
                    format!("大包 avg {:.1}ms / max {:.1}ms / 丢包 {:.1}%（小包正常大包不正常 → MTU 或隧道/重传问题）", b.avg, b.max, b.loss_pct)
                },
            });
            s.push(Suggestion {
                priority: prio,
                title: "检查 MTU / 隧道封装".into(),
                detail: "大包异常且开着 VPN/TUN 时，多与 MTU、隧道封装或分片有关；可先关闭 VPN 复测，或把 MTU 调到 1400 左右。".into(),
                risk: "调 MTU 可能让个别站点访问异常".into(),
                rollback: "改回原 MTU（1500 或路由器下发的值）".into(),
                who: "用户".into(),
            });
            prio += 1;
        } else {
            f.push(Finding {
                level: "ok".into(),
                title: "大包正常".into(),
                evidence: format!("1472B 大包 avg {:.1}ms / max {:.1}ms / 丢包 {:.1}%", b.avg, b.max, b.loss_pct),
            });
        }
    }

    // 外网
    if let Some(n) = net {
        if n.recv > 0 {
            if gw_good && n.avg > 30.0 && n.max > 80.0 {
                score -= 10;
                f.push(Finding {
                    level: "warn".into(),
                    title: "外网比网关慢很多（上层问题）".into(),
                    evidence: format!("外网 avg {:.1}ms / max {:.1}ms，而网关正常 → 宽带、代理或 DNS 问题，别改 Wi-Fi 信道", n.avg, n.max),
                });
                s.push(Suggestion {
                    priority: prio,
                    title: "排查宽带 / 代理 / TUN".into(),
                    detail: "网关稳定、外网抖：先看是否开着 VPN 或全局代理（规则分流优于全局 TUN），再测宽带本身。".into(),
                    risk: "低".into(),
                    rollback: "恢复原网络设置".into(),
                    who: "用户".into(),
                });
                prio += 1;
            } else {
                f.push(Finding {
                    level: "ok".into(),
                    title: "外网延迟正常".into(),
                    evidence: format!("{} avg {:.1}ms / max {:.1}ms / 丢包 {:.1}%", n.host, n.avg, n.max, n.loss_pct),
                });
            }
        } else {
            f.push(Finding {
                level: "warn".into(),
                title: "外网 ping 不通".into(),
                evidence: format!("{}：{}（可能被目标屏蔽 ICMP，不代表断网）", n.host, n.error),
            });
        }
    }

    // VPN / TUN
    if !env.vpn.is_empty() || env.iface.starts_with("utun") || env.iface.to_lowercase().starts_with("tun") {
        let names = if !env.vpn.is_empty() { env.vpn.join(", ") } else { env.iface.clone() };
        score -= 10;
        f.push(Finding {
            level: "warn".into(),
            title: "检测到 VPN / TUN 虚拟接口".into(),
            evidence: format!("接口：{names}{}", if env.iface.starts_with("utun") || env.iface.to_lowercase().starts_with("tun") { "（默认路由已走 VPN）" } else { "" }),
        });
        s.push(Suggestion {
            priority: prio,
            title: "复测时暂时关闭 VPN / 加速器".into(),
            detail: "确认延迟问题是否来自代理层；长期建议改为规则分流而非全局 TUN。".into(),
            risk: "关闭期间直连，部分站点可能不可达".into(),
            rollback: "重新开启 VPN 即可".into(),
            who: "用户".into(),
        });
        prio += 1;
    }

    // 近场互传（macOS AWDL / Windows Wi-Fi Direct）
    if env.awdl {
        f.push(Finding {
            level: "warn".into(),
            title: "AWDL（AirDrop / 接力）处于 active".into(),
            evidence: "awdl0 处于 active：隔空投送/接力/隔空播放会周期性离频".into(),
        });
        s.push(Suggestion {
            priority: prio,
            title: "关闭隔空投送 / 接力 / 隔空播放接收器".into(),
            detail: "「控制中心 → 隔空投送 → 关闭接收」；「系统设置 → 通用 → 隔空投送与接力」关掉接力与隔空播放接收器。更彻底：sudo ifconfig awdl0 down（不替用户执行，副作用是 AirDrop/接力/通用剪贴板/随航/Apple Watch 解锁失效，系统可能自动拉起，重启恢复）。".into(),
            risk: "AirDrop、接力、通用剪贴板、随航失效".into(),
            rollback: "重新打开开关，或 sudo ifconfig awdl0 up / 重启".into(),
            who: "用户".into(),
        });
        prio += 1;
    }
    if env.wifi_direct {
        f.push(Finding {
            level: "warn".into(),
            title: "Wi-Fi Direct 虚拟网卡处于工作状态".into(),
            evidence: "Windows 附近共享 / 投影到此电脑 / Phone Link 会用到 Wi-Fi Direct，导致周期性离频".into(),
        });
        s.push(Suggestion {
            priority: prio,
            title: "关闭附近共享 / 投影到此电脑".into(),
            detail: "设置 → 系统 → 附近共享：关；投影到此电脑：始终关闭；不需要时退出 Phone Link。".into(),
            risk: "附近共享与无线投屏不可用".into(),
            rollback: "重新打开对应开关".into(),
            who: "用户".into(),
        });
        prio += 1;
    }

    // DNS
    let slow: Vec<&DnsResult> = dns.iter().filter(|d| d.error.is_empty() && d.ms > 200.0).collect();
    if let Some(d) = slow.first() {
        score -= 5;
        f.push(Finding {
            level: "warn".into(),
            title: "DNS 解析偏慢".into(),
            evidence: format!("{} 解析 {:.0}ms（解析慢不等于无线卡）", d.domain, d.ms),
        });
        s.push(Suggestion {
            priority: prio,
            title: "更换 DNS".into(),
            detail: "DNS 只影响「打开网页的第一下」；可换运营商 DNS 或可信公共 DNS（如 223.5.5.5）。".into(),
            risk: "低".into(),
            rollback: "改回自动获取 DNS".into(),
            who: "用户".into(),
        });
    }

    // 通用建议（始终给出）
    s.push(Suggestion {
        priority: prio,
        title: "改完复测：同设备、同位置、同命令".into(),
        detail: "一次只改一个变量，改完回到本页再测一次，对比 max / stddev / 尖峰次数；没有改善就回滚换下一个假设。".into(),
        risk: "无".into(),
        rollback: "无".into(),
        who: "用户".into(),
    });

    (f, s, score.clamp(0, 100) as u32)
}

// ---------------------------------------------------------------- 入口

fn now_string() -> String {
    let secs = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0);
    // 仅用于界面显示时间戳（毫秒精度不重要，本地时间由前端再格式化）
    format!("{secs}")
}

#[tauri::command]
pub fn wifi_diagnose() -> WifiReport {
    #[cfg(target_os = "android")]
    let env = android_env();
    #[cfg(not(target_os = "android"))]
    let env = collect_env();

    let gw_host = if env.gateway.is_empty() { String::new() } else { env.gateway.clone() };
    let interval: u32 = if cfg!(target_os = "windows") { 1000 } else { 200 };
    let gw_count: u32 = if cfg!(target_os = "windows") { 20 } else { 40 };
    let domains = ["www.baidu.com", "www.apple.com"];

    let gw_res = std::thread::scope(|sc| {
        let t_gw = {
            let gw = gw_host.clone();
            sc.spawn(move || {
                if gw.is_empty() {
                    None
                } else {
                    Some(ping_stats(&gw, "网关（无线最后一跳）", gw_count, interval, None, false))
                }
            })
        };
        let t_big = {
            let gw = gw_host.clone();
            sc.spawn(move || {
                if gw.is_empty() {
                    None
                } else {
                    Some(ping_stats(&gw, "1472B 不分片大包", 10, interval, Some(1472), true))
                }
            })
        };
        let t_net = sc.spawn(move || Some(ping_stats("223.5.5.5", "外网 223.5.5.5", 8, interval, None, false)));
        let t_dns = sc.spawn(move || domains.iter().map(|d| dns_bench(d)).collect::<Vec<DnsResult>>());
        let gw_res = t_gw.join().unwrap_or(None);
        let big_res = t_big.join().unwrap_or(None);
        let net_res = t_net.join().unwrap_or(None);
        let dns_res = t_dns.join().unwrap_or_default();
        (gw_res, big_res, net_res, dns_res)
    });

    let (gateway_ping, big_ping, internet_ping, dns) = gw_res;
    let (findings, suggestions, score) = analyze(&env, &gateway_ping, &big_ping, &internet_ping, &dns);

    WifiReport {
        generated_at: now_string(),
        env,
        gateway_ping,
        big_ping,
        internet_ping,
        dns,
        findings,
        suggestions,
        score,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parse_channel_works() {
        assert_eq!(parse_channel("161 (5GHz, 80MHz)"), (Some(161), "5GHz".to_string(), Some(80)));
        assert_eq!(parse_channel("6 (2GHz, 20MHz)"), (Some(6), "2GHz".to_string(), Some(20)));
    }

    #[test]
    fn parse_signal_noise_works() {
        assert_eq!(parse_signal_noise("-57 dBm / -84 dBm"), (Some(-57), Some(-84)));
    }

    #[test]
    fn report_smoke() {
        let r = wifi_diagnose();
        println!("{}", serde_json::to_string_pretty(&r).unwrap_or_default());
        assert!(r.score <= 100);
    }
}
