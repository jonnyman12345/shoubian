import SwiftUI
import PDFKit
import AppKit

@MainActor
final class PDFController: ObservableObject {
    weak var view: PDFView?
    @Published var zoomPercent: Int = 100
    @Published var pageIndex: Int = 0
    @Published var pageCount: Int = 0

    func attach(_ v: PDFView) {
        view = v
        v.autoScales = true
        pageCount = v.document?.pageCount ?? 0
        pageIndex = 0
        syncZoom()
    }

    func refresh() {
        guard let v = view else { return }
        pageCount = v.document?.pageCount ?? 0
        if let p = v.currentPage, let doc = v.document {
            pageIndex = doc.index(for: p)
        }
        syncZoom()
    }

    func zoomIn() {
        guard let v = view else { return }
        v.autoScales = false
        v.zoomIn(nil)
        syncZoom()
    }

    func zoomOut() {
        guard let v = view else { return }
        v.autoScales = false
        v.zoomOut(nil)
        syncZoom()
    }

    func fitWidth() {
        guard let v = view, let page = v.currentPage else { return }
        let b = page.bounds(for: .mediaBox)
        let rotated = page.rotation % 180 != 0
        let w = rotated ? b.height : b.width
        guard w > 0 else { return }
        v.autoScales = false
        v.scaleFactor = max(0.1, (v.bounds.width - 36) / w)
        syncZoom()
    }

    func rotate() {
        guard let v = view, let page = v.currentPage else { return }
        page.rotation = (page.rotation + 90) % 360
        v.layoutDocumentView()
    }

    func goToPage(_ idx: Int) {
        guard let v = view, let doc = v.document, idx >= 0, idx < doc.pageCount, let p = doc.page(at: idx) else { return }
        v.go(to: p)
        pageIndex = idx
    }

    func next() { goToPage(min(pageCount - 1, pageIndex + 1)) }
    func prev() { goToPage(max(0, pageIndex - 1)) }

    func syncZoom() {
        guard let v = view else { return }
        let pct = Int((v.scaleFactor * 100).rounded())
        if zoomPercent != pct { zoomPercent = pct }
    }

    func printDoc() {
        guard let v = view, let doc = v.document else { return }
        let info = NSPrintInfo.shared
        if let op = doc.printOperation(for: info, scalingMode: .pageScaleToFit, autoRotate: true) {
            op.showsPrintPanel = true
            op.showsProgressPanel = true
            op.run()
        }
    }
}

struct PDFKitView: NSViewRepresentable {
    let url: URL
    @ObservedObject var controller: PDFController

    func makeCoordinator() -> Coordinator {
        Coordinator(controller: controller)
    }

    func makeNSView(context: Context) -> PDFView {
        let v = PDFView()
        v.backgroundColor = NSColor(red: 0.925, green: 0.925, blue: 0.937, alpha: 1)
        v.displayMode = .singlePage
        v.displaysPageBreaks = false
        v.autoScales = true
        v.pageShadowsEnabled = true
        v.minScaleFactor = 0.1
        v.maxScaleFactor = 8
        v.document = PDFDocument(url: url)
        controller.attach(v)
        NotificationCenter.default.addObserver(context.coordinator,
                                               selector: #selector(Coordinator.pageChanged(_:)),
                                               name: .PDFViewPageChanged, object: v)
        NotificationCenter.default.addObserver(context.coordinator,
                                               selector: #selector(Coordinator.scaleChanged(_:)),
                                               name: .PDFViewScaleChanged, object: v)
        return v
    }

    func updateNSView(_ nsView: PDFView, context: Context) {
        if nsView.document?.documentURL != url {
            nsView.document = PDFDocument(url: url)
            nsView.autoScales = true
            controller.attach(nsView)
        }
    }

    final class Coordinator: NSObject {
        let controller: PDFController

        init(controller: PDFController) {
            self.controller = controller
        }

        @objc func pageChanged(_ note: Notification) {
            Task { @MainActor in controller.refresh() }
        }

        @objc func scaleChanged(_ note: Notification) {
            Task { @MainActor in controller.syncZoom() }
        }
    }
}
