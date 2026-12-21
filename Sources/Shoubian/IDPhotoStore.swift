import SwiftUI
import AppKit
import Vision
import CoreImage
import ImageIO
import UniformTypeIdentifiers

// MARK: - Specs

struct IDPhotoSpec: Identifiable, Hashable {
    let id: String
    let region: String
    let shortName: String
    let widthMM: Double
    let heightMM: Double
    let note: String

    var pixelSize: CGSize {
        CGSize(width: (widthMM / 25.4 * 300).rounded(), height: (heightMM / 25.4 * 300).rounded())
    }

    var name: String {
        let sn = L(shortName)
        if abs(widthMM - 50.8) < 0.01 && abs(heightMM - 50.8) < 0.01 {
            return "\(sn)　2×2 in"
        }
        return "\(sn)　\(Int(widthMM.rounded()))×\(Int(heightMM.rounded()))mm"
    }

    static let regions: [String] = ["中国证件", "亚洲", "欧洲", "美洲", "大洋洲", "中东与非洲"]

    static let all: [IDPhotoSpec] = [
        // 中国证件
        IDPhotoSpec(id: "one", region: "中国证件", shortName: "一寸", widthMM: 25, heightMM: 35, note: "标准一寸 · 25 × 35 mm"),
        IDPhotoSpec(id: "small1", region: "中国证件", shortName: "小一寸", widthMM: 22, heightMM: 32, note: "小一寸 · 22 × 32 mm"),
        IDPhotoSpec(id: "big1", region: "中国证件", shortName: "大一寸", widthMM: 33, heightMM: 48, note: "大一寸 · 33 × 48 mm"),
        IDPhotoSpec(id: "two", region: "中国证件", shortName: "二寸", widthMM: 35, heightMM: 49, note: "标准二寸 · 35 × 49 mm"),
        IDPhotoSpec(id: "small2", region: "中国证件", shortName: "小二寸", widthMM: 35, heightMM: 45, note: "小二寸 · 35 × 45 mm"),
        IDPhotoSpec(id: "social", region: "中国证件", shortName: "社保卡", widthMM: 26, heightMM: 32, note: "社保卡 · 26 × 32 mm · 白底"),
        IDPhotoSpec(id: "cnpass", region: "中国证件", shortName: "中国护照", widthMM: 33, heightMM: 48, note: "护照 / 旅行证 / 中国签证 · 白底 · 头部高 28–33 mm"),
        IDPhotoSpec(id: "hk", region: "中国证件", shortName: "香港护照", widthMM: 40, heightMM: 50, note: "香港特区护照 / 签证 · 白底"),
        IDPhotoSpec(id: "tw", region: "中国证件", shortName: "台湾护照", widthMM: 35, heightMM: 45, note: "台湾护照 / 入台证 · 白底"),
        // 亚洲
        IDPhotoSpec(id: "jp", region: "亚洲", shortName: "日本签证", widthMM: 45, heightMM: 45, note: "日本签证 / 护照 · 白底 · 头部高约 32–36 mm"),
        IDPhotoSpec(id: "kr", region: "亚洲", shortName: "韩国签证", widthMM: 35, heightMM: 45, note: "韩国签证 / 护照 · 白底"),
        IDPhotoSpec(id: "sg", region: "亚洲", shortName: "新加坡签证", widthMM: 35, heightMM: 45, note: "新加坡签证 / 护照 · 白底"),
        IDPhotoSpec(id: "my", region: "亚洲", shortName: "马来西亚签证", widthMM: 35, heightMM: 50, note: "马来西亚签证 / 护照 · 白底或蓝底"),
        IDPhotoSpec(id: "th", region: "亚洲", shortName: "泰国签证", widthMM: 35, heightMM: 45, note: "泰国签证 / 护照 · 白底"),
        IDPhotoSpec(id: "vn", region: "亚洲", shortName: "越南签证", widthMM: 40, heightMM: 60, note: "越南签证 / 护照 · 白底 · 4 × 6 cm"),
        IDPhotoSpec(id: "id", region: "亚洲", shortName: "印尼签证", widthMM: 35, heightMM: 45, note: "印尼签证 / 护照 · 白底或红底"),
        IDPhotoSpec(id: "ph", region: "亚洲", shortName: "菲律宾签证", widthMM: 35, heightMM: 45, note: "菲律宾签证 / 护照 · 白底"),
        IDPhotoSpec(id: "in", region: "亚洲", shortName: "印度签证", widthMM: 50.8, heightMM: 50.8, note: "2 × 2 in（51×51 mm）· 白底 · 头部高 25–35 mm"),
        IDPhotoSpec(id: "kh", region: "亚洲", shortName: "柬埔寨签证", widthMM: 35, heightMM: 45, note: "柬埔寨签证 · 白底"),
        IDPhotoSpec(id: "lk", region: "亚洲", shortName: "斯里兰卡签证", widthMM: 35, heightMM: 45, note: "斯里兰卡签证 · 白底"),
        IDPhotoSpec(id: "pk", region: "亚洲", shortName: "巴基斯坦签证", widthMM: 35, heightMM: 45, note: "巴基斯坦签证 · 白底"),
        IDPhotoSpec(id: "bd", region: "亚洲", shortName: "孟加拉签证", widthMM: 45, heightMM: 55, note: "孟加拉签证 · 白底 · 4.5 × 5.5 cm"),
        IDPhotoSpec(id: "np", region: "亚洲", shortName: "尼泊尔签证", widthMM: 35, heightMM: 45, note: "尼泊尔签证 · 白底"),
        IDPhotoSpec(id: "kz", region: "亚洲", shortName: "哈萨克斯坦签证", widthMM: 35, heightMM: 45, note: "哈萨克斯坦签证 · 白底"),
        // 欧洲
        IDPhotoSpec(id: "schengen", region: "欧洲", shortName: "申根签证", widthMM: 35, heightMM: 45, note: "法 / 德 / 意 / 西 / 荷 / 瑞士等 · 白底 · 头部高 70–80%"),
        IDPhotoSpec(id: "uk", region: "欧洲", shortName: "英国签证", widthMM: 35, heightMM: 45, note: "英国签证 / 护照 · 浅色底 · 头部高 29–34 mm"),
        IDPhotoSpec(id: "ie", region: "欧洲", shortName: "爱尔兰签证", widthMM: 35, heightMM: 45, note: "爱尔兰签证 · 白底"),
        IDPhotoSpec(id: "ru", region: "欧洲", shortName: "俄罗斯签证", widthMM: 35, heightMM: 45, note: "俄罗斯签证 / 护照 · 白底"),
        IDPhotoSpec(id: "tr", region: "欧洲", shortName: "土耳其签证", widthMM: 50, heightMM: 60, note: "土耳其签证 / 护照 · 白底 · 5 × 6 cm"),
        IDPhotoSpec(id: "ua", region: "欧洲", shortName: "乌克兰签证", widthMM: 35, heightMM: 45, note: "乌克兰签证 · 白底"),
        IDPhotoSpec(id: "rs", region: "欧洲", shortName: "塞尔维亚签证", widthMM: 35, heightMM: 45, note: "塞尔维亚签证 · 白底"),
        // 美洲
        IDPhotoSpec(id: "us", region: "美洲", shortName: "美国签证", widthMM: 50.8, heightMM: 50.8, note: "2 × 2 in（51×51 mm）· 白底 · 头部高 50–69%"),
        IDPhotoSpec(id: "ca", region: "美洲", shortName: "加拿大签证", widthMM: 35, heightMM: 45, note: "加拿大签证 / 护照 · 白底 · 头部高 31–36 mm"),
        IDPhotoSpec(id: "br", region: "美洲", shortName: "巴西签证", widthMM: 50, heightMM: 70, note: "巴西签证 / 护照 · 白底 · 5 × 7 cm"),
        IDPhotoSpec(id: "mx", region: "美洲", shortName: "墨西哥签证", widthMM: 35, heightMM: 45, note: "墨西哥签证 / 护照 · 白底"),
        IDPhotoSpec(id: "cl", region: "美洲", shortName: "智利签证", widthMM: 35, heightMM: 45, note: "智利签证 / 护照 · 白底"),
        IDPhotoSpec(id: "co", region: "美洲", shortName: "哥伦比亚签证", widthMM: 35, heightMM: 45, note: "哥伦比亚签证 · 白底"),
        IDPhotoSpec(id: "pe", region: "美洲", shortName: "秘鲁签证", widthMM: 35, heightMM: 45, note: "秘鲁签证 · 白底"),
        // 大洋洲
        IDPhotoSpec(id: "au", region: "大洋洲", shortName: "澳大利亚签证", widthMM: 35, heightMM: 45, note: "澳大利亚签证 / 护照 · 白底 · 头部高 32–36 mm"),
        IDPhotoSpec(id: "nz", region: "大洋洲", shortName: "新西兰签证", widthMM: 35, heightMM: 45, note: "新西兰签证 / 护照 · 白底 · 头部高 32–36 mm"),
        // 中东与非洲
        IDPhotoSpec(id: "ae", region: "中东与非洲", shortName: "阿联酋签证", widthMM: 43, heightMM: 55, note: "阿联酋签证 / 护照 · 白底 · 4.3 × 5.5 cm"),
        IDPhotoSpec(id: "sa", region: "中东与非洲", shortName: "沙特签证", widthMM: 40, heightMM: 60, note: "沙特签证 / 护照 · 白底 · 4 × 6 cm"),
        IDPhotoSpec(id: "qa", region: "中东与非洲", shortName: "卡塔尔签证", widthMM: 40, heightMM: 60, note: "卡塔尔签证 / 护照 · 白底"),
        IDPhotoSpec(id: "il", region: "中东与非洲", shortName: "以色列签证", widthMM: 50, heightMM: 50, note: "以色列签证 · 白底 · 5 × 5 cm"),
        IDPhotoSpec(id: "ir", region: "中东与非洲", shortName: "伊朗签证", widthMM: 35, heightMM: 45, note: "伊朗签证 · 白底"),
        IDPhotoSpec(id: "za", region: "中东与非洲", shortName: "南非签证", widthMM: 35, heightMM: 45, note: "南非签证 / 护照 · 白底"),
        IDPhotoSpec(id: "eg", region: "中东与非洲", shortName: "埃及签证", widthMM: 40, heightMM: 60, note: "埃及签证 · 白底 · 4 × 6 cm")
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
    @Published var outputName = isEnglishUI ? "ID_photo.jpg" : "证件照_一寸.jpg"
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
        infoText = L("正在分析照片…")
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
                    self.errorMessage = L("无法读取这张图片，请换一张 JPG / PNG / HEIC 照片。")
                    self.infoText = ""
                    return
                }
                self.sourceImage = cg
                self.faceBox = face
                self.cutoutImage = cut
                self.cutoutFailed = wantCutout && cut == nil
                if face != nil {
                    self.infoText = L("已识别人脸，已自动构图")
                } else {
                    self.infoText = L("未识别人脸，可用下方滑块手动调整")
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
        if trimmed.isEmpty || trimmed.hasPrefix("证件照") || trimmed.hasPrefix("ID_photo") {
            outputName = isEnglishUI ? "ID_photo_\(spec.id).\(format.ext)" : "证件照_\(spec.shortName).\(format.ext)"
        }
    }

