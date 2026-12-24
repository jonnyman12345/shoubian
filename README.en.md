# Shoubian (手边)

[English](README.en.md) | [简体中文](README.md)

A native SwiftUI toolbox for macOS (Apple silicon, macOS 14+). Current tools: **OFD reader / printing**, **Images to PDF**, **ID photo**, **Parcel tracking**, **Archive compress / extract**, **Video download**, **Video cutter**, **Meeting notes**, **Markdown editor**, **Currency converter**, **System info**, **System Optimize**, **Calculator**, **Calendar**, **Health Assistant**, **E-Books**, **PDF tools**, **OCR**, **Image convert**, **Color picker**, **QR code**, **Batch rename**. Files are processed locally; parcel tracking sends only the tracking number to Kuaidi100 / ApiZero; currency conversion makes a network request for live rates; Video cutter uses the local ffmpeg; Meeting notes transcribes locally with Whisper and translates online; Health Assistant sends uploaded reports and questions to the medical model API; E-Books talks to Z-Library through the bundled zlib CLI and requires your own account.

## Download

**Files are downloaded through mirrors only** (in-app updates also use mirrors only, never GitHub direct):
- Mirror 1 (gh-proxy.org): https://gh-proxy.org/https://github.com/jonnyman12345/shoubian/releases/download/v0.31.0/Shoubian-0.31.0-arm64.dmg
- Mirror 2 (ghproxy.net): https://ghproxy.net/https://github.com/jonnyman12345/shoubian/releases/download/v0.31.0/Shoubian-0.31.0-arm64.dmg
- Release notes (view only, not for downloading): https://github.com/jonnyman12345/shoubian/releases

> Mirror usage: prepend the mirror prefix directly to the original GitHub URL. Mirrors only accelerate Release downloads and repository clones; GitHub web pages and Issues still need a proxy.

![Home](docs/screenshots/home.png)


## Automatic updates

- Checks for updates on every launch (enabled by default; offers a prompt with release notes and **Later / Download & Install**), or manually from Settings → Check for Updates / menu **Shoubian → Check for Updates…**
- Update source: latest GitHub Release in `jonnyman12345/shoubian`; compares version tags and downloads the `arm64.dmg` asset
- Verifies the GitHub SHA-256 digest, mounts the DMG with `hdiutil`, copies the new app, quits, replaces the old app and relaunches
- Shows an orange dot near Settings when an update is available
- **Closes the old instance reliably**: the install script waits for the old process to exit, and terminates it after 4 seconds if it is stuck, then opens the new version
- **Mirror-only file downloads**: version lookup tries the `gh-proxy.org` mirror API first; DMG downloads use only the mirrors `gh-proxy.org` → `ghproxy.net`. If both mirrors fail, the app reports an error and never falls back to GitHub direct. The Settings link **Download via mirror in browser** also opens the mirror URL
- **Handles HTTP 403**: if the unauthenticated GitHub API is rate-limited, falls back to the public `releases/latest` page and `expanded_assets` HTML (no API limit)

![Auto update](docs/screenshots/auto-update.png)

## Interface language (English / 简体中文)

- Follows the system language on first launch; every UI element is available in both Chinese and English
- Settings → Language → **简体中文 / English**; switching languages relaunches the app
- All tool pages, navigation, home, settings, dynamic status and error messages are localized
- Remaining Chinese is limited to external data / user content (parcel carrier traces, file names, sample Markdown text)

![English home](docs/screenshots/english-home.png)
![English settings](docs/screenshots/english-settings.png)
![English video cutter](docs/screenshots/english-video-cut.png)

## Features

### OFD reader

- Open electronic invoices / OFD documents by selecting or dropping a `.ofd` file
- Built-in converter turns OFD into PDF; rendered with PDFKit, with page thumbnails and a main page viewer
- Floating toolbar: zoom out, zoom ratio, zoom in, fit width, rotate, previous page, page number, next page
- Printing through the macOS system print panel
- Recent files are remembered

![ofd.png](docs/screenshots/ofd.png)

### Images to PDF

- Drop images or a whole folder, or choose files (JPG / PNG / HEIC / TIFF / GIF / BMP / WebP)
- Shows real thumbnails, file names, resolutions and sizes
- Reorder with drag handles; rotate left / right; remove; add more
- Output settings: page size A4 / Letter / image size, orientation auto / portrait / landscape, fit / crop / original size, margins none / small / medium, images per page 1 / 2 / 3, output name, destination and reveal in Finder
- Generates in the background with progress

![images-to-pdf.png](docs/screenshots/images-to-pdf.png)

### ID photo

- Drop or choose a frontal portrait; detects the face and separates the subject
- **Automatic background removal and replacement**: Vision foreground instance mask + CoreImage compositing; white / blue / red backgrounds; optional keep-original-background switch
- **Automatic framing** based on the largest face, with zoom / horizontal / vertical sliders and a one-click auto-align button
- **47 standard photo specifications** grouped by region (China, Asia, Europe, Americas, Oceania, Middle East & Africa), each with notes and 300 DPI pixel dimensions
- Exports JPG (quality 0.95) or PNG with 300 DPI metadata; saves to `~/Downloads` by default and records recent files


#### Sheet layout and printing (6-inch photo paper)

