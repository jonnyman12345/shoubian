import Foundation
import SwiftUI
import AppKit
import ImageIO
import UniformTypeIdentifiers

struct ImageConvertError: Error {
    let message: String
}

struct ImageConvertItem: Identifiable {
    let id = UUID()
    let url: URL
    let width: Int
    let height: Int
    let bytes: Int64
    var name: String { url.lastPathComponent }
}

struct ImageConvertOutput: Sendable {
    let url: URL
    let width: Int
    let height: Int
    let bytes: Int64
}

enum ImageOutputFormat: String, CaseIterable, Identifiable, Sendable {
    case jpeg, png, heic, webp
    var id: String { rawValue }
    var title: String {
        switch self {
        case .jpeg: return "JPG"
        case .png: return "PNG"
        case .heic: return "HEIC"
        case .webp: return "WebP"
        }
    }
    var ext: String {
        switch self {
        case .jpeg: return "jpg"
        case .png: return "png"
        case .heic: return "heic"
        case .webp: return "webp"
        }
    }
    var utType: UTType {
        switch self {
        case .jpeg: return .jpeg
        case .png: return .png
        case .heic: return .heic
        case .webp: return .webP
        }
    }
}

@MainActor
final class ImageConvertStore: ObservableObject {
    @Published var items: [ImageConvertItem] = []
    @Published var format: ImageOutputFormat = .jpeg
    @Published var quality: Double = 0.82
    @Published var maxEdge: Int = 0
    @Published var outputDir: URL = ImageConvertStore.defaultOutputDir
    @Published var isConverting = false
    @Published var progress: Double = 0
    @Published var statusText = ""
    @Published var errorMessage: String?
    @Published var outputs: [ImageConvertOutput] = []

    static var defaultOutputDir: URL {
        let base = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? FileManager.default.homeDirectoryForCurrentUser
        let dir = base.appendingPathComponent("手边图片转换", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func isSupportedImage(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return ["jpg", "jpeg", "png", "heic", "heif", "webp", "tif", "tiff", "bmp", "gif"].contains(ext)
    }

    func add(urls: [URL]) {
        var added = 0
        for u in urls {
            if Self.isSupportedImage(u), !items.contains(where: { $0.url.path == u.path }) {
                let meta = Self.meta(of: u)
                items.append(ImageConvertItem(url: u, width: meta.0, height: meta.1, bytes: meta.2))
                added += 1
            }
        }
        if added > 0 {
            errorMessage = nil
            statusText = LF("已添加 %@ 张图片", String(added))
        }
    }

    func chooseImages() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.image, .heic, .webP]
        p.allowsOtherFileTypes = true
        p.allowsMultipleSelection = true
        p.canChooseDirectories = false
        p.title = L("选择图片")
        if p.runModal() == .OK { add(urls: p.urls) }
    }

    func chooseOutputDir() {
        let p = NSOpenPanel()
        p.canChooseFiles = false
        p.canChooseDirectories = true
        p.canCreateDirectories = true
        p.allowsMultipleSelection = false
        p.directoryURL = outputDir
        p.title = L("选择输出文件夹")
        if p.runModal() == .OK, let u = p.url {
            outputDir = u
        }
    }

    func remove(_ item: ImageConvertItem) {
        items.removeAll { $0.id == item.id }
    }

    func clear() {
        items.removeAll()
        outputs.removeAll()
        progress = 0
        statusText = ""
        errorMessage = nil
    }

    func start() {
        guard !items.isEmpty, !isConverting else { return }
        isConverting = true
        progress = 0
        outputs = []
        errorMessage = nil
        statusText = L("正在转换…")
        let list = items
        let fmt = format
        let q = quality
        let edge = maxEdge
        let dir = outputDir
        Task { @MainActor in
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            var fails: [String] = []
            for (i, item) in list.enumerated() {
                let res = await Task.detached(priority: .userInitiated) {
                    Self.convertOne(url: item.url, format: fmt, quality: q, maxEdge: edge, outDir: dir)
                }.value
                switch res {
                case .success(let out):
                    self.outputs.append(out)
                case .failure(let msg):
                    fails.append("\(item.name)：\(msg.message)")
                }
                self.progress = Double(i + 1) / Double(list.count)
                self.statusText = LF("正在转换 %@ / %@", String(i + 1), String(list.count))
            }
            self.isConverting = false
            if fails.isEmpty {
                self.statusText = LF("转换完成 · %@ 张", String(self.outputs.count))
            } else {
                self.statusText = LF("完成 %@ 张，失败 %@ 张", String(self.outputs.count), String(fails.count))
                self.errorMessage = fails.prefix(4).joined(separator: "\n")
            }
        }
    }

    func revealOutputs() {
        if outputs.isEmpty {
            NSWorkspace.shared.open(outputDir)
        } else {
            NSWorkspace.shared.activateFileViewerSelecting(outputs.map { $0.url })
        }
    }

