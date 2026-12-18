import Foundation
import CoreGraphics
import ImageIO

enum PDFBuildError: LocalizedError {
    case noImages
    case createFailed

    var errorDescription: String? {
        switch self {
        case .noImages: return "没有可合并的图片。"
        case .createFailed: return "无法创建 PDF 文件（请检查保存位置是否可写）。"
        }
    }
}

/// Builds a PDF from images using CoreGraphics (background-safe).
enum PDFBuilder {
    static let a4 = CGSize(width: 595.28, height: 841.89)
    static let letter = CGSize(width: 612, height: 792)

    static func build(items: [ImageItem], settings: PDFSettings, output: URL,
                      progress: ((Double) -> Void)? = nil) -> Result<URL, Error> {
        guard !items.isEmpty else { return .failure(PDFBuildError.noImages) }
        let step = max(1, settings.perPage)
        var pages: [[ImageItem]] = []
        var i = 0
        while i < items.count {
            pages.append(Array(items[i..<min(i + step, items.count)]))
            i += step
        }
        var defaultBox = CGRect(origin: .zero, size: a4)
        guard let consumer = CGDataConsumer(url: output as CFURL),
              let ctx = CGContext(consumer: consumer, mediaBox: &defaultBox, nil) else {
            return .failure(PDFBuildError.createFailed)
        }
        for (pi, pageItems) in pages.enumerated() {
            var box = boxFor(pageItems: pageItems, settings: settings)
            let boxData = NSData(bytes: &box, length: MemoryLayout<CGRect>.size)
            let info: [CFString: Any] = [kCGPDFContextMediaBox: boxData]
            ctx.beginPDFPage(info as CFDictionary)
            ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            ctx.fill(CGRect(origin: .zero, size: box.size))
            let content = CGRect(origin: .zero, size: box.size).insetBy(dx: settings.margin, dy: settings.margin)
            let n = pageItems.count
            let cellH = content.height / CGFloat(n)
            for (idx, item) in pageItems.enumerated() {
                let cell = CGRect(x: content.minX,
                                  y: content.minY + CGFloat(n - 1 - idx) * cellH,
                                  width: content.width,
                                  height: cellH)
                draw(item: item, in: cell, ctx: ctx, fit: settings.fit)
            }
            ctx.endPDFPage()
            progress?(Double(pi + 1) / Double(pages.count))
        }
        ctx.closePDF()
        return .success(output)
    }

    static func effectiveSize(of item: ImageItem) -> CGSize {
        let w = CGFloat(max(item.pixelWidth, 1))
        let h = CGFloat(max(item.pixelHeight, 1))
        let r = ((item.rotation % 360) + 360) % 360
        return (r == 90 || r == 270) ? CGSize(width: h, height: w) : CGSize(width: w, height: h)
    }

    static func boxFor(pageItems: [ImageItem], settings: PDFSettings) -> CGRect {
        var size: CGSize
        switch settings.pageSize {
        case .a4:
            size = a4
        case .letter:
            size = letter
        case .image:
            guard let first = pageItems.first else { return CGRect(origin: .zero, size: a4) }
            let eff = effectiveSize(of: first)
            let m = max(eff.width, eff.height)
            let s = m > 842 ? 842 / m : 1
            var sz = CGSize(width: max(1, eff.width * s), height: max(1, eff.height * s))
            if settings.orientation == .portrait && sz.width > sz.height {
                sz = CGSize(width: sz.height, height: sz.width)
            } else if settings.orientation == .landscape && sz.width < sz.height {
                sz = CGSize(width: sz.height, height: sz.width)
            }
            return CGRect(origin: .zero, size: sz)
        }
        switch settings.orientation {
        case .auto:
            if let first = pageItems.first {
                let eff = effectiveSize(of: first)
                if eff.width > eff.height {
                    size = CGSize(width: size.height, height: size.width)
                }
            }
        case .portrait:
            break
        case .landscape:
            if size.width < size.height {
                size = CGSize(width: size.height, height: size.width)
            }
        }
        return CGRect(origin: .zero, size: size)
    }

    static func draw(item: ImageItem, in cell: CGRect, ctx: CGContext, fit: ImageFitMode) {
        guard cell.width > 1, cell.height > 1 else { return }
        guard let src = CGImageSourceCreateWithURL(item.url as CFURL, nil) else { return }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 6000,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return }
        let imgW = CGFloat(cg.width)
        let imgH = CGFloat(cg.height)
        let rotation = ((item.rotation % 360) + 360) % 360
        let swapped = rotation == 90 || rotation == 270
        let effW = swapped ? imgH : imgW
        let effH = swapped ? imgW : imgH
        var scale: CGFloat
        switch fit {
        case .fit:
            scale = min(cell.width / effW, cell.height / effH)
        case .fill:
            scale = max(cell.width / effW, cell.height / effH)
        case .original:
            scale = min(1, min(cell.width / effW, cell.height / effH))
        }
        guard scale.isFinite, scale > 0 else { return }
        ctx.saveGState()
        if fit == .fill {
            ctx.clip(to: cell)
        }
        ctx.translateBy(x: cell.midX, y: cell.midY)
        ctx.rotate(by: CGFloat(rotation) * .pi / 180)
        let w = imgW * scale
        let h = imgH * scale
        ctx.draw(cg, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
        ctx.restoreGState()
    }
}