    private func normalizedName() -> String {
        var n = outputName.trimmingCharacters(in: .whitespacesAndNewlines)
        if n.isEmpty { n = isEnglishUI ? "ID_photo_\(spec.id)" : "证件照_\(spec.shortName)" }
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
        renderPhoto(for: spec)
    }

    func renderPhoto(for targetSpec: IDPhotoSpec) -> CGImage? {
        guard let base = sourceImage else { return nil }
        let img: CGImage = (removeBackground && cutoutImage != nil) ? cutoutImage! : base
        let outSize = targetSpec.pixelSize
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
            errorMessage = L("还没有可保存的照片。")
            return false
        }
        let url = uniqueURL(dir: outputDir, name: normalizedName())
        let fmt = format
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, fmt.utType.identifier as CFString, 1, nil) else {
            errorMessage = L("无法写入文件，请检查保存位置。")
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
        errorMessage = L("保存失败，请重试。")
        return false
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
}

// MARK: - 6 寸相纸排版（8 张一寸 / 4 张二寸）

enum IDPhotoSheetLayout: String, CaseIterable, Identifiable {
    case oneInch8 = "8 张一寸（2 × 4）"
    case twoInch4 = "4 张二寸（2 × 2）"
    case autoCurrent = "自动排版（当前规格）"

