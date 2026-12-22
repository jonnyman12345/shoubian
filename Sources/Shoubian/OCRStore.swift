import Foundation
import SwiftUI
import AppKit
import Vision

@MainActor
final class OCRStore: ObservableObject {
    @Published var imageURL: URL?
    @Published var preview: NSImage?
    @Published var text: String = ""
    @Published var isWorking = false
    @Published var statusText: String = ""
    @Published var errorMessage: String?

    func load(_ url: URL) {
        imageURL = url
        preview = NSImage(contentsOf: url)
        text = ""
        errorMessage = nil
        statusText = LF("已载入 %@", url.lastPathComponent)
        recognize()
    }

    func captureScreen() {
        guard !isWorking else { return }
        // 没有屏幕录制权限时，screencapture 可能只写出空白/桌面壁纸，导致 OCR 识别不到文字。
        if !CGPreflightScreenCaptureAccess() {
            _ = CGRequestScreenCaptureAccess()
            errorMessage = L("无法截屏：手边还没有「屏幕录制」权限。请到 系统设置 → 隐私与安全性 → 屏幕录制 勾选「手边」，然后完全退出并重新打开手边。临时替代：用系统截图（⌘⇧4）后点「粘贴图片」。")
            statusText = L("缺少屏幕录制权限")
            return
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("shoubian-ocr-\(UUID().uuidString).png")
        isWorking = true
        errorMessage = nil
        statusText = L("请在屏幕上框选要识别的区域…")
        Task.detached(priority: .userInitiated) {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            p.arguments = ["-i", "-x", url.path]
            do {
                try p.run()
                p.waitUntilExit()
            } catch {
                await MainActor.run {
                    self.isWorking = false
                    self.errorMessage = LF("无法启动截屏：%@", error.localizedDescription)
                    self.statusText = ""
                }
                return
            }
            let ok = p.terminationStatus == 0 && FileManager.default.fileExists(atPath: url.path)
            await MainActor.run {
                if ok {
                    self.imageURL = url
                    self.preview = NSImage(contentsOf: url)
                    self.recognize()
                } else {
                    self.isWorking = false
                    self.statusText = ""
                    self.errorMessage = L("已取消截屏（或未选择区域）")
                }
            }
        }
    }

    func pasteImage() {
        let pb = NSPasteboard.general
        guard let img = NSImage(pasteboard: pb), let tiff = img.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else {
            errorMessage = L("剪贴板里没有图片")
            return
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("shoubian-ocr-\(UUID().uuidString).png")
        do {
            try png.write(to: url)
            load(url)
        } catch {
            errorMessage = LF("写入临时图片失败：%@", error.localizedDescription)
        }
    }

    func recognize() {
        guard let url = imageURL else { return }
        errorMessage = nil
        isWorking = true
        statusText = L("正在识别文字…")
        let path = url.path
        Task.detached(priority: .userInitiated) {
            let result: Result<String, Error> = OCRStore.recognizeFile(path)
            await MainActor.run {
                self.isWorking = false
                switch result {
                case .success(let t):
                    self.text = t
                    let n = t.filter { !$0.isWhitespace }.count
                    self.statusText = n > 0 ? LF("识别完成 · %@ 字", String(n)) : L("没有识别到文字")
                case .failure(let e):
                    self.errorMessage = LF("识别失败：%@", e.localizedDescription)
                    self.statusText = L("识别失败")
                }
            }
        }
    }

    nonisolated static func recognizeFile(_ path: String) -> Result<String, Error> {
        guard let img = NSImage(contentsOfFile: path),
              let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return .failure(NSError(domain: "ShoubianOCR", code: 1, userInfo: [NSLocalizedDescriptionKey: L("无法读取图片")]))
        }
        func runOCR(level: VNRequestTextRecognitionLevel, correction: Bool) -> (observations: [VNRecognizedTextObservation], error: Error?) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = level
            request.usesLanguageCorrection = correction
            request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
            let handler = VNImageRequestHandler(cgImage: cg, options: [:])
            do {
                try handler.perform([request])
                return (request.results ?? [], nil)
            } catch {
                return ([], error)
            }
        }
        var run = runOCR(level: .accurate, correction: true)
        if let err = run.error { return .failure(err) }
        if run.observations.isEmpty {
            // 少量艺术字 / 小字 / 特殊背景时 accurate 模式可能没结果，换 fast 模式再试一次
            run = runOCR(level: .fast, correction: false)
            if let err = run.error { return .failure(err) }
        }
        let obs = run.observations.sorted { a, b in
            let ay = a.boundingBox.midY, by = b.boundingBox.midY
            if abs(ay - by) > 0.015 { return ay > by }
            return a.boundingBox.minX < b.boundingBox.minX
        }
        var lines: [String] = []
        for o in obs {
            guard let cand = o.topCandidates(1).first else { continue }
            let s = cand.string.trimmingCharacters(in: .whitespacesAndNewlines)
            if !s.isEmpty { lines.append(s) }
        }
        if ProcessInfo.processInfo.environment["SHOUBIAN_DEBUG_OCR"] == "1" {
            FileHandle.standardError.write("OCR debug: \(cg.width)x\(cg.height) observations=\(obs.count) lines=\(lines.count)\n".data(using: .utf8)!)
        }
        return .success(lines.joined(separator: "\n"))
    }
}
