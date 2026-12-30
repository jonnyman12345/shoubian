import SwiftUI
import AppKit
import Combine
import UniformTypeIdentifiers
import PDFKit

enum Tool: String, CaseIterable, Identifiable {
    case home, systemInfo, systemOptimize, calculator, calendar, health, ebook, pdfTools, ocr, imageConvert, colorPicker, qrCode, rename, ofd, images, idphoto, parcel, archive, video, videoCut, markdown, currency, meeting, wifi
    var id: String { rawValue }
}

struct RecentItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var path: String
    var name: String
    var tool: String   // "ofd" | "pdf" | "idphoto"
    var date: Date
    var detail: String
}

enum RecentStore {
    static let key = "shoubian.recents.v1"

    static func load() -> [RecentItem] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([RecentItem].self, from: data)) ?? []
    }

    static func save(_ items: [RecentItem]) {
        if let d = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(d, forKey: key)
        }
    }
}

func formatBytes(_ n: Int64) -> String {
    let f = ByteCountFormatter()
    f.countStyle = .file
    f.allowedUnits = [.useKB, .useMB]
    return f.string(fromByteCount: n)
}

var ofdType: UTType {
    UTType(filenameExtension: "ofd") ?? .data
}

// MARK: - OFD conversion (via bundled ofdrw helper)

enum OFDError: LocalizedError {
    case helperMissing
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .helperMissing:
            return L("找不到 OFD 解析组件（应用资源不完整）。")
        case .failed(let msg):
            return msg
        }
    }
}

struct OFDConverter {
    static func convert(ofd url: URL) -> Result<URL, Error> {
        guard let res = Bundle.main.resourceURL else { return .failure(OFDError.helperMissing) }
        let helperDir = res.appendingPathComponent("ofd-helper", isDirectory: true)
        let java = res.appendingPathComponent("ofd-jre/bin/java")
        guard FileManager.default.isExecutableFile(atPath: java.path),
              FileManager.default.fileExists(atPath: helperDir.appendingPathComponent("lib").path) else {
            return .failure(OFDError.helperMissing)
        }
        let outDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Shoubian/OFD", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        let out = outDir.appendingPathComponent("converted.pdf")

        let p = Process()
        p.executableURL = java
        let cp = helperDir.appendingPathComponent("lib/*").path
        p.arguments = ["-Dfile.encoding=UTF-8", "-Djava.awt.headless=true",
                       "-cp", cp, "local.shoubian.OfdConvert", "toPdf", url.path, out.path]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do {
            try p.run()
        } catch {
            return .failure(error)
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        if p.terminationStatus == 0, FileManager.default.fileExists(atPath: out.path) {
            return .success(out)
        }
        let text = String(data: data, encoding: .utf8) ?? ""
        let tail = text.trimmingCharacters(in: .whitespacesAndNewlines).suffix(400)
        let msg = tail.isEmpty ? LF("OFD 解析失败（退出码 %@）", String(p.terminationStatus)) : LF("OFD 解析失败：%@", String(tail))
        return .failure(OFDError.failed(String(msg)))
    }
}

@MainActor
final class OFDStore: ObservableObject {
    enum Phase: Equatable {
        case empty
        case loading
        case ready
        case failed(String)
    }

    @Published var phase: Phase = .empty
    @Published var fileURL: URL?
    @Published var pdfURL: URL?
    @Published var pageCount: Int = 0
    @Published var fileSize: Int64 = 0
    private var seq = 0

    func open(_ url: URL, completion: ((Bool, Int) -> Void)? = nil) {
        seq += 1
        let mySeq = seq
        fileURL = url
        pdfURL = nil
        pageCount = 0
        if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
           let size = attrs[.size] as? NSNumber {
            fileSize = size.int64Value
        } else {
            fileSize = 0
        }
        phase = .loading
        DispatchQueue.global(qos: .userInitiated).async {
            let result = OFDConverter.convert(ofd: url)
            DispatchQueue.main.async { [weak self] in
                guard let self, mySeq == self.seq else { return }
                switch result {
                case .success(let pdf):
                    if let doc = PDFDocument(url: pdf), doc.pageCount > 0 {
                        self.pdfURL = pdf
                        self.pageCount = doc.pageCount
                        self.phase = .ready
                        completion?(true, doc.pageCount)
                    } else {
                        self.phase = .failed(L("生成的文档无法读取"))
                        completion?(false, 0)
                    }
                case .failure(let err):
                    self.phase = .failed(err.localizedDescription)
                    completion?(false, 0)
                }
            }
        }
    }

