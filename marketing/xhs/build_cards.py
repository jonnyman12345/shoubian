#!/usr/bin/env python3
"""Generate Xiaohongshu (3:4, 1080x1440) promo cards for 手边 from app screenshots."""
import os, subprocess, pathlib

BASE = pathlib.Path(__file__).resolve().parent
ASSETS = BASE / "assets"
OUT = BASE / "cards"
OUT.mkdir(exist_ok=True)
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

CSS = """
* { box-sizing: border-box; margin: 0; padding: 0; }
html, body { width: 1080px; height: 1440px; overflow: hidden; }
body {
  font-family: "PingFang SC", "Hiragino Sans GB", "Heiti SC", sans-serif;
  color: #1D1D1F; background: #F7F4EF; position: relative;
}
.page { position: relative; width: 1080px; height: 1440px; padding: 64px 64px 58px; overflow: hidden;
        background: linear-gradient(160deg, #FBF9F5 0%, #F4F1EA 55%, #EEF3F8 100%); }
.blob { position: absolute; border-radius: 50%; filter: blur(2px); opacity: .55; }
.b1 { width: 520px; height: 520px; right: -190px; top: -170px; background: radial-gradient(circle at 35% 35%, #CFE4FF, #EAF3FF 70%); }
.b2 { width: 460px; height: 460px; left: -190px; bottom: -150px; background: radial-gradient(circle at 60% 40%, #DFF3E8, #F0FAF5 70%); }
.b3 { width: 300px; height: 300px; right: 40px; bottom: 40px; background: radial-gradient(circle at 50% 50%, #FFE9C7, #FFF8EC 70%); opacity: .45; }
.content { position: relative; z-index: 2; height: 100%; display: flex; flex-direction: column; }

.brandbar { display: flex; align-items: center; gap: 16px; margin-bottom: 30px; }
.appicon { width: 66px; height: 66px; border-radius: 16px; background: linear-gradient(160deg, #3B9BFF, #0071E3);
           color: #fff; font-size: 38px; font-weight: 900; display: flex; align-items: center; justify-content: center;
           box-shadow: 0 10px 24px rgba(0,113,227,.28); letter-spacing: -2px; }
.brand { font-size: 36px; font-weight: 900; letter-spacing: .02em; }
.brand small { display: block; font-size: 18px; font-weight: 600; color: #8A8A8F; letter-spacing: .16em; margin-top: 2px; }
.pill { margin-left: auto; font-size: 22px; font-weight: 700; color: #0071E3; background: #E8F2FF;
        border: 1.5px solid #BBD9FF; padding: 10px 22px; border-radius: 999px; }
.pill.green { color: #0E7A48; background: #E4F6EC; border-color: #BCE6D0; }

.kicker { font-size: 25px; font-weight: 800; color: #0071E3; letter-spacing: .08em; margin-bottom: 14px; }
h1 { font-size: 82px; line-height: 1.12; font-weight: 900; letter-spacing: -1.5px; }
h1 .hl { background: linear-gradient(transparent 60%, #FFDA62 60%); padding: 0 6px; }
h1 .blue { color: #0071E3; }
.sub { font-size: 30px; line-height: 1.55; color: #55555A; font-weight: 500; margin-top: 18px; }
.sub b { color: #1D1D1F; font-weight: 800; }

.win { border-radius: 18px; overflow: hidden; background: #fff;
       box-shadow: 0 34px 70px rgba(30,30,40,.22), 0 4px 14px rgba(30,30,40,.10);
       border: 1px solid rgba(20,20,30,.10); }
.win img { display: block; width: 100%; height: auto; }

.chips { display: grid; grid-template-columns: repeat(3, 1fr); gap: 11px; }
.chip { display: inline-flex; align-items: center; justify-content: center; gap: 8px; font-size: 21px; font-weight: 700; color: #2C2C2E;
        background: #FFFFFF; border: 1.5px solid rgba(0,0,0,.07); border-radius: 999px; padding: 11px 20px;
        box-shadow: 0 4px 12px rgba(0,0,0,.05); }
.dot { width: 12px; height: 12px; border-radius: 50%; }

.foot { margin-top: auto; display: flex; align-items: center; justify-content: space-between;
        font-size: 22px; color: #6E6E73; font-weight: 600; padding-top: 22px; border-top: 1.5px dashed rgba(0,0,0,.12); }
.foot .url { color: #0071E3; font-weight: 800; }

.grid2 { display: grid; grid-template-columns: 1fr 1fr; gap: 14px 22px; margin-top: 26px; }
.item { display: flex; gap: 14px; align-items: flex-start; background: rgba(255,255,255,.78);
        border: 1.5px solid rgba(0,0,0,.06); border-radius: 18px; padding: 16px 18px; }
.ico { width: 48px; height: 48px; border-radius: 13px; display: flex; align-items: center; justify-content: center;
       font-size: 25px; flex: 0 0 auto; }
.item h3 { font-size: 25px; font-weight: 800; line-height: 1.25; }
.item p { font-size: 18px; color: #6E6E73; margin-top: 4px; line-height: 1.4; font-weight: 500; }
.bullets { margin-top: 22px; display: grid; gap: 13px; }
.bullet { display: flex; align-items: flex-start; gap: 12px; font-size: 25px; font-weight: 600; color: #2C2C2E; line-height: 1.4; }
.bullet .tick { flex: 0 0 auto; width: 30px; height: 30px; border-radius: 50%; background: #0071E3; color: #fff;
                font-size: 18px; font-weight: 900; display: flex; align-items: center; justify-content: center; margin-top: 3px; }
.bullet b { font-weight: 900; }
.stack { position: relative; }
.shot-a { transform: rotate(-1.6deg); }
.shot-b { position: absolute; right: -8px; bottom: -34px; width: 47%; transform: rotate(2.2deg); }
.tag { position: absolute; background: #1D1D1F; color: #fff; font-size: 21px; font-weight: 700;
       padding: 9px 18px; border-radius: 999px; box-shadow: 0 8px 18px rgba(0,0,0,.18); }
.tag.yellow { background: #FFD84D; color: #1D1D1F; }
.num { position: absolute; right: 64px; top: 52px; font-size: 150px; font-weight: 900; color: rgba(0,113,227,.08); letter-spacing: -6px; }
.steps { margin-top: 26px; display: grid; gap: 16px; }
.step { display: flex; gap: 16px; align-items: flex-start; }
.step .n { flex: 0 0 auto; width: 46px; height: 46px; border-radius: 50%; background: #0071E3; color: #fff;
           display: flex; align-items: center; justify-content: center; font-size: 24px; font-weight: 900; }
.step h3 { font-size: 28px; font-weight: 800; line-height: 1.3; }
.step p { font-size: 20px; color: #6E6E73; margin-top: 4px; line-height: 1.45; word-break: break-all; }
.bigurl { margin-top: 26px; background: #1D1D1F; color: #fff; border-radius: 20px; padding: 26px 30px; }
.bigurl small { display: block; font-size: 19px; color: #A1A1A6; letter-spacing: .06em; margin-bottom: 8px; }
.bigurl div { font-size: 38px; font-weight: 800; color: #7FC4FF; word-break: break-all; line-height: 1.25; }
.note { margin-top: 22px; background: rgba(255,255,255,.8); border: 1.5px solid rgba(0,0,0,.07); border-radius: 18px;
        padding: 20px 24px; font-size: 20px; color: #55555A; line-height: 1.6; }
.note b { color: #1D1D1F; }
"""