    var id: String { rawValue }

    func title(for currentSpec: IDPhotoSpec) -> String {
        switch self {
        case .oneInch8: return "8 张一寸（2 × 4）"
        case .twoInch4: return "4 张二寸（2 × 2）"
        case .autoCurrent:
            let p = plan(for: currentSpec)
            return "自动排版 · \(p.spec.shortName) \(p.cols) × \(p.rows)"
        }
    }

    func plan(for currentSpec: IDPhotoSpec) -> IDPhotoSheetPlan {
        switch self {
        case .oneInch8:
            let s = IDPhotoSpec.all.first(where: { $0.id == "one" }) ?? currentSpec
            return IDPhotoSheetPlan(spec: s, cols: 2, rows: 4, landscape: false)
        case .twoInch4:
            let s = IDPhotoSpec.all.first(where: { $0.id == "two" }) ?? currentSpec
            return IDPhotoSheetPlan(spec: s, cols: 2, rows: 2, landscape: false)
        case .autoCurrent:
            return IDPhotoSheetPlan.best(for: currentSpec)
        }
    }
}

struct IDPhotoSheetPlan {
    let spec: IDPhotoSpec
    let cols: Int
    let rows: Int
    let landscape: Bool

    var count: Int { cols * rows }
    var pageWidthMM: CGFloat { landscape ? IDPhotoStore.sheetPageMM.height : IDPhotoStore.sheetPageMM.width }
    var pageHeightMM: CGFloat { landscape ? IDPhotoStore.sheetPageMM.width : IDPhotoStore.sheetPageMM.height }

