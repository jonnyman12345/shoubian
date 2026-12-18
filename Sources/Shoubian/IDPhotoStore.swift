import SwiftUI
import AppKit
import Vision
import CoreImage
import ImageIO
import UniformTypeIdentifiers

// MARK: - Specs

struct IDPhotoSpec: Identifiable, Hashable {
    let id: String
    let name: String
    let shortName: String
    let widthMM: Double
    let heightMM: Double

    var pixelSize: CGSize {
        CGSize(width: (widthMM / 25.4 * 300).rounded(), height: (heightMM / 25.4 * 300).rounded())
    }

    static let all: [IDPhotoSpec] = [
        IDPhotoSpec(id: "one", name: "一寸　　　25 × 35 mm", shortName: "一寸", widthMM: 25, heightMM: 35),
        IDPhotoSpec(id: "small1", name: "小一寸　　22 × 32 mm", shortName: "小一寸", widthMM: 22, heightMM: 32),
        IDPhotoSpec(id: "big1", name: "大一寸　　33 × 48 mm", shortName: "大一寸", widthMM: 33, heightMM: 48),
        IDPhotoSpec(id: "two", name: "二寸　　　35 × 49 mm", shortName: "二寸", widthMM: 35, heightMM: 49),
        IDPhotoSpec(id: "small2", name: "小二寸　　35 × 45 mm", shortName: "小二寸", widthMM: 35, heightMM: 45),
        IDPhotoSpec(id: "passport", name: "护照 / 签证　33 × 48 mm", shortName: "护照", widthMM: 33, heightMM: 48),
        IDPhotoSpec(id: "social", name: "社保卡　　26 × 32 mm", shortName: "社保卡", widthMM: 26, heightMM: 32)
    ]
}

enum IDBackground: String, CaseIterable, Identifiable {
    case white = "白底"
    case blue = "蓝底"
    case red = "红底"

    var id: String { rawValue }

    var nsColor: NSColor {
        switch self {
        case .white: return NSColor(calibratedWhite: 1.0, alpha: 1)
        case .blue: return NSColor(calibratedRed: 67 / 255, green: 142 / 255, blue: 219 / 255, alpha: 1)
        case .red: return NSColor(calibratedRed: 215 / 255, green: 0, blue: 30 / 255, alpha: 1)
        }
    }

    var cgColor: CGColor { nsColor.cgColor }
}

enum IDOutputFormat: String, CaseIterable, Identifiable {
    case jpg = "JPG"
    case png = "PNG"

    var id: String { rawValue }
    var ext: String { self == .jpg ? "jpg" : "png" }
    var utType: UTType { self == .jpg ? .jpeg : .png }
}

// MARK: - Vision helpers

enum IDPhotoProcessor {
    static func loadCGImage(url: URL, maxPixel: Int = 4000) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceShouldCacheImmediately: true
        ]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
    }

    /// Largest face bounding box, normalized (origin bottom-left).
    static func detectFace(in cg: CGImage) -> CGRect? {
        let request = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: cg, orientation: .up, options: [:])
        try? handler.perform([request])
        let faces = request.results ?? []
        return faces.max { a, b in
            let aa = a.boundingBox.width * a.boundingBox.height
            let bb = b.boundingBox.width * b.boundingBox.height
            return aa < bb
        }?.boundingBox
    }

    /// Subject cutout with transparent background (Vision foreground mask + CIBlendWithMask).
    static func makeCutout(of cg: CGImage) -> CGImage? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: cg, orientation: .up, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return nil
        }
        guard let obs = request.results?.first, !obs.allInstances.isEmpty else { return nil }
        guard let maskBuffer = try? obs.generateScaledMaskForImage(forInstances: obs.allInstances, from: handler) else {
            return nil
        }
        let input = CIImage(cgImage: cg)
        let mask = CIImage(cvPixelBuffer: maskBuffer)
        guard let filter = CIFilter(name: "CIBlendWithMask") else { return nil }
        filter.setValue(input, forKey: kCIInputImageKey)
        let clear = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0)).cropped(to: input.extent)
        filter.setValue(clear, forKey: kCIInputBackgroundImageKey)
        filter.setValue(mask, forKey: kCIInputMaskImageKey)
        guard let output = filter.outputImage?.cropped(to: input.extent) else { return nil }
        let ci = CIContext(options: nil)
        return ci.createCGImage(output, from: output.extent)
    }
}

// MARK: - Store

@MainActor
final class IDPhotoStore: ObservableObject {
    @Published var sourceURL: URL?
    @Published var sourceImage: CGImage?
    @Published var cutoutImage: CGImage?
    @Published var cutoutFailed = false
    @Published var removeBackground = true
    @Published var spec: IDPhotoSpec = IDPhotoSpec.all[0] {
        didSet { syncDefaultName() }
    }
    @Published var background: IDBackground = .white
    @Published var zoom: CGFloat = 1.0
    @Published var offsetX: CGFloat = 0
    @Published var offsetY: CGFloat = 0
    @Published var faceBox: CGRect?
    @Published var isProcessing = false
    @Published var format: IDOutputFormat = .jpg {
        didSet { syncDefaultName() }
    }
    @Published var outputName = "证件照_一寸.jpg"
    @Published var outputDir: URL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Downloads", isDirectory: true)
    @Published var revealAfter = true
    @Published var lastOutput: URL?
    @Published var errorMessage: String?
    @Published var infoText = ""
    private var loadSeq = 0