BRAND = """
<div class="brandbar">
  <div class="appicon">手</div>
  <div class="brand">手边<small>SHOUBIAN</small></div>
  <div class="pill">免费 macOS 工具</div>
</div>
"""

def page(body, extra_css=""):
    return f"""<!doctype html><html><head><meta charset="utf-8"><style>{CSS}\n{extra_css}</style></head>
<body><div class="page"><div class="blob b1"></div><div class="blob b2"></div><div class="blob b3"></div>
<div class="content">{body}</div></div></body></html>"""

cards = {}

# 01 — cover
cards["01-cover"] = page(f"""
<div class="brandbar" style="margin-bottom:34px">
  <div class="appicon" style="width:84px;height:84px;font-size:48px;border-radius:20px">手</div>
  <div class="brand" style="font-size:46px">手边<small style="font-size:20px">MAC 效率工具箱</small></div>
  <div class="pill green">免费 · 本地处理</div>
</div>
<h1 style="margin-top:8px">一个 App<br>搞定<span class="hl">办公小事</span></h1>
<div class="sub" style="font-size:28px">OFD 直接看 · 图片转 PDF · 证件照排版<br><b>快递查询 · 压缩解压 · 视频下载</b></div>
<div style="position:relative;margin-top:30px">
  <div class="win shot-a"><img src="file://{ASSETS}/home.png"></div>
</div>
<div class="chips" style="margin-top:26px">
  <span class="chip"><i class="dot" style="background:#0071E3"></i>OFD 阅读打印</span>
  <span class="chip"><i class="dot" style="background:#159957"></i>图片转 PDF</span>
  <span class="chip"><i class="dot" style="background:#7C4DFF"></i>证件照 47 规格</span>
  <span class="chip"><i class="dot" style="background:#FF8A00"></i>快递查询</span>
  <span class="chip"><i class="dot" style="background:#0B8FA3"></i>压缩解压</span>
  <span class="chip"><i class="dot" style="background:#E13A55"></i>视频下载</span>
</div>
<div class="foot"><span>敏感文件只在本机处理，不上传</span><span class="url">GitHub 搜 jonnyman12345/shoubian</span></div>
""", ".foot{margin-top:24px}")