    func reset() {
        seq += 1
        phase = .empty
        fileURL = nil
        pdfURL = nil
        pageCount = 0
    }
}

// MARK: - App state

@MainActor
final class AppState: ObservableObject {
    @Published var tool: Tool = .home
    @Published var recents: [RecentItem] = RecentStore.load()
    @Published var showAbout = false
    @Published var dropHighlight = false
    @Published var language: AppLanguage = Localization.current
    /// 切换语言后自增，让根视图整体重建（重新取 Localizable 文案）
    @Published var languageRev = 0

    func setLanguage(_ lang: AppLanguage) {
        guard lang != language else { return }
        language = lang
        Localization.save(lang)
        // SwiftUI 的本地化由 Foundation 在启动时按 AppleLanguages 选定，改完需要重启整个 app。
        let path = Bundle.main.bundlePath
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "sleep 0.8; /usr/bin/open -n \(shellQuoted(path))"]
        try? p.run()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            NSApp.terminate(nil)
        }
    }

    private func shellQuoted(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private var cancellables = Set<AnyCancellable>()

    init() {
        Localization.apply(Localization.current)
        // 让观察 AppState 的视图也能随更新状态刷新（update 是 let 常量）
        update.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }.store(in: &cancellables)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            self?.update.autoCheckIfNeeded()
        }
    }

    let ofd = OFDStore()
    let images = ImagesStore()
    let idphoto = IDPhotoStore()
    let parcel = ParcelStore()
    let archive = ArchiveStore()
    let video = VideoDownloadStore()
    let videoCut = VideoCutStore()
    let markdown = MarkdownStore()
    let currency = CurrencyStore()
    let meeting = MeetingStore()
    let systemInfo = SystemInfoStore()
    let systemOptimize = SystemOptimizeStore()
    let calculator = CalculatorStore()
    let calendar = CalendarStore()
    let health = HealthStore()
    let ebook = ZlibStore()
    let pdfTools = PDFToolsStore()
    let ocr = OCRStore()
    let imageConvert = ImageConvertStore()
    let colorPicker = ColorPickerStore()
    let qrCode = QRCodeStore()
    let rename = RenameStore()
    let update = UpdateStore()

    var version: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.19.2"
    }

    func addRecent(path: String, name: String, tool: String, detail: String) {
        recents.removeAll { $0.path == path }
        recents.insert(RecentItem(path: path, name: name, tool: tool, date: Date(), detail: detail), at: 0)
        if recents.count > 12 { recents = Array(recents.prefix(12)) }
        RecentStore.save(recents)
    }

    func openOFD(_ url: URL) {
        tool = .ofd
        ofd.open(url) { [weak self] ok, pages in
            guard let self, ok else { return }
            self.addRecent(path: url.path, name: url.lastPathComponent, tool: "ofd", detail: LF("%@ 页", String(pages)))
        }
    }

    func openImages(_ urls: [URL]) {
        tool = .images
        images.add(urls: urls)
    }

    func openIDPhoto(_ url: URL) {
        tool = .idphoto
        idphoto.load(url: url)
    }

    func openParcel(number: String) {
        tool = .parcel
        parcel.number = number
        parcel.query()
    }

    func openArchive(_ url: URL) {
        tool = .archive
        archive.mode = .extract
        archive.selectArchive(url)
    }

    func chooseArchive() {
        let p = NSOpenPanel()
        p.canChooseFiles = true
        p.canChooseDirectories = false
        p.allowsMultipleSelection = false
        p.allowsOtherFileTypes = true
        p.title = L("选择压缩包")
        p.prompt = L("打开")
        if p.runModal() == .OK, let u = p.url {
            openArchive(u)
        }
    }

    func openMarkdown(_ url: URL) {
        tool = .markdown
        markdown.open(url)
        if markdown.fileURL?.path == url.path {
            addRecent(path: url.path, name: url.lastPathComponent, tool: "markdown",
                      detail: LF("%@ 字", String(markdown.wordCount)))
        }
    }

    func chooseMarkdown() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText, .plainText]
        p.allowsOtherFileTypes = true
        p.allowsMultipleSelection = false
        p.title = L("打开 Markdown 文件")
        p.prompt = L("打开")
        if p.runModal() == .OK, let u = p.url {
            openMarkdown(u)
        }
    }

    func isMarkdownURL(_ u: URL) -> Bool {
        let ext = u.pathExtension.lowercased()
        return ["md", "markdown", "mdown", "mkd", "txt"].contains(ext)
    }

    func chooseIDPhoto() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.image]
        p.allowsOtherFileTypes = true
        p.allowsMultipleSelection = false
        p.title = L("选择正面照片")
        if p.runModal() == .OK, let u = p.url {
            openIDPhoto(u)
        }
    }

    func chooseOFD() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [ofdType]
        p.allowsOtherFileTypes = true
        p.allowsMultipleSelection = false
        p.title = L("打开 OFD 文件")
        if p.runModal() == .OK, let u = p.url {
            openOFD(u)
        }
    }

    func chooseImages() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.image]
        p.allowsMultipleSelection = true
        p.canChooseDirectories = true
        p.title = L("选择图片")
        if p.runModal() == .OK, !p.urls.isEmpty {
            openImages(p.urls)
        }
    }

    func handleDroppedURLs(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        if let ofdURL = urls.first(where: { $0.pathExtension.lowercased() == "ofd" }) {
            openOFD(ofdURL)
            return
        }
        // Markdown / 纯文本：打开到 Markdown 编辑器
        if let mdURL = urls.first(where: { isMarkdownURL($0) }) {
            openMarkdown(mdURL)
            return
        }
        // 在证件照页拖入图片：替换当前用于制作证件照的照片
        if tool == .idphoto, let img = urls.first(where: { isImageURL($0) }) {
            openIDPhoto(img)
            return
        }
        // 压缩包：任意页面拖入压缩包 → 解压页
        if let arc = urls.first(where: { isArchiveURL($0) }) {
            openArchive(arc)
            return
        }
        // 在压缩解压页拖入其他文件/文件夹 → 加入压缩列表
        if tool == .archive {
            archive.mode = .compress
            archive.addItems(urls)
            return
        }
        // 在视频快剪页：拖入视频 / 文件夹 → 加进任务列表
        if tool == .videoCut, urls.contains(where: { isVideoURL($0) || isDirectory($0) }) {
            videoCut.add(urls: urls)
            return
        }
        // 任意页面拖入视频 → 打开视频快剪
        let videos = urls.filter { isVideoURL($0) }
        if !videos.isEmpty {
            tool = .videoCut
            videoCut.add(urls: urls)
            return
        }
        // 录音文件：任意页面拖入 → 会议纪要
        if let audio = urls.first(where: { isAudioURL($0) }) {
            openMeeting(audio)
            return
        }
        // 健康小助手页：拖入体检报告图片 / PDF 作为附件
        if tool == .health {
            let docs = urls.filter { isImageURL($0) || $0.pathExtension.lowercased() == "pdf" || isMarkdownURL($0) }
            if !docs.isEmpty {
                health.addFiles(urls: docs)
                return
            }
        }
        // 当前所在的新工具：按上下文路由拖入文件
        let pdfs = urls.filter { $0.pathExtension.lowercased() == "pdf" }
        if tool == .pdfTools {
            if pdfTools.tab == .merge && !pdfs.isEmpty {
                pdfTools.addMergeFiles(pdfs)
                return
            }
            if pdfs.count >= 2 {
                pdfTools.addMergeFiles(pdfs)
                pdfTools.tab = .merge
                return
            }
            if let pdf = pdfs.first {
                pdfTools.open(pdf)
                return
            }
        }
        if tool == .ocr, let img = urls.first(where: { isImageURL($0) }) {
            ocr.load(img)
            return
        }
        if tool == .imageConvert {
            imageConvert.add(urls: urls)
            return
        }
        if tool == .qrCode, let img = urls.first(where: { isImageURL($0) }) {
            qrCode.scan(img)
            return
        }
        if tool == .rename {
            rename.add(urls: urls)
            return
        }
        if pdfs.count >= 2 {
            tool = .pdfTools
            pdfTools.addMergeFiles(pdfs)
            pdfTools.tab = .merge
            return
        }
        if let pdf = pdfs.first {
            tool = .pdfTools
            pdfTools.open(pdf)
            return
        }
        let imgs = urls.filter { isImageURL($0) || isDirectory($0) }
        if !imgs.isEmpty { openImages(imgs) }
    }

    func handleDropProviders(_ providers: [NSItemProvider]) -> Bool {
        let group = DispatchGroup()
        var slots = [URL?](repeating: nil, count: providers.count)
        let lock = NSLock()
        for (idx, p) in providers.enumerated() {
            group.enter()
            _ = p.loadObject(ofClass: URL.self) { url, _ in
                if let url {
                    lock.lock()
                    slots[idx] = url
                    lock.unlock()
                }
                group.leave()
            }
        }
        group.notify(queue: .main) { [weak self] in
            let urls = slots.compactMap { $0 }
            self?.handleDroppedURLs(urls)
        }
        return true
    }

    func openMeeting(_ url: URL) {
        tool = .meeting
        meeting.load(url: url)
    }

    func chooseMeetingAudio() {
        tool = .meeting
        meeting.chooseAudio()
    }

    func isAudioURL(_ u: URL) -> Bool {
        MeetingEngine.isAudioURL(u)
    }

    func isImageURL(_ u: URL) -> Bool {
        let ext = u.pathExtension.lowercased()
        return ["jpg", "jpeg", "png", "heic", "heif", "tif", "tiff", "bmp", "gif", "webp"].contains(ext)
    }

    func isVideoURL(_ u: URL) -> Bool {
        VideoCutEngine.isVideoURL(u)
    }

    func isDirectory(_ u: URL) -> Bool {
        var d: ObjCBool = false
        return FileManager.default.fileExists(atPath: u.path, isDirectory: &d) && d.boolValue
    }

    func isArchiveURL(_ u: URL) -> Bool {
        let lower = u.lastPathComponent.lowercased()
        if lower.hasSuffix(".tar.gz") || lower.hasSuffix(".tar.bz2") || lower.hasSuffix(".tar.xz") || lower.hasSuffix(".tar.zst") {
            return true
        }
        let ext = u.pathExtension.lowercased()
        return ["zip", "7z", "rar", "tar", "gz", "tgz", "bz2", "tbz2", "tbz", "xz", "txz",
                "zst", "tzst", "cab", "iso", "lzh", "lha", "cpio", "xar", "wim", "jar"].contains(ext)
    }

    func openRecent(_ r: RecentItem) {
        if r.tool == "parcel" {
            let n = r.path.hasPrefix("parcel://") ? String(r.path.dropFirst("parcel://".count)) : r.name
            openParcel(number: n)
            return
        }
        let url = URL(fileURLWithPath: r.path)
        guard FileManager.default.fileExists(atPath: r.path) else {
            recents.removeAll { $0.id == r.id }
            RecentStore.save(recents)
            return
        }
        if r.tool == "ofd" {
            openOFD(url)
        } else if r.tool == "markdown" {
            openMarkdown(url)
        } else {
            NSWorkspace.shared.open(url)
        }
    }

    func relativeTime(_ d: Date) -> String {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.unitsStyle = .short
        return f.localizedString(for: d, relativeTo: Date())
    }
}