- **Layouts**: 8 × 1-inch (2 × 4, 25×35 mm), 4 × 2-inch (2 × 2, 35×49 mm), or automatic layout for the currently selected specification
- Automatic layout compares portrait 102×152 mm and landscape 152×102 mm, chooses the grid with the most photos (portrait wins ties), and centers them with 2 mm gaps at 300 DPI
- Optional cut lines along every photo edge
- Export JPG (1205 × 1795 px, 300 DPI) or PDF (102 × 152 mm page with 300 DPI images)
- Prints through the system print panel, defaulting to 6-inch paper, 100% scale, borderless, centered

![idphoto.png](docs/screenshots/idphoto.png)

![ID photo sheet](docs/screenshots/idphoto-sheet.png)
![Japan visa automatic sheet](docs/screenshots/idphoto-sheet-jp.jpg)

### Parcel tracking

- Enter or paste a tracking number; auto-detects the carrier (with cookie warm-up and prefix fallback), or choose manually
- Optional last four digits of the phone number for privacy-waybill carriers such as SF Express, ZTO and J&T
- Domestic and international carriers: SF, ZTO, YTO, STO, Yunda, EMS, China Post, JD Logistics, J&T, Deppon, Best, TTK, ZJS; DHL, UPS, FedEx, USPS, TNT, Australia Post, International Post
- Timeline highlights the newest event with time, location and courier detail; status labels include delivered, out for delivery, in transit, collected, exception, returned and rejected
- Refresh, copy tracking info, copy tracking number; recent history (local, up to 12 items) and home-page recents
- Primary source: Kuaidi100 public query API (no key, direct connection, cookie warm-up); falls back to ApiZero `v1.apizero.cn/api/express` (free tier supports YTO / STO / SF / ZTO / J&T / Yunda) when Kuaidi100 returns no result or is rate-limited
- Correctly treats Kuaidi100's `state=3 + 查无结果` response as not found instead of “delivered”

![parcel.png](docs/screenshots/parcel.png)

### Archive compress / extract

Built-in 7-Zip engine (`vendor/7zip/7zz` 23.01 arm64); completely local:

- **Compress**: drop files or folders (directory structure preserved), choose ZIP / 7Z / TAR / TAR.GZ / TAR.BZ2 / TAR.XZ; change name and destination; reveal in Finder
- **Extract**: drop or choose an archive; shows format, size and entry list (up to 200 preview rows); default destination is a same-named folder next to the archive (`(2)` suffix on conflict)
- Supported extraction formats: ZIP / RAR / RAR5 / 7Z / TAR / GZ / TGZ / BZ2 / XZ / ISO / CAB / DMG / WIM / LZH / XAR / CPIO and other 7-Zip formats; encrypted archives prompt for a password
- Dropping an archive anywhere in the app jumps to extraction; dropping regular files on the archive page adds them to the compress list

![archive-compress.png](docs/screenshots/archive-compress.png)
![archive-extract.png](docs/screenshots/archive-extract.png)

### Video download

Built-in yt-dlp (`vendor/ytdlp/yt-dlp` 2026.12.12); paste a link to fetch the original platform video stream (no platform watermark):

- **Platforms**: YouTube, Xiaohongshu, Douyin, TikTok, Bilibili, Weibo, Instagram, X, Facebook, Vimeo and 1000+ sites supported by yt-dlp
- **Share text**: paste an entire share message; the URL is extracted and short links are expanded
  - Douyin `v.douyin.com/...` is expanded and normalized to `www.douyin.com/video/<id>`, then resolved through the built-in `ttwid + x-tt-argus` detail channel without cookies; falls back to yt-dlp (with optional browser cookies) if the API changes
  - Xiaohongshu `xhslink.com/...` is expanded while preserving `xsec_token`; some notes still require browser cookies
- **Quality**: best (auto-merge), 1080p, 720p, 480p, 360p, audio only (M4A), depending on the source formats
- Shows title, platform, author, duration, URL and thumbnail before download; live progress and cancel
- Merging audio/video needs system **ffmpeg** (looked up in `/opt/homebrew/bin`, `/usr/local/bin`, `/usr/bin`); without ffmpeg it falls back to single-file formats
- Uses the macOS system proxy by default (editable in the right rail)
- Optional browser cookies from Chrome / Safari / Edge / Firefox / Brave (may prompt for Keychain access)
- Reveals completed downloads in Finder and records recent files

> Only download public content you have the right to save. DRM, paid and private content is not supported; respect platform terms and copyright.

![video.png](docs/screenshots/video.png)

### Markdown editor

Open or create `.md` files, edit source on the left and preview on the right; export a PDF or an editable Word document:

- **Editing**: monospaced source editor; Edit / Split / Preview modes; new, open, save (asks for destination on first save); word/line count and unsaved indicator
- **Preview**: native SwiftUI rendering (no WebKit) — headings, **bold**, *italic*, ~~strikethrough~~, `inline code`, code blocks, unordered / ordered / task lists, blockquotes, tables, horizontal rules and links
- **Export PDF**: A4 pagination via CoreGraphics + CoreText, preserving heading rules, code block backgrounds, blockquotes and table grids
- **Export Word**: standard `.docx` OOXML with Heading 1–6 styles, lists, quotes, code blocks and tables, editable in Word / Pages
- Drops `.md` / `.markdown` / `.txt` files into the editor and records recents
- Parsing and export run locally

![markdown.png](docs/screenshots/markdown.png)

### Currency converter

Enter an amount and pick currencies to convert using live exchange rates:

- **Live rates**: ExchangeRate-API covering 166 currencies; refreshes on open and every 15 minutes; retries through the system proxy if direct access fails
- **Conversion**: large amount field, from/to currency menus (common and all currencies, flags and names), one-click swap, forward and reverse rates; quick amounts 100 / 1,000 / 10K / 100K
- **Rate table**: common currencies relative to the current source, click any row to set the target
- **Settings**: 2 / 4 / 6 decimal places, auto refresh, last/next update times, covered currency count, manual refresh
- **Offline cache**: the last rates are stored locally so conversion still works offline
- Rates are for reference only; banks / card networks may apply spreads

![currency.png](docs/screenshots/currency.png)

### Video cutter

Inspired by the open-source project feijian, rewritten in SwiftUI with local ffmpeg / Whisper. Seven operations (subtitle translation needs network):

- **Remove pauses**: decodes 16 kHz mono audio, analyzes 20 ms RMS frames, and sets a silence threshold from speech levels; three presets (steady ≥ 0.8 s, refined 0.25 s, compact 0.15 s); previews estimated duration before running; output `原名_精炼.mp4` with short fades; video and audio are cut together
- **Split**: by fixed duration (default 30 s) or by scene changes (`scene > 0.35`), outputs into `原名_分割` as H.264 MP4
- **Montage**: drop a folder, set target duration, take clips in order or random order, optional mute; output uses the first clip’s resolution (longest edge ≤ 1920) at 30 fps
- **Subtitles**: transcribe the currently loaded video to SRT using the local Whisper model (`mlx_whisper` + `mlx-community/whisper-large-v3-turbo`, ~1.6 GB) when available, otherwise Apple Speech recognition; languages: Chinese / English / Japanese / Korean; translate with an OpenAI-compatible LLM first, fall back to Google → MyMemory; import/edit SRT; burn subtitles as ASS (white text, black outline, bottom center) via libass; output `原名_字幕.mp4`
- **Watermark**: text or image watermark in top-left / top-right / center / bottom-left / bottom-right; text size, white/black, opacity; image width percentage and opacity; output `原名_水印.mp4`
- **Convert**: H.264 MP4, or extract audio to M4A / MP3 (192 kbps)
- **Review**: checks EBU R128 loudness, peaks, sudden loudness changes, leading/trailing silence, black/freeze frames, resolution, bitrate and metadata; verdict “ready to publish / N things to check”; can normalize to -16 LUFS and save a copy
- Drag videos or folders to start; batch support, progress and Stop; outputs go to `~/Downloads/视频快剪/` and never overwrite the source

![video-cut.png](docs/screenshots/video-cut.png)
![video-cut-review.png](docs/screenshots/video-cut-review.png)
![video-cut-subtitle.png](docs/screenshots/video-cut-subtitle.png)
![video-cut-subtitle-translate.png](docs/screenshots/video-cut-subtitle-translate.png)
![video-cut-llm.png](docs/screenshots/video-cut-llm.png)
![video-cut-whisper-setup.png](docs/screenshots/video-cut-whisper-setup.png)
![video-cut-watermark.png](docs/screenshots/video-cut-watermark.png)

### Meeting notes

Turn recordings into text, record live from the microphone, recognize many languages, translate and export Word:

- **Import audio**: MP3 / M4A / WAV / AAC / FLAC / OGG / OPUS / MP4; transcription starts automatically
- **Live microphone recording**: records through AVAudioEngine, converts to 16 kHz PCM, transcribes in 5-second chunks with local Whisper while you speak; optional live translation of each chunk; saves WAV to `~/Downloads/手边会议纪要/录音-*.wav`; requests microphone permission on first use
- **Language recognition**: Auto plus about 100 languages via Whisper large-v3-turbo
- **Local Whisper**: shares `~/.whisper_venv/bin/mlx_whisper` and the `whisper-large-v3-turbo` model with Video cutter; one-click Whisper installer in the right rail if missing; recordings are not uploaded
- **Translation**: 90+ target languages; separate LLM configuration (`shoubian.meeting.llm.*`) with base URL / model / API key / test; LLM first, fallback Google → MyMemory; editable source and translation text
- **Export Word**: `.docx` via `MarkdownDocx`, containing generated time, source, recognition language, translation language, original transcript and translation

![meeting-minutes.png](docs/screenshots/meeting-minutes.png)
![meeting-minutes-en.png](docs/screenshots/meeting-minutes-en.png)

### System info (Stats-inspired live dashboard)