    /// 6 寸相纸上能排下的最大网格（比较纵/横两种纸张方向，取更多张的一方；并列优先纵向）。
    static func best(for spec: IDPhotoSpec, gap: CGFloat = IDPhotoStore.sheetGapMM, minMargin: CGFloat = 3) -> IDPhotoSheetPlan {
        func grid(w: CGFloat, h: CGFloat) -> (Int, Int) {
            let sw = CGFloat(spec.widthMM)
            let sh = CGFloat(spec.heightMM)
            let c = Int(floor((w - 2 * minMargin + gap) / (sw + gap)))
            let r = Int(floor((h - 2 * minMargin + gap) / (sh + gap)))
            return (max(1, c), max(1, r))
        }
        let p = grid(w: IDPhotoStore.sheetPageMM.width, h: IDPhotoStore.sheetPageMM.height)
        let l = grid(w: IDPhotoStore.sheetPageMM.height, h: IDPhotoStore.sheetPageMM.width)
        if l.0 * l.1 > p.0 * p.1 {
            return IDPhotoSheetPlan(spec: spec, cols: l.0, rows: l.1, landscape: true)
        }
        return IDPhotoSheetPlan(spec: spec, cols: p.0, rows: p.1, landscape: false)
    }
}

enum IDPhotoSheetFormat: String, CaseIterable, Identifiable {
    case jpg = "JPG"
    case pdf = "PDF"

    var id: String { rawValue }
    var ext: String { self == .jpg ? "jpg" : "pdf" }
}

extension IDPhotoStore {
    static let sheetPageMM = CGSize(width: 102, height: 152)   // 6 寸相纸（4R）
    static let sheetGapMM: CGFloat = 2

    private func sheetPixel(_ mm: CGFloat) -> CGFloat { (mm / 25.4 * 300).rounded() }

    /// 把当前照片排到 6 寸相纸上（300 DPI）。预设为 8 张一寸 / 4 张二寸；当前规格自动排版支持全部 47 种规格。
    func renderSheet(layout: IDPhotoSheetLayout, cutLines: Bool) -> CGImage? {
        renderSheet(plan: layout.plan(for: spec), cutLines: cutLines)
    }

