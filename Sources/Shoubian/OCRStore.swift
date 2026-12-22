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
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return .failure(error)
        }
        let obs = (request.results ?? []).sorted { a, b in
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
        return .success(lines.joined(separator: "\n"))
    }
}