    func load(url: URL) {
        loadSeq += 1
        let seq = loadSeq
        sourceURL = url
        sourceImage = nil
        cutoutImage = nil
        cutoutFailed = false
        faceBox = nil
        zoom = 1
        offsetX = 0
        offsetY = 0
        lastOutput = nil
        errorMessage = nil
        isProcessing = true
        infoText = "正在分析照片…"
        let wantCutout = removeBackground
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let cg = IDPhotoProcessor.loadCGImage(url: url)
            var face: CGRect?
            var cut: CGImage?
            if let cg {
                face = IDPhotoProcessor.detectFace(in: cg)
                if wantCutout {
                    cut = IDPhotoProcessor.makeCutout(of: cg)
                }
            }
            DispatchQueue.main.async {
                guard let self, seq == self.loadSeq else { return }
                self.isProcessing = false
                guard let cg else {
                    self.errorMessage = "无法读取这张图片，请换一张 JPG / PNG / HEIC 照片。"
                    self.infoText = ""
                    return
                }
                self.sourceImage = cg
                self.faceBox = face
                self.cutoutImage = cut
                self.cutoutFailed = wantCutout && cut == nil
                if face != nil {
                    self.infoText = "已识别人脸，已自动构图"
                } else {
                    self.infoText = "未识别人脸，可用下方滑块手动调整"
                }
            }
        }
    }

    func prepareCutoutIfNeeded() {
        guard removeBackground, cutoutImage == nil, let cg = sourceImage else { return }
        if cutoutFailed { cutoutFailed = false }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let cut = IDPhotoProcessor.makeCutout(of: cg)
            DispatchQueue.main.async {
                guard let self else { return }
                self.cutoutImage = cut
                self.cutoutFailed = cut == nil
            }
        }
    }

    func resetFraming() {
        zoom = 1
        offsetX = 0
        offsetY = 0
    }

    func syncDefaultName() {
        let trimmed = outputName.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.hasPrefix("证件照") {
            outputName = "证件照_\(spec.shortName).\(format.ext)"
        }
    }

    private func normalizedName() -> String {
        var n = outputName.trimmingCharacters(in: .whitespacesAndNewlines)
        if n.isEmpty { n = "证件照_\(spec.shortName)" }
        let suffix = "." + format.ext
        if !n.lowercased().hasSuffix(suffix) { n += suffix }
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

    /// Render the final ID photo at the spec's pixel size (300 DPI based).
    func renderPhoto() -> CGImage? {
        guard let base = sourceImage else { return nil }
        let img: CGImage = (removeBackground && cutoutImage != nil) ? cutoutImage! : base
        let outSize = spec.pixelSize
        let W = outSize.width
        let H = outSize.height
        let w = Int(W)
        let h = Int(H)
        guard w > 0, h > 0,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return nil
        }
        ctx.interpolationQuality = .high
        ctx.setFillColor(background.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))

        let iw = CGFloat(img.width)
        let ih = CGFloat(img.height)
        let z = max(0.6, min(2.0, zoom))
        if let face = faceBox {
            let fcx = (face.midX) * iw
            let fcy = (face.midY) * ih
            let fh = face.height * ih
            let scale = fh > 1 ? (0.42 * z * H) / fh : 1
            let tx = (0.5 + offsetX) * W
            let ty = (0.50 + offsetY) * H
            let rx = tx - fcx * scale
            let ry = ty - fcy * scale
            ctx.draw(img, in: CGRect(x: rx, y: ry, width: iw * scale, height: ih * scale))
        } else {
            let scale = max(W / iw, H / ih) * z
            let dw = iw * scale
            let dh = ih * scale
            let rx = (W - dw) / 2 + offsetX * W
            let ry = (H - dh) / 2 + offsetY * H
            ctx.draw(img, in: CGRect(x: rx, y: ry, width: dw, height: dh))
        }
        return ctx.makeImage()
    }

    @discardableResult
    func export() -> Bool {
        guard let cg = renderPhoto() else {
            errorMessage = "还没有可保存的照片。"
            return false
        }
        let url = uniqueURL(dir: outputDir, name: normalizedName())
        let fmt = format
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, fmt.utType.identifier as CFString, 1, nil) else {
            errorMessage = "无法写入文件，请检查保存位置。"
            return false
        }
        var props: [CFString: Any] = [
            kCGImagePropertyDPIWidth: 300,
            kCGImagePropertyDPIHeight: 300
        ]
        if fmt == .jpg {
            props[kCGImageDestinationLossyCompressionQuality] = 0.95
        }
        CGImageDestinationAddImage(dest, cg, props as CFDictionary)
        if CGImageDestinationFinalize(dest) {
            lastOutput = url
            errorMessage = nil
            return true
        }
        errorMessage = "保存失败，请重试。"
        return false
    }

    func chooseOutputDir() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.canChooseFiles = false
        p.canCreateDirectories = true
        p.directoryURL = outputDir
        p.prompt = "选择"
        p.title = "选择保存位置"
        if p.runModal() == .OK, let u = p.url {
            outputDir = u
        }
    }
}
