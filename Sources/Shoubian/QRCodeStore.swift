import Foundation
import SwiftUI
import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import Vision

struct QRScanError: Error {
    let message: String
}

@MainActor
final class QRCodeStore: ObservableObject {
    enum Mode: String, CaseIterable, Identifiable {
        case generate, scan
        var id: String { rawValue }
        var title: String { self == .generate ? "生成二维码" : "识别二维码" }
        var icon: String { self == .generate ? "qrcode" : "qrcode.viewfinder" }
    }

    @Published var mode: Mode = .generate

    // 生成
    @Published var text = "https://github.com/jonnyman12345/shoubian"
    @Published var correction = "M"
    @Published var pixelSize = 512
    @Published var image: NSImage?
    @Published var generateStatus = ""
    @Published var errorMessage: String?

    // 识别
    @Published var scannedText = ""
    @Published var preview: NSImage?
    @Published var previewURL: URL?
    @Published var scanStatus = ""
    @Published var isScanning = false
    @Published var scanError: String?

    static var outputDirectory: URL {
        let base = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? FileManager.default.homeDirectoryForCurrentUser
        let dir = base.appendingPathComponent("手边二维码", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func generate() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            image = nil
            generateStatus = L("输入文字或链接后生成二维码")
            return
        }
        guard let data = trimmed.data(using: .utf8) else {
            errorMessage = L("文字无法编码为 UTF-8")
            return
        }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = data
        filter.correctionLevel = correction
        guard let output = filter.outputImage else {
            errorMessage = L("生成二维码失败")
            return
        }
        let extent = output.extent.integral
        let side = max(extent.width, extent.height)
        let scale = CGFloat(max(128, pixelSize)) / side
        let scaled = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale)).samplingNearest()
        let color = CIFilter.falseColor()
        color.inputImage = scaled
        color.color0 = CIColor.black
        color.color1 = CIColor.white
        guard let colored = color.outputImage else {
            errorMessage = L("生成二维码失败")
            return
        }
        let ctx = CIContext()
        guard let cg = ctx.createCGImage(colored, from: colored.extent) else {
            errorMessage = L("渲染二维码失败")
            return
        }
        image = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        errorMessage = nil
        generateStatus = LF("已生成 · %@ × %@ px · 纠错 %@", String(cg.width), String(cg.height), correction)
    }

    func savePNG() {
        guard let image, let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            errorMessage = L("还没有生成二维码")
            return
        }
        let rep = NSBitmapImageRep(cgImage: cg)
        guard let data = rep.representation(using: .png, properties: [:]) else {
            errorMessage = L("无法编码 PNG")
            return
        }
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmmss"
        var url = Self.outputDirectory.appendingPathComponent("二维码-\(f.string(from: Date())).png")
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = Self.outputDirectory.appendingPathComponent("二维码-\(f.string(from: Date()))-\(n).png")
            n += 1
        }
        do {
            try data.write(to: url, options: .atomic)
            generateStatus = LF("已保存 · %@", url.lastPathComponent)
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            errorMessage = LF("保存失败：%@", error.localizedDescription)
        }
    }

    func copyImage() {
        guard let image else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([image])
        generateStatus = L("二维码已复制到剪贴板")
    }

    func captureScreen() {
        guard !isScanning else { return }
        if !CGPreflightScreenCaptureAccess() {
            _ = CGRequestScreenCaptureAccess()
            scanError = L("无法截屏：手边还没有「屏幕录制」权限。请到 系统设置 → 隐私与安全性 → 屏幕录制 勾选「手边」，然后完全退出并重新打开手边。临时替代：用系统截图（⌘⇧4）后点「粘贴图片」。")
            scanStatus = L("缺少屏幕录制权限")
            return
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("shoubian-qr-\(UUID().uuidString).png")
        isScanning = true
        scanError = nil
        scanStatus = L("请在屏幕上框选二维码区域…")
        Task.detached(priority: .userInitiated) {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            p.arguments = ["-i", "-x", url.path]
            do {
                try p.run()
                p.waitUntilExit()
            } catch {
                await MainActor.run {
                    self.isScanning = false
                    self.scanError = LF("无法启动截屏：%@", error.localizedDescription)
                    self.scanStatus = ""
                }
                return
            }
            let ok = p.terminationStatus == 0 && FileManager.default.fileExists(atPath: url.path)
            await MainActor.run {
                if ok {
                    self.scan(url)
                } else {
                    self.isScanning = false
                    self.scanStatus = ""
                    self.scanError = L("已取消截屏（或未选择区域）")
                }
            }
        }
    }

    func pasteImage() {
        let pb = NSPasteboard.general
        guard let img = NSImage(pasteboard: pb), let tiff = img.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else {
            scanError = L("剪贴板里没有图片")
            return
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("shoubian-qr-\(UUID().uuidString).png")
        do {
            try png.write(to: url)
            scan(url)
        } catch {
            scanError = LF("写入临时图片失败：%@", error.localizedDescription)
        }
    }

    func scan(_ url: URL) {
        previewURL = url
        preview = NSImage(contentsOf: url)
        scannedText = ""
        scanError = nil
        isScanning = true
        scanStatus = L("正在识别二维码…")
        let path = url.path
        Task.detached(priority: .userInitiated) {
            let res = QRCodeStore.scanFile(path)
            await MainActor.run {
                self.isScanning = false
                switch res {
                case .success(let s):
                    self.scannedText = s
                    self.scanStatus = L("识别成功")
                case .failure(let e):
                    self.scanError = e.message
                    self.scanStatus = L("没有识别到二维码")
                }
            }
        }
    }

    nonisolated static func scanFile(_ path: String) -> Result<String, QRScanError> {
        guard let img = NSImage(contentsOfFile: path),
              let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return .failure(QRScanError(message: L("无法读取图片")))
        }
        let req = VNDetectBarcodesRequest()
        req.symbologies = [.qr]
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        do {
            try handler.perform([req])
        } catch {
            return .failure(QRScanError(message: error.localizedDescription))
        }
        let values = (req.results ?? []).compactMap { $0.payloadStringValue }.filter { !$0.isEmpty }
        if let first = values.first { return .success(first) }
        return .failure(QRScanError(message: L("没有识别到二维码")))
    }

    var scannedLink: URL? {
        let t = scannedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let u = URL(string: t), let scheme = u.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
        return u
    }
}