# 02 — overview
cards["02-overview"] = page(f"""
{BRAND}
<div class="num">01</div>
<div class="kicker">一个窗口 · 常用工具</div>
<h1 style="font-size:72px">我把一堆小软件<br>合并成了<span class="blue">一个 App</span></h1>
<div class="win" style="margin-top:24px;box-shadow:0 26px 54px rgba(30,30,40,.18)">
  <img src="file://{ASSETS}/home.png">
</div>
<div class="grid2" style="margin-top:22px">
  <div class="item"><div class="ico" style="background:#E7F2FF;color:#0071E3">📄</div><div><h3>OFD 阅读 / 打印</h3><p>OFD 公文、电子发票直接打开，转 PDF 打印</p></div></div>
  <div class="item"><div class="ico" style="background:#E8F7EF;color:#159957">🖼️</div><div><h3>图片转 PDF</h3><p>多张图排序合成一份 PDF，可调页边距</p></div></div>
  <div class="item"><div class="ico" style="background:#F0EAFF;color:#7C4DFF">🪪</div><div><h3>证件照</h3><p>全球 47 种签证规格，自动抠图换底</p></div></div>
  <div class="item"><div class="ico" style="background:#FFF1E1;color:#FF8A00">🚚</div><div><h3>快递查询</h3><p>输入单号，自动识别快递公司看轨迹</p></div></div>
  <div class="item"><div class="ico" style="background:#E4F6F9;color:#0B8FA3">🗜️</div><div><h3>压缩解压</h3><p>ZIP / 7Z / RAR / TAR / ISO 等全格式</p></div></div>
  <div class="item"><div class="ico" style="background:#FFE9EE;color:#E13A55">⬇️</div><div><h3>视频下载</h3><p>粘贴链接选清晰度，小红书 / YouTube 等</p></div></div>
</div>
<div class="foot"><span>一个窗口 · 拖拽即用 · 最近使用自动记录</span><span class="url">macOS 14+ · Apple 芯片</span></div>
""")

# 03 — idphoto
cards["03-idphoto"] = page(f"""
{BRAND}
<div class="num">02</div>
<div class="kicker">证件照 · 6 寸相纸排版</div>
<h1 style="font-size:70px">47 种签证规格<br><span class="hl">一键排版</span>去打印店</h1>
<div class="sub">自动抠图换白 / 蓝 / 红底，6 寸相纸排 8 张一寸或 4 张二寸，带裁切线导出 JPG / PDF</div>
<div class="stack" style="margin-top:26px">
  <div class="win shot-a" style="width:88%"><img src="file://{ASSETS}/idphoto.png"></div>
  <div class="win shot-b"><img src="file://{ASSETS}/idphoto-sheet.png"></div>
</div>
<div class="bullets" style="margin-top:54px">
  <div class="bullet"><span class="tick">✓</span><span><b>中国证件 / 各国签证</b>：一寸二寸、护照、社保卡、申根、美签 2×2、日韩澳新等 47 种</span></div>
  <div class="bullet"><span class="tick">✓</span><span><b>人脸自动构图</b>：按规格缩放居中，右侧滑块可微调</span></div>
  <div class="bullet"><span class="tick">✓</span><span><b>排版打印</b>：6 寸（4R 102×152mm）300 DPI，JPG / PDF 直接送印</span></div>
</div>
<div class="foot"><span>不用再跑照相馆 · 家里打印机就能出</span><span class="url">手边 0.8.1</span></div>
""")

