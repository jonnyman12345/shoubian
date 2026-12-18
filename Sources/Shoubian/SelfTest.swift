import Foundation
import AppKit
import PDFKit

enum SelfTest {
    @MainActor
    static func run() -> Int32 {
        var ok = true

        // 1. OFD → PDF via bundled helper
        let ofd = URL(fileURLWithPath: "/Users/jonny/projects/Shoubian/samples/invoice.ofd")
        switch OFDConverter.convert(ofd: ofd) {
        case .success(let pdf):
            if let doc = PDFDocument(url: pdf) {
                let size = ((try? FileManager.default.attributesOfItem(atPath: pdf.path)[.size] as? NSNumber)?.intValue) ?? 0
                print("SELFTEST ofd pages=\(doc.pageCount) bytes=\(size) path=\(pdf.path)")
                if doc.pageCount < 1 {
                    ok = false
                    print("SELFTEST FAIL ofd pageCount")
                }
            } else {
                ok = false
                print("SELFTEST FAIL ofd pdf unreadable")
            }
        case .failure(let e):
            ok = false
            print("SELFTEST FAIL ofd: \(e.localizedDescription)")
        }

        // 2. Images → PDF
        let imgDir = URL(fileURLWithPath: "/Users/jonny/projects/Shoubian/samples/images")
        let files = ((try? FileManager.default.contentsOfDirectory(at: imgDir, includingPropertiesForKeys: nil)) ?? [])
            .filter { ["png", "jpg", "jpeg"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        if files.isEmpty {
            ok = false
            print("SELFTEST FAIL no sample images")
        } else {
            var items: [ImageItem] = []
            for f in files {
                let info = ImageIOInfo.load(url: f)
                let size = ((try? FileManager.default.attributesOfItem(atPath: f.path)[.size] as? NSNumber)?.int64Value) ?? 0
                let rot = f.lastPathComponent.contains("rot") ? 90 : 0
                items.append(ImageItem(id: UUID(), url: f, name: f.lastPathComponent, fileSize: size,
                                       pixelWidth: info.width, pixelHeight: info.height,
                                       rotation: rot, thumbnail: info.thumb))
            }
            let out = FileManager.default.temporaryDirectory.appendingPathComponent("shoubian-selftest.pdf")
            try? FileManager.default.removeItem(at: out)
            let settings = PDFSettings(pageSize: .a4, orientation: .auto, fit: .fit, margin: 18, perPage: 1)
            switch PDFBuilder.build(items: items, settings: settings, output: out) {
            case .success(let u):
                if let doc = PDFDocument(url: u) {
                    print("SELFTEST images count=\(items.count) pages=\(doc.pageCount) path=\(u.path)")
                    if doc.pageCount != items.count {
                        ok = false
                        print("SELFTEST FAIL pages mismatch")
                    }
                    for i in 0..<doc.pageCount {
                        if let p = doc.page(at: i) {
                            let b = p.bounds(for: .mediaBox)
                            print("SELFTEST page\(i + 1)=\(Int(b.width))x\(Int(b.height))")
                        }
                    }
                } else {
                    ok = false
                    print("SELFTEST FAIL images pdf unreadable")
                }
            case .failure(let e):
                ok = false
                print("SELFTEST FAIL images: \(e.localizedDescription)")
            }

            let settings2 = PDFSettings(pageSize: .letter, orientation: .landscape, fit: .fill, margin: 0, perPage: 2)
            let out2 = FileManager.default.temporaryDirectory.appendingPathComponent("shoubian-selftest2.pdf")
            try? FileManager.default.removeItem(at: out2)
            if case .success(let u2) = PDFBuilder.build(items: items, settings: settings2, output: out2),
               let d2 = PDFDocument(url: u2) {
                let expect = Int(ceil(Double(items.count) / 2.0))
                print("SELFTEST images2 pages=\(d2.pageCount) expect=\(expect)")
                if d2.pageCount != expect {
                    ok = false
                    print("SELFTEST FAIL perPage2")
                }
            } else {
                ok = false
                print("SELFTEST FAIL perPage2 build")
            }
        }

        // 3. ImagesStore full flow (add → load metadata → generate)
        let store = ImagesStore()
        store.outputDir = FileManager.default.temporaryDirectory
        store.outputName = "shoubian-store-test.pdf"
        store.revealAfter = false
        store.add(urls: files)
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline && store.items.contains(where: { $0.thumbnail == nil || $0.pixelWidth == 0 }) {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }
        let thumbCount = store.items.filter { $0.thumbnail != nil }.count
        print("SELFTEST store items=\(store.items.count) thumbs=\(thumbCount) first=\(store.items.first?.metaText ?? "-")")
        if store.items.isEmpty || thumbCount != store.items.count || store.items.contains(where: { $0.pixelWidth == 0 }) {
            ok = false
            print("SELFTEST FAIL store metadata")
        }
        store.generate()
        let dl2 = Date().addingTimeInterval(10)
        while Date() < dl2 && store.isGenerating {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }
        if let u = store.lastOutput, let doc = PDFDocument(url: u), doc.pageCount == store.pageCount {
            print("SELFTEST store generated pages=\(doc.pageCount) path=\(u.path)")
        } else {
            ok = false
            print("SELFTEST FAIL store generate: \(store.errorMessage ?? "no output")")
        }

        print(ok ? "SELFTEST PASS" : "SELFTEST FAIL")
        return ok ? 0 : 1
    }
}
