import SwiftUI
import AppKit
import ImageIO

struct ImageItem: Identifiable {
    let id: UUID
    let url: URL
    let name: String
    let fileSize: Int64
    var pixelWidth: Int = 0
    var pixelHeight: Int = 0
    var rotation: Int = 0          // 0 / 90 / 180 / 270
    var thumbnail: NSImage? = nil

    var metaText: String {
        var parts: [String] = []
        if pixelWidth > 0 && pixelHeight > 0 {
            parts.append("\(pixelWidth) × \(pixelHeight)")
        }
        parts.append(formatBytes(fileSize))
        if rotation != 0 { parts.append(LF("已旋转 %@°", String(rotation))) }
        return parts.joined(separator: " · ")
    }
}

enum PageSizeMode: String, CaseIterable, Identifiable {
    case a4 = "A4 · 210 × 297 mm"
    case letter = "Letter · 8.5 × 11 in"
    case image = "跟随图片尺寸"
    var id: String { rawValue }
}

enum PageOrientation: String, CaseIterable, Identifiable {
    case auto = "自动"
    case portrait = "纵向"
    case landscape = "横向"
    var id: String { rawValue }
}

enum ImageFitMode: String, CaseIterable, Identifiable {
    case fit = "适应页面（留白）"
    case fill = "填充裁切"
    case original = "原始大小（不放大）"
    var id: String { rawValue }
}

enum PageMargin: String, CaseIterable, Identifiable {
    case none = "无"
    case small = "小"
    case medium = "中"
    var id: String { rawValue }

    var points: CGFloat {
        switch self {
        case .none: return 0
        case .small: return 18
        case .medium: return 36
        }
    }
}

struct ImageIOInfo {
    let width: Int
    let height: Int
    let thumb: NSImage?

    static func load(url: URL) -> ImageIOInfo {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return ImageIOInfo(width: 0, height: 0, thumb: nil)
        }
        var w = 0
        var h = 0
        if let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] {
            w = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
            h = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
            let o = (props[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
            if o >= 5 && o <= 8 { swap(&w, &h) }
        }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 320,
            kCGImageSourceShouldCacheImmediately: true
        ]
        var thumb: NSImage? = nil
        if let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) {
            thumb = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        }
        return ImageIOInfo(width: w, height: h, thumb: thumb)
    }
}

struct PDFSettings {
    var pageSize: PageSizeMode
    var orientation: PageOrientation
    var fit: ImageFitMode
    var margin: CGFloat
    var perPage: Int
}

@MainActor
final class ImagesStore: ObservableObject {
    @Published var items: [ImageItem] = []
    @Published var pageSize: PageSizeMode = .a4
    @Published var orientation: PageOrientation = .auto
    @Published var fitMode: ImageFitMode = .fit
    @Published var margin: PageMargin = .small
    @Published var perPage: Int = 1
    @Published var outputName: String = "Merged Images.pdf"
    @Published var outputDir: URL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Downloads", isDirectory: true)
    @Published var revealAfter: Bool = true
    @Published var isGenerating: Bool = false
    @Published var progress: Double = 0
    @Published var lastOutput: URL?
    @Published var errorMessage: String?

    var pageCount: Int {
        guard perPage > 0, !items.isEmpty else { return 0 }
        return Int(ceil(Double(items.count) / Double(perPage)))
    }

    func totalBytes() -> Int64 {
        items.reduce(0) { $0 + $1.fileSize }
    }

    private func isImage(_ u: URL) -> Bool {
        let ext = u.pathExtension.lowercased()
        return ["jpg", "jpeg", "png", "heic", "heif", "tif", "tiff", "bmp", "gif", "webp"].contains(ext)
    }

    func add(urls: [URL]) {
        var files: [URL] = []
        for u in urls {
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: u.path, isDirectory: &isDir), isDir.boolValue {
                let list = (try? FileManager.default.contentsOfDirectory(at: u, includingPropertiesForKeys: nil)) ?? []
                let imgs = list.filter { isImage($0) }.sorted {
                    $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
                }
                files.append(contentsOf: imgs)
            } else if isImage(u) {
                files.append(u)
            }
        }
        for f in files where !items.contains(where: { $0.url.path == f.path }) {
            let attrs = try? FileManager.default.attributesOfItem(atPath: f.path)
            let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
            let item = ImageItem(id: UUID(), url: f, name: f.lastPathComponent, fileSize: size)
            items.append(item)
            loadInfo(for: item.id, url: f)
        }
    }

    private func loadInfo(for id: UUID, url: URL) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let info = ImageIOInfo.load(url: url)
            DispatchQueue.main.async {
                guard let self, let idx = self.items.firstIndex(where: { $0.id == id }) else { return }
                self.items[idx].pixelWidth = info.width
                self.items[idx].pixelHeight = info.height
                self.items[idx].thumbnail = info.thumb
            }
        }
    }

    func rotate(_ id: UUID, by degrees: Int) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].rotation = ((items[i].rotation + degrees) % 360 + 360) % 360
    }

    func remove(_ id: UUID) {
        items.removeAll { $0.id == id }
    }

    func clear() {
        items = []
        lastOutput = nil
        errorMessage = nil
    }

    func move(id: UUID, to targetID: UUID) {
        guard let from = items.firstIndex(where: { $0.id == id }),
              let to = items.firstIndex(where: { $0.id == targetID }), from != to else { return }
        let item = items.remove(at: from)
        items.insert(item, at: min(to, items.count))
    }

    func chooseOutputDir() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.canChooseFiles = false
        p.canCreateDirectories = true
        p.directoryURL = outputDir
        p.prompt = L("选择")
        p.title = L("选择保存位置")
        if p.runModal() == .OK, let u = p.url {
            outputDir = u
        }
    }

    private func normalizedName() -> String {
        var n = outputName.trimmingCharacters(in: .whitespacesAndNewlines)
        if n.isEmpty { n = "Merged Images.pdf" }
        if !n.lowercased().hasSuffix(".pdf") { n += ".pdf" }
        return n
    }

    private func uniqueURL(dir: URL, name: String) -> URL {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var candidate = dir.appendingPathComponent(name)
        var i = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = dir.appendingPathComponent("\(base) (\(i)).\(ext)")
            i += 1
        }
        return candidate
    }

    func generate() {
        guard !items.isEmpty, !isGenerating else { return }
        isGenerating = true
        progress = 0
        lastOutput = nil
        errorMessage = nil
        let outURL = uniqueURL(dir: outputDir, name: normalizedName())
        let snapshot = items
        let settings = PDFSettings(pageSize: pageSize, orientation: orientation, fit: fitMode,
                                   margin: margin.points, perPage: max(1, perPage))
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = PDFBuilder.build(items: snapshot, settings: settings, output: outURL) { p in
                DispatchQueue.main.async { self?.progress = p }
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.isGenerating = false
                switch result {
                case .success(let url):
                    self.progress = 1
                    self.lastOutput = url
                case .failure(let err):
                    self.errorMessage = err.localizedDescription
                }
            }
        }
    }
}