# 04 — archive + video
cards["04-archive-video"] = page(f"""
{BRAND}
<div class="num">03</div>
<div class="kicker">压缩解压 · 视频下载</div>
<h1 style="font-size:70px">解压<span class="blue">全格式</span><br>下载视频<span class="hl">选清晰度</span></h1>
<div class="sub" style="font-size:28px">不装 WinRAR、不装下载器：内置 7-Zip 与 yt-dlp，本机直接处理</div>
<div class="stack" style="margin-top:26px">
  <div class="win shot-a" style="width:88%"><img src="file://{ASSETS}/archive-compress.png"></div>
  <div class="win shot-b"><img src="file://{ASSETS}/video.png"></div>
</div>
<div class="bullets" style="margin-top:54px">
  <div class="bullet"><span class="tick">✓</span><span><b>压缩</b>：ZIP / 7Z / TAR / TAR.GZ / TAR.BZ2 / TAR.XZ，拖入文件即可</span></div>
  <div class="bullet"><span class="tick">✓</span><span><b>解压</b>：ZIP / RAR / 7Z / TAR / GZ / BZ2 / XZ / ISO / DMG 等</span></div>
  <div class="bullet"><span class="tick">✓</span><span><b>视频</b>：小红书、YouTube 等 1000+ 网站；最佳 / 1080p / 720p / 仅音频</span></div>
</div>
<div class="foot"><span>下载平台原始视频流，不带平台叠加水印</span><span class="url">注意版权 · 仅存有权保存的内容</span></div>
""")

# 05 — ofd + parcel + images
cards["05-ofd-parcel"] = page(f"""
{BRAND}
<div class="num">04</div>
<div class="kicker">图片转 PDF · 快递查询 · OFD 阅读</div>
<h1 style="font-size:68px"><span class="blue">OFD</span> 公文直接能看<br>图片快递也<span class="hl">顺手办</span></h1>
<div class="sub" style="font-size:28px">OFD 公文 / 发票直接看、直接打印；多张图片合 PDF；快递单号自动识别看轨迹</div>
<div class="stack" style="margin-top:26px">
  <div class="win shot-a" style="width:88%"><img src="file://{ASSETS}/images-to-pdf.png"></div>
  <div class="win shot-b"><img src="file://{ASSETS}/parcel.png"></div>
</div>
<div class="bullets" style="margin-top:54px">
  <div class="bullet"><span class="tick">✓</span><span><b>OFD 阅读 / 打印</b>：转 PDF 保真渲染，中文完整不漏字</span></div>
  <div class="bullet"><span class="tick">✓</span><span><b>图片转 PDF</b>：多张照片 / 扫描件排序合成，纸张大小可选</span></div>
  <div class="bullet"><span class="tick">✓</span><span><b>快递查询</b>：顺丰 / 圆通 / 中通等自动识别，时间轴看物流</span></div>
</div>
<div class="foot"><span>最近使用记录保存在本机</span><span class="url">一屏搞定日常办公</span></div>
""")

# 06 — how to get
cards["06-get"] = page(f"""
{BRAND}
<div class="num">05</div>
<div class="kicker">怎么获取</div>
<h1 style="font-size:76px">GitHub 免费下<br><span class="hl">30 秒</span>装好</h1>
<div class="steps">
  <div class="step"><div class="n">1</div><div><h3>打开 GitHub 仓库</h3><p>github.com/jonnyman12345/shoubian</p></div></div>
  <div class="step"><div class="n">2</div><div><h3>Releases 下载最新版</h3><p>Shoubian-0.8.1-arm64.dmg（约 119 MB）</p></div></div>
  <div class="step"><div class="n">3</div><div><h3>拖进「应用程序」，首次右键 → 打开</h3><p>ad-hoc 签名，若被 Gatekeeper 拦住，右键打开即可</p></div></div>
</div>
<div class="bigurl"><small>GITHUB 仓库</small><div>github.com/jonnyman12345/shoubian</div></div>
<div class="note"><b>运行要求：</b>macOS 14+ · Apple 芯片（M1 / M2 / M3 / M4 / M5）<br>
<b>隐私：</b>OFD、图片、证件照、压缩解压全部本机处理；快递查询仅发送单号；视频下载需访问对应平台。<br>
<b>说明：</b>免费使用；下载视频请遵守版权与平台条款，只保存你有权保存的内容。</div>
<div class="foot"><span>觉得好用的话，给个 Star 或评论告诉我</span><span class="url">手边 · 常用工具合集</span></div>
""")


def render(name, html):
    hp = OUT / f"{name}.html"
    hp.write_text(html, encoding="utf-8")
    png = OUT / f"{name}.png"
    cmd = [CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars",
           "--force-device-scale-factor=1", "--window-size=1080,1440",
           f"--screenshot={png}", f"file://{hp}"]
    subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    print(name, png.exists(), png.stat().st_size if png.exists() else 0)

for n, html in cards.items():
    render(n, html)