    func renderSheet(plan: IDPhotoSheetPlan, cutLines: Bool) -> CGImage? {
        guard let photo = renderPhoto(for: plan.spec) else { return nil }
        let pageW = Int(sheetPixel(plan.pageWidthMM))
        let pageH = Int(sheetPixel(plan.pageHeightMM))
        guard pageW > 0, pageH > 0,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: pageW, height: pageH, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return nil
        }
        ctx.interpolationQuality = .high
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: pageW, height: pageH))

        let pw = photo.width
        let ph = photo.height
        let gap = Int(sheetPixel(IDPhotoStore.sheetGapMM))
        let cols = plan.cols
        let rows = plan.rows
        let gridW = cols * pw + (cols - 1) * gap
        let gridH = rows * ph + (rows - 1) * gap
        let originX = (pageW - gridW) / 2
        let originY = (pageH - gridH) / 2

        for row in 0..<rows {
            for col in 0..<cols {
                let x = originX + col * (pw + gap)
                // CGContext 原点在左下角；第一行在最上方
                let y = originY + (rows - 1 - row) * (ph + gap)
                let rect = CGRect(x: x, y: y, width: pw, height: ph)
                ctx.draw(photo, in: rect)
                if cutLines {
                    let lw: CGFloat = 2
                    ctx.setStrokeColor(CGColor(red: 0.32, green: 0.32, blue: 0.34, alpha: 1))
                    ctx.setLineWidth(lw)
                    ctx.stroke(rect.insetBy(dx: lw / 2, dy: lw / 2))
                }
            }
        }
        return ctx.makeImage()
    }

    /// 导出排版 JPG（300 DPI）或 PDF（102 × 152 mm 页面）。
    @discardableResult
    func exportSheet(layout: IDPhotoSheetLayout, cutLines: Bool, format: IDPhotoSheetFormat,
                     dir: URL? = nil, baseName: String? = nil) -> URL? {
        guard let cg = renderSheet(layout: layout, cutLines: cutLines) else {
            errorMessage = L("还没有可排版的照片。")
            return nil
        }
        let targetDir = dir ?? outputDir
        let name = baseName ?? sheetDefaultName(layout: layout, format: format)
        let url = (try? FileManager.default.createDirectory(at: targetDir, withIntermediateDirectories: true)) != nil
            ? uniqueSheetURL(dir: targetDir, name: name) : targetDir.appendingPathComponent(name)
        if format == .jpg {
            guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
                errorMessage = L("无法写入文件，请检查保存位置。")
                return nil
            }
            let props: [CFString: Any] = [
                kCGImagePropertyDPIWidth: 300,
                kCGImagePropertyDPIHeight: 300,
                kCGImageDestinationLossyCompressionQuality: 0.95
            ]
            CGImageDestinationAddImage(dest, cg, props as CFDictionary)
            guard CGImageDestinationFinalize(dest) else {
                errorMessage = L("保存失败，请重试。")
                return nil
            }
        } else {
            var box = CGRect(x: 0, y: 0,
                             width: IDPhotoStore.sheetPageMM.width / 25.4 * 72,
                             height: IDPhotoStore.sheetPageMM.height / 25.4 * 72)
            guard let consumer = CGDataConsumer(url: url as CFURL),
                  let pdf = CGContext(consumer: consumer, mediaBox: &box, nil) else {
                errorMessage = L("无法写入 PDF，请检查保存位置。")
                return nil
            }
            pdf.beginPDFPage(nil)
            pdf.interpolationQuality = .high
            pdf.draw(cg, in: box)
            pdf.endPDFPage()
            pdf.closePDF()
        }
        errorMessage = nil
        return url
    }

    func sheetDefaultName(layout: IDPhotoSheetLayout, format: IDPhotoSheetFormat) -> String {
        let ext = format.ext
        if isEnglishUI {
            let p = layout.plan(for: spec)
            return "ID_photo_sheet_\(p.spec.id)_\(p.count).\(ext)"
        }
        switch layout {
        case .oneInch8: return "证件照排版_一寸8张.\(ext)"
        case .twoInch4: return "证件照排版_二寸4张.\(ext)"
        case .autoCurrent:
            let p = layout.plan(for: spec)
            return "证件照排版_\(p.spec.shortName)_\(p.count)张.\(ext)"
        }
    }

    private func uniqueSheetURL(dir: URL, name: String) -> URL {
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
}