    private static func meta(of url: URL) -> (Int, Int, Int64) {
        var w = 0
        var h = 0
        if let src = CGImageSourceCreateWithURL(url as CFURL, nil),
           let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] {
            w = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
            h = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        }
        let bytes = ((try? FileManager.default.attributesOfItem(atPath: url.path)[.size]) as? NSNumber)?.int64Value ?? 0
        return (w, h, bytes)
    }

    nonisolated static func convertOne(url: URL, format: ImageOutputFormat, quality: Double, maxEdge: Int, outDir: URL) -> Result<ImageConvertOutput, ImageConvertError> {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return .failure(ImageConvertError(message: "无法读取图片"))
        }
        var origW = 0
        var origH = 0
        if let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] {
            origW = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
            origH = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        }
        let origMax = max(origW, origH)
        let targetMax = maxEdge > 0 ? min(maxEdge, max(origMax, 1)) : max(origMax, 1)
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: targetMax
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else {
            return .failure(ImageConvertError(message: "无法解码图片"))
        }
        let base = url.deletingPathExtension().lastPathComponent
        let dest = uniqueOutput(outDir, "\(base).\(format.ext)")
        let fm = FileManager.default
        try? fm.removeItem(at: dest)
        let q = max(0, min(1, quality))

        if format == .webp {
            if let err = encodeWebP(cg: cg, quality: q, dest: dest) {
                try? fm.removeItem(at: dest)
                return .failure(ImageConvertError(message: err))
            }
        } else {
            guard let uti = format.utType.identifier as CFString?,
                  let dst = CGImageDestinationCreateWithURL(dest as CFURL, uti, 1, nil) else {
                return .failure(ImageConvertError(message: "系统不支持输出 \(format.title)"))
            }
            var props: [CFString: Any] = [:]
            if format == .jpeg || format == .heic {
                props[kCGImageDestinationLossyCompressionQuality] = q
            }
            CGImageDestinationAddImage(dst, cg, props as CFDictionary)
            guard CGImageDestinationFinalize(dst) else {
                // HEIC 编码失败时回退 sips
                if format == .heic, encodeWithSips(cg: cg, dest: dest, quality: q) {
                    // ok
                } else {
                    try? fm.removeItem(at: dest)
                    return .failure(ImageConvertError(message: "写入 \(format.title) 失败"))
                }
                let bytes = (try? fm.attributesOfItem(atPath: dest.path)[.size] as? NSNumber)?.int64Value ?? 0
                return .success(ImageConvertOutput(url: dest, width: cg.width, height: cg.height, bytes: bytes))
            }
        }
        let bytes = (try? fm.attributesOfItem(atPath: dest.path)[.size] as? NSNumber)?.int64Value ?? 0
        return .success(ImageConvertOutput(url: dest, width: cg.width, height: cg.height, bytes: bytes))
    }

    nonisolated private static func uniqueOutput(_ dir: URL, _ name: String) -> URL {
        let fm = FileManager.default
        var u = dir.appendingPathComponent(name)
        let ext = u.pathExtension
        let base = u.deletingPathExtension().lastPathComponent
        var i = 2
        while fm.fileExists(atPath: u.path) {
            u = dir.appendingPathComponent("\(base) (\(i))" + (ext.isEmpty ? "" : ".\(ext)"))
            i += 1
        }
        return u
    }

    nonisolated private static func writeTempPNG(_ cg: CGImage) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("shoubian-convert-\(UUID().uuidString).png")
        guard let dst = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dst, cg, nil)
        return CGImageDestinationFinalize(dst) ? url : nil
    }

    nonisolated private static func encodeWebP(cg: CGImage, quality: Double, dest: URL) -> String? {
        guard let tmp = writeTempPNG(cg) else { return "无法准备临时图片" }
        defer { try? FileManager.default.removeItem(at: tmp) }
        let q = Int(max(0, min(1, quality)) * 100)
        let candidates = ["/opt/homebrew/bin/cwebp", "/usr/local/bin/cwebp"]
        if let cwebp = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: cwebp)
            p.arguments = ["-quiet", "-q", String(q), tmp.path, "-o", dest.path]
            p.standardOutput = Pipe()
            p.standardError = Pipe()
            do {
                try p.run()
                p.waitUntilExit()
                if p.terminationStatus == 0, FileManager.default.fileExists(atPath: dest.path) { return nil }
            } catch {}
        }
        if let ff = VideoCutEngine.ffmpegPath {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: ff)
            p.arguments = ["-y", "-loglevel", "error", "-i", tmp.path, "-c:v", "libwebp", "-quality", String(q), dest.path]
            p.standardOutput = Pipe()
            p.standardError = Pipe()
            do {
                try p.run()
                p.waitUntilExit()
                if p.terminationStatus == 0, FileManager.default.fileExists(atPath: dest.path) { return nil }
            } catch {}
        }
        return "WebP 编码需要 cwebp 或带 libwebp 的 ffmpeg"
    }

    nonisolated private static func encodeWithSips(cg: CGImage, dest: URL, quality: Double) -> Bool {
        guard let tmp = writeTempPNG(cg) else { return false }
        defer { try? FileManager.default.removeItem(at: tmp) }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/sips")
        p.arguments = ["-s", "format", "heic", "-s", "formatOptions", String(Int(max(0, min(1, quality)) * 100)), tmp.path, "--out", dest.path]
        p.standardOutput = Pipe()
        p.standardError = Pipe()
        do {
            try p.run()
            p.waitUntilExit()
            return p.terminationStatus == 0 && FileManager.default.fileExists(atPath: dest.path)
        } catch { return false }
    }
}