First item under Tools, redesigned after [exelban/stats](https://github.com/exelban/stats), updating in real time and entirely local:

- **CPU**: total usage, per-logical-core bars, 1 / 5 / 15-minute load averages and a live history graph
- **GPU**: utilization, core count, unified memory use and history (from IOAccelerator)
- **Memory**: used / total (Activity Monitor formula: App Memory + wired + compressed), memory pressure, swap and history
- **Disk**: root volume capacity and used / available, plus live read/write rate graphs (IOBlockStorageDriver)
- **Battery**: level, charging state, time to full / empty, plus health, cycle count and temperature when available
- **Sensors / thermal**: macOS thermal state (Normal / Warm / Hot / Overheating), memory pressure, uptime and recorded samples
- **Network info**: active interface, IP/netmask, gateway, DNS, MAC, upload/download throughput graph and cumulative traffic
- **Overview**: host name, chip, GPU, model, cores, macOS version, uptime, load, network details, memory pressure and thermal state
- **History**: keeps up to 90,000 samples with Live / 1h / 6h / 12h / 24h ranges; cards show the last 60 points; refresh interval 1 / 2 / 5 s
- **Right rail**: refresh interval, auto-refresh, refresh now, copy system info (including GPU, disk I/O, battery details and thermal state)
- CLI: `--sysinfo-test` prints CPU / GPU / memory / disk I/O / thermal / network / history and `SYSINFO OK`

**Module detail pages** (click any dashboard card; switch between CPU / GPU / Memory / Disk / Sensors / Network at the top; time ranges Live / 1h / 6h / 12h / 24h):

- **CPU**: usage ring, system/user/idle bar, 1/5/15-minute load, live all/efficiency/performance core frequencies, history graph, per-core bars, top CPU processes
- **GPU**: usage ring, cores/memory/allocated memory, FPS, ANE power, GPU temperature, utilization/memory/FPS graphs
- **Memory**: App / wired / compressed segments, available memory, history graph, memory pressure and pressure history, swap and history, top memory processes (Activity Monitor phys_footprint)
- **Disk**: capacity ring, all mounted volumes, read/write history, details (rates, totals, model, connection, BSD name), SMART (temperature, health, total read/written, power cycles, power-on hours, unsafe shutdowns, media errors via bundled smartctl), top disk processes with read/write rates
- **Sensors / thermal**: thermal state ring, CPU/GPU average temperatures, fan speed, memory pressure, battery temperature and sample count
- **Network**: upload/download rates, latency/jitter, throughput history, connection history grid, details and interface (Wi-Fi standard, security, channel, signal, rate), addresses, top network processes (nettop)

![system-info.png](docs/screenshots/system-info.png)
![system-info-en.png](docs/screenshots/system-info-en.png)
![system-info-cpu.png](docs/screenshots/system-info-cpu.png)
![system-info-disk.png](docs/screenshots/system-info-disk.png)
![system-info-memory.png](docs/screenshots/system-info-memory.png)
![system-info-sensors.png](docs/screenshots/system-info-sensors.png)

### System Optimize

Scans common macOS “System Data” locations and cleans safely (all local), inspired by Pruneo / System Data Unpacked:

- **Scan scope**: app caches, logs, Xcode DerivedData / Archives / iOS DeviceSupport, simulator caches, Homebrew / Gradle / Maven / npm / Yarn / pnpm / uv / pip / Go caches, HuggingFace / Ollama / LM Studio models, Adobe / Final Cut / DaVinci Resolve creative caches, Docker data (protected), large Application Support and sandbox container folders
- **Three safety levels**: Safe (green, rebuilds itself), Review (orange, may contain personal data), Locked (grey, protected or needs a manual command; the app never moves it)
- **Quarantine first**: everything is moved to `~/Library/Application Support/Shoubian/Quarantine` first and kept for 48 hours by default (24 h / 48 h / 7 days / 30 days selectable). Restore in one click from the quarantine section; space is freed only after emptying quarantine or expiry
- **Hard-coded protection**: system files, SSH/GPG keys, Keychain, iCloud Drive, Mail/Messages, Photos library, `.git`, `.env`, Docker.raw and more are never scanned or moved; symlinks and protected paths are re-checked before cleanup
- **List & filters**: size, path, description and badge; filter All / Safe / Review / Locked, search, select safe items, clear selection
- **Confirm & result**: confirm sheet lists all items; result shows quarantined count, size and log, with restore/empty in the quarantine section
- **Media folders skipped**: Music / Photos / TV / Podcasts / MobileSync are skipped to avoid macOS media-library permission prompts
- CLI: `--optimize-test` prints scan totals + `OPTIMIZE OK`; `--optimize-quarantine-test` verifies quarantine, index, restore and protected-path blocking + `QUARANTINE OK`

![system-optimize.png](docs/screenshots/system-optimize.png)

### Calculator

A native light calculator:

- Supports +, −, ×, ÷, decimals, percentages and sign changes, with a live result while typing
- Press **=** to calculate and add to history (last 30 items); click a history item to reuse its result
- Keyboard input works for digits and operators; Backspace deletes, Esc clears
- All calculations are local and offline
- CLI: `--calculator-test`

### Calendar

Month-view calendar:

- Month grid starting on Monday; previous / next month and back to today; click any date for details
- Each date shows its lunar date (初一, 初二…) or festival: New Year's Day, Spring Festival, Lantern Festival, Dragon Boat, Qixi, Mid-Autumn, Double Ninth, Laba, New Year's Eve, Women's Day, Labour Day, Children's Day, National Day and more
- Right panel shows the full date, lunar date, ISO date, weekday, days in month, day of year and week number, with one-click copy
- All calculations are local and offline
- CLI: `--calendar-test`

### E-Books (Z-Library)
Open **E-Books** in the sidebar. It wraps [heartleo/zlib](https://github.com/heartleo/zlib) (v0.0.19, MIT) as a bundled CLI:

- **Sign in**: on open it runs `zlib doctor --json` to find reachable domains and pre-fills the login domain; enter your email and password. The session is stored locally by zlib in `~/.config/zlib`; Shoubian does not save your password
- **Multiple search conditions**: search by title, author, ISBN or DOI; switch between **Books / Articles**; multi-select formats (EPUB / PDF / MOBI / AZW3 / TXT / DJVU / FB2 / RTF / LIT and more), multi-select languages (Chinese / English / Japanese / Korean / French / German / Spanish / Russian and 15 in total), publication year range, exact match, and sort order (Default / Most popular / Best match / Recently added / Title A–Z / Title Z–A / Year / Largest file / Smallest file). Filters re-run the search automatically and can be reset in one click; 20 results per page with cover, authors, year, publisher, format and size
- **Download**: choose a folder (default `~/Downloads/电子书`); runs `zlib download <id:hash> --dir <folder> --json`, shows progress and a completion banner, and can reveal the file in Finder
- **Account**: shows name, email, Premium and today's remaining quota; sign out when needed
- **Notes**: searching and downloading require your own Z-Library account. The session and files stay on this Mac; downloaded content is for personal study only and must comply with local copyright rules
- CLI: `--zlib-test` checks the bundled binary and available domains; `--zlib-test "dune"` verifies search (when signed in) and prints the first 3 books

![E-Books](docs/screenshots/ebook.png)

### Health Assistant

Medical LLM-powered Q&A and report interpretation:

- Ask health questions by text, or upload medical reports and lab-result photos (JPG / PNG / HEIC), PDFs or Markdown / TXT documents; text PDFs are extracted, scanned PDFs are converted to images for the vision model
- Responses stream as they are generated, and Markdown is rendered: headings, bold, lists, tables, quotes and code blocks are formatted
- The model first reads key indicators, then explains abnormal items and common possibilities, suggests which department to visit, what to recheck and lifestyle changes
- The conversation stays only in this session on this Mac. "New chat" clears it; you can stop generation or retry a failed request. Expand API settings on the right to change the endpoint, model or API key and test the connection
- Default medical model settings are pre-filled on first launch, so the app works on another Mac without extra configuration; you can still switch to your own endpoint or key
- Privacy: uploaded report images/PDFs and questions are sent to the medical model API for analysis; cover ID numbers, phone numbers and other sensitive details first
- AI health reference only — not a substitute for a doctor's diagnosis; seek emergency care for chest pain, breathing difficulty or other urgent symptoms
- CLI: `--health-test`; with a report image or PDF: `--health-test-image report.png`

![Health Assistant](docs/screenshots/health-en.png)

![health.png](docs/screenshots/health.png)
![health-en.png](docs/screenshots/health-en.png)

### PDF tools

Four tabs:

- **Edit pages**: open a PDF and view page thumbnails; move pages left / right, rotate 90°, delete; select pages and export selection, or append pages from another PDF; drag in `.pdf`
- **Merge PDFs**: no need to open a single file first — choose the Merge PDFs tab. Select multiple PDFs at once or drop one/multiple PDFs into the window (dropping multiple PDFs while in PDF tools opens the merge tab). Each row shows page count and size; use up/down arrows to change merge order and remove unwanted files. Set the output filename and click Merge & Export to create a new PDF in `~/Downloads/手边PDF/` (unique names are generated automatically). Page sizes, text and images stay unchanged; everything runs locally.
- **PDF to Word (layout preserved)**: uses local `pdf2docx` (Python virtualenv at `~/.shoubian_pdf_venv`, ~380 MB) to keep headings, font sizes, paragraph positions, tables and images; saves `.docx` to `~/Downloads/手边PDF/`; falls back to text mode if the engine is not installed, with an in-app “Install layout engine” button
- **Translate (layout preserved)**: 90+ target languages; extracts lines, translates them and draws the translation over the original page at the same position with white backing patches and auto-shrunk font size, keeping page size, images, rules and layout; the original PDF is not modified; output `<name>_<language>.pdf`
- CLI: `--pdf-tools-test <pdf> <outdir>`, `--pdf-translate-test <pdf> <target>` and `--pdf-merge-test <pdf>` (merges two copies, checks page count and order, prints `PDFMERGE OK`)

![pdf-tools.png](docs/screenshots/pdf-tools.png)

![Merge PDFs](docs/screenshots/pdf-merge.png)

### OCR

Select a screen region or image to extract text using local Vision OCR (no network):

- **Screen OCR**: calls `screencapture -i`; supports choosing an image, dropping an image, or pasting a screenshot
- Languages: Simplified Chinese, Traditional Chinese, English; editable result text
- Copy text or send it to the Markdown editor (creates a new document and jumps there)
- Checks Screen Recording permission with `CGPreflightScreenCaptureAccess`; explains how to grant it in System Settings → Privacy & Security → Screen Recording if missing
- Retries with fast recognition mode when accurate mode returns no observations; `SHOUBIAN_DEBUG_OCR=1` prints debug info
- CLI: `--ocr-test <image>`

![ocr.png](docs/screenshots/ocr.png)

### Image convert

Batch convert HEIC / PNG / WebP / JPG with quality and size controls:

- Inputs: HEIC, PNG, WebP, JPG, TIFF, GIF; outputs: JPG / PNG / HEIC / WebP
- Quality slider (JPG / HEIC / WebP); longest edge 0 (original) or 1920 / 1280 / 1024 / custom, never upscales, applies orientation
- Saves to `~/Downloads/手边图片转换/` (editable) and can reveal in Finder
- Uses ImageIO for JPG/PNG/HEIC; WebP uses `cwebp` if available, otherwise ffmpeg with libwebp
- CLI: `--img-convert-test <in> <outdir> <jpeg|png|heic|webp> [maxEdge] [quality]`

![image-convert.png](docs/screenshots/image-convert.png)

### Color picker

Uses the system `NSColorSampler`: click “Start screen picker”, then click anywhere on screen:

- Shows a large swatch, HEX (sRGB uppercase) and RGB (0–255)
- One-click copy HEX / RGB; recent 18 colors in a grid
- No screen-recording permission required; does not modify the screen

![color-picker.png](docs/screenshots/color-picker.png)

### QR code

- **Generate**: arbitrary text or URL with live preview; error correction L / M / Q / H; sizes 256 / 512 / 1024 px; save PNG to `~/Downloads/手边二维码/` or copy the image
- **Scan**: screen region capture, choose image, paste image or drop image; local Vision `VNDetectBarcodesRequest`; copy the result or open a URL
- CLI: `--qr-test <text> <out.png>`, `--qr-scan-test <image>`

![qr-code.png](docs/screenshots/qr-code.png)

### Batch rename

- Add files / folders (reads files inside) or drop files; builds names from prefix + original name (with find/replace) + sequence + date, preserving extensions
- Separator underscore / hyphen / none; sequence start and 2/3/4 digits; date formats `yyyyMMdd` / `yyyy-MM-dd` / `yyyyMMdd-HHmm` from modification time or today
- Live old → new preview; conflicts with existing files or duplicates are highlighted and block execution
- Undo the last rename (last 8 batches kept)
- CLI: `--rename-test <dir>`

![rename.png](docs/screenshots/rename.png)

### Other

- Two-column tool card grid on the home page; scrollable sidebar; recent items (up to 12, stored locally); coming-soon placeholders and privacy notes
- Dropping `.ofd` / images / videos / folders switches to the matching tool
- Double-clicking `.ofd` in Finder opens Shoubian (registered UTI `local.shoubian.ofd`)
- CLI: `Shoubian.app/Contents/MacOS/Shoubian <file…>` or `open -a 手边.app xxx.ofd`

## Tech stack

- **App**: SwiftUI + AppKit + PDFKit + CoreGraphics / ImageIO + CoreText + Vision (face detection, foreground instance mask) + CoreImage
- **System info**: Darwin `host_processor_info` / `host_statistics64` / `sysctl`, `IOKit.ps`, `IOKit` `IOAccelerator` / `IOBlockStorageDriver` / `AppleSmartBattery`, `FileManager`, CVDisplayLink (FPS), bundled `macmon` (IOReport: CPU/GPU frequency, temperature, fan, ANE power) and `smartctl` (NVMe SMART); network via `getifaddrs`, `route`, `networksetup`, `scutil`; `--sysinfo-test` / `--sysinfo-detail`
- **System Optimize**: three safety levels (Safe / Review / Locked) + hard-coded protected paths + quarantine (`Quarantine/index.json` and `<uuid>/<name>`, restorable, emptyable, auto-expiry) + expanded Homebrew / pnpm / uv / LM Studio / Adobe / Final Cut / DaVinci scanning; `--optimize-test` / `--optimize-quarantine-test`
- **Parcel tracking**: URLSession to Kuaidi100 public endpoints (`autonumber/autoComNum`, `query`), direct connections via `connectionProxyDictionary`, ApiZero backup
- **Archives**: bundled 7-Zip 23.01 (`vendor/7zip/7zz`, LGPL / unRAR licenses) plus system `/usr/bin/tar` for tar formats
- **Video download**: bundled yt-dlp (`vendor/ytdlp/yt-dlp`, Unlicense); system ffmpeg for merging; Douyin cookie-free detail channel (`ttwid`, `x-tt-argus`, `bit_rate` direct URLs)
- **OFD → PDF**: Java 21 project in `ofdconverter/` using ofdrw-converter 2.3.7 with the iText engine; bundled jlink runtime
- **Markdown**: custom block/inline parser, CoreGraphics + CoreText A4 PDF renderer, OOXML `.docx` writer, `/usr/bin/zip` packaging
- **E-Books**: bundled `zlib` v0.0.19 (Go CLI, MIT, `vendor/zlib/zlib` + `zlib-LICENSE.txt`), invoked via `Process` as `profile` / `doctor` / `login` / `search` / `download` / `logout` with `--json`; search supports `--type article`, repeatable `--ext` / `--language`, `--from-year` / `--to-year`, `--exact` and `--order`; JSON decoded with `Codable`, download progress read from stderr; `--zlib-test`
- **Health Assistant**: URLSession SSE streaming (`stream:true`, parsing `choices[0].delta.content`); `HealthMarkdownView` reuses `MDParser`; JPG/PNG/HEIC/PDF (text or scanned pages)/MD/TXT attachments; `--health-test` / `--health-test-image`
- **Currency**: ExchangeRate-API `https://open.er-api.com/v6/latest/USD`; cache in UserDefaults (`shoubian.currency.cache.v1`)
- **Meeting notes**: ffmpeg audio chunking, `mlx_whisper` (or Apple Speech fallback), AVAudioRecorder / AVAudioEngine, LLM translation with Google → MyMemory fallback, `MarkdownDocx`
- **Video cutter**: local ffmpeg / ffprobe; RMS pause detection; scene split; montage; ASS subtitle burn-in via libass; drawtext / overlay watermarks; EBU R128 review
- **PDF tools**: PDFKit page editing; layout-preserving PDF → Word via `pdf2docx`; layout-preserving translation by redrawing the original page with CGContext + CoreText
- **Packaging**: `build.command` runs Swift build → Gradle converter → jlink → app bundle → ad-hoc signing → DMG

## Build

Requirements:

- macOS 14+, Apple silicon
- Xcode Command Line Tools (Swift toolchain)
- JDK 21 (for example `brew install openjdk@21`)
- Network access to Maven Central on the first build (Gradle dependencies)

```bash
./build.command
```

Outputs: `build/手边.app` and `~/Downloads/手边-0.28.0-arm64.dmg` (about 123 MB).

> If Command Line Tools 27.3 lacks `libSwiftUIMacros.dylib` (`plugin for module 'SwiftUIMacros' not found`), `build.command` automatically falls back to `MacOSX26.5.sdk`.

## Self-test

```bash
"build/手边.app/Contents/MacOS/Shoubian" --selftest
```

The self-test covers:

1. OFD → PDF conversion using the bundled JRE and converter
2. Image → PDF generation (A4, auto orientation, rotation, 2 images per page)
3. `ImagesStore` add → metadata / thumbnails → generate PDF flow
4. ID photo rendering and export (pixel dimensions and 300 DPI metadata)
5. Optional face detection and Vision cutout if `samples/idphoto/portrait.jpg` exists
6. Parcel timeline JSON parsing (ordering and delivered status)
7. ID photo sheet layouts (6-inch 8 × 1-inch, JPG metadata, PDF page size, automatic grids for 1-inch / US visa / Japan / Vietnam)
8. Archive compress / extract for ZIP / 7Z / TAR.GZ and encrypted ZIP extraction
9. Video download info/progress parsing, Douyin detail JSON parsing and bundled yt-dlp presence
10. Markdown parser/HTML, DOCX XML validation and PDF page/text checks
11. Currency JSON parsing, conversion and swap calculations
12. Video cutter pause detection rules, SRT/ASS, translation parsing and LLM line mapping
13. Meeting notes DOCX export, language catalog counts and text chunking

> The repository does **not** include a real electronic invoice (`samples/invoice.ofd` is git-ignored). Place your own `.ofd` at `samples/invoice.ofd` before running the self-test.

Other CLI checks:

```bash
"build/手边.app/Contents/MacOS/Shoubian" --sysinfo-test                 # CPU/GPU/memory/disk/Wi-Fi/processes + SYSINFO OK
"build/手边.app/Contents/MacOS/Shoubian" --sysinfo-detail cpu           # open System Info detail page (cpu/gpu/memory/disk/sensors/network)
"build/手边.app/Contents/MacOS/Shoubian" --optimize-test               # scan totals without cleaning + OPTIMIZE OK
"build/手边.app/Contents/MacOS/Shoubian" --optimize-quarantine-test    # quarantine move/restore/protected-path blocking + QUARANTINE OK
"build/手边.app/Contents/MacOS/Shoubian" --calculator-test             # calculator expressions and store
"build/手边.app/Contents/MacOS/Shoubian" --calendar-test               # calendar grid / lunar dates / ISO week
"build/手边.app/Contents/MacOS/Shoubian" --health-test                 # Health Assistant streaming Q&A
"build/手边.app/Contents/MacOS/Shoubian" --health-test-image report.md # with MD/PDF/image attachment
"build/手边.app/Contents/MacOS/Shoubian" --zlib-test                 # E-Books: bundled zlib version + available domains (add a title to test search)
"build/手边.app/Contents/MacOS/Shoubian" --pdf-tools-test input.pdf /tmp/out
"build/手边.app/Contents/MacOS/Shoubian" --pdf-translate-test input.pdf zh-CN
"build/手边.app/Contents/MacOS/Shoubian" --pdf-merge-test input.pdf  # merge validation
"build/手边.app/Contents/MacOS/Shoubian" --ocr-test image.png
"build/手边.app/Contents/MacOS/Shoubian" --img-convert-test in.heic /tmp/out jpeg 1920 0.82
"build/手边.app/Contents/MacOS/Shoubian" --qr-test "https://example.com" /tmp/qr.png
"build/手边.app/Contents/MacOS/Shoubian" --qr-scan-test /tmp/qr.png
"build/手边.app/Contents/MacOS/Shoubian" --rename-test /tmp/dir
"build/手边.app/Contents/MacOS/Shoubian" --idphoto-preview photo.jpg /tmp/idphoto.jpg
"build/手边.app/Contents/MacOS/Shoubian" --parcel-query SF1234567890123
"build/手边.app/Contents/MacOS/Shoubian" --currency-test
"build/手边.app/Contents/MacOS/Shoubian" --cut-filter input.mp4 /tmp/out.mp4 refined
"build/手边.app/Contents/MacOS/Shoubian" --meeting-transcribe audio.m4a auto /tmp/transcript.txt
```

## Directory structure

```
Sources/Shoubian/
  ShoubianApp.swift       Entry / AppDelegate (CLI args, --selftest, --tool, --sysinfo-detail, etc.)
  AppState.swift          AppState, tool enum, recents, store instances
  ContentView.swift       Main content / tool routing / drag routing
  HomeView.swift / SidebarView.swift / Components.swift / Theme.swift / Localization.swift
  UpdateStore.swift       Automatic updates (GitHub Releases, SHA-256, replace and relaunch)
  OFDReaderView.swift / PDFKitView.swift, ofdconverter/ (Java 21 + Gradle OFD→PDF), build/ofd-jre
  ImageStore.swift / PDFBuilder.swift / ImagesToPDFView.swift       Images to PDF
  IDPhotoStore.swift / IDPhotoView.swift / IDPhotoSheetView.swift   ID photo and 6-inch sheet layout
  ParcelStore.swift / ParcelView.swift                              Parcel tracking (Kuaidi100 + ApiZero fallback)
  ArchiveStore.swift / ArchiveView.swift                            Archive compress / extract (7zz / tar)
  VideoDownloadStore.swift / VideoDownloadView.swift                Video download (yt-dlp + Douyin channel)
  VideoCutEngine.swift / VideoCutStore.swift / VideoCutView.swift   Video cutter (pause removal / split / montage / subtitles / watermark / convert / review)
  MeetingEngine.swift / MeetingStore.swift / MeetingView.swift      Meeting notes (recording / transcription / translation / Word)
  MarkdownEngine.swift / MarkdownDocx.swift / MarkdownPDF.swift / MarkdownStore.swift / MarkdownView.swift  Markdown editor
  CurrencyStore.swift / CurrencyView.swift                          Currency converter
  CalculatorStore.swift / CalculatorView.swift                      Calculator
  CalendarStore.swift / CalendarView.swift                          Calendar (Gregorian + lunar)
  HealthEngine.swift / HealthStore.swift / HealthView.swift / HealthMarkdownView.swift  Health Assistant (SSE streaming + report reading)
  ZlibStore.swift / ZlibView.swift                                  E-Books (bundled zlib CLI: login / search / download / quota)
  SystemInfoStore.swift / SystemInfoView.swift / SystemInfoDetailView.swift / SystemProcessSampler.swift / DisplayFPSMonitor.swift  System info (dashboard + 6 detail pages)
  SystemOptimizeStore.swift / SystemOptimizeView.swift              System Optimize (three levels + quarantine)
  PDFToolsStore.swift / PDFToolsView.swift                          PDF tools (page edit / to Word / translate)
  OCRStore.swift / OCRView.swift                                    Screen OCR
  ImageConvertStore.swift / ImageConvertView.swift                  Image convert
  ColorPickerStore.swift / ColorPickerView.swift                    Color picker
  QRCodeStore.swift / QRCodeView.swift                              QR code
  RenameStore.swift / RenameView.swift                              Batch rename
  SelfTest.swift          --selftest and per-tool CLI checks
vendor/7zip/              Bundled 7zz and License.txt (LGPL / unRAR)
vendor/ytdlp/             Bundled yt-dlp and LICENSE (Unlicense)
vendor/smartctl/          Bundled smartctl and COPYING (GPL, for disk SMART)
vendor/macmon/            Bundled macmon and LICENSE (MIT, for CPU frequency / temperature / fan / ANE)
vendor/zlib/              Bundled zlib v0.0.19 and LICENSE (MIT, for Z-Library search and download)
scripts/gen-assets.swift  Icon and test asset generation
samples/images/           Synthetic images for self-test
samples/invoice.ofd       (not committed; add your own OFD for verification)
docs/screenshots/         README screenshots
assets/                   App icons
Info.plist / Package.swift / build.command
```

## Notes and limitations

- OFD conversion must use ofdrw-converter's default **iText engine**; the PDFBox engine drops Chinese text.
- iText 7 is AGPL-licensed and `ofdrw-converter` is Apache-2.0; check license obligations before redistributing.
- Apple silicon and macOS 14+ only; ad-hoc signed, so Gatekeeper may block the first launch (right-click → Open).
- ID photo cutout uses the macOS Vision foreground mask; fine hair and translucent edges may need inspection. Specification sizes are references; some authorities have extra requirements.
- Parcel tracking uses Kuaidi100 public endpoints and an ApiZero fallback; these may rate-limit or change. Data is for reference; only the tracking number is sent.
- Archive extraction supports RAR / RAR5 but cannot create RAR archives. Passwords are not stored.
- Video download only handles content you are allowed to save; DRM / paid / private content is unsupported. Some platforms require browser cookies, and reading browser cookies may need Full Disk Access.
- System Optimize: all cleanups move items into `~/Library/Application Support/Shoubian/Quarantine` first (48 hours by default; 24 h / 48 h / 7 days / 30 days selectable) and keep using disk space until quarantine is emptied or items expire. Locked paths (system files, SSH/GPG keys, Keychain, iCloud Drive, Mail/Messages, Photos library, `.git`, `.env`, Docker.raw and more) are never moved; protected paths and symlinks are re-checked before cleanup. Close running Xcode builds, downloads and model runs before cleaning.
- System info: reads local interfaces only (no network). GPU utilization comes from IOAccelerator, FPS from CVDisplayLink, CPU frequency/temperature/fan and ANE power from bundled macmon (MIT), disk SMART from bundled smartctl (GPL). Some fields may be unavailable on other macOS versions or VMs; per-process GPU usage needs extra privileges and is not shown.
- E-Books: talks to Z-Library through the bundled zlib CLI and requires your own Z-Library account for search and download. The session lives in `~/.config/zlib`; the password is passed to the CLI only for sign-in and is not saved by Shoubian. Search and download depend on the network and working Z-Library domains (mirrors can change); downloaded files stay in the chosen local folder and are for personal study only.
- Health Assistant: uploaded reports/images/PDFs and questions are sent to the configured medical model API for analysis; the conversation stays in the current session. Default endpoint settings are pre-bundled (`Resources/health-defaults.json` is git-ignored) and can be replaced on the right; cover ID numbers and phone numbers first. AI output is for reference only and is not a diagnosis; seek emergency care for urgent symptoms.
- Currency rates are indicative only; actual bank or card rates may include spreads.
- This project is not yet released under an open-source license; all rights reserved.
