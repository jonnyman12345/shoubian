import SwiftUI
import AppKit
import PDFKit

struct OFDReaderView: View {
    @EnvironmentObject var app: AppState
    @ObservedObject var store: OFDStore
    @StateObject private var pdf = PDFController()
    @State private var thumbs: [NSImage] = []

    var body: some View {
        VStack(spacing: 0) {
            topbar
            Rectangle().fill(Theme.hairline).frame(height: 1)
            content
        }
        .background(Color.white)
        .onChange(of: store.pdfURL) { _, newValue in
            generateThumbs(for: newValue)
            if newValue != nil { pdf.refresh() }
        }
        .onAppear {
            generateThumbs(for: store.pdfURL)
        }
    }

    // MARK: top bar

    private var topbar: some View {
        HStack(spacing: 10) {
            Text("OFD 阅读").font(.system(size: 19, weight: .semibold))
            if let f = store.fileURL {
                Text(f.lastPathComponent)
                    .font(.system(size: 12))
                    .foregroundColor(Theme.sub)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if store.pageCount > 0 {
                    ChipView(icon: "doc.fill", text: LF("%@ 页 · %@", String(store.pageCount), formatBytes(store.fileSize)))
                }
            }
            Spacer()
            Button {
                app.chooseOFD()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "folder").font(.system(size: 12, weight: .medium))
                    Text("打开…")
                }
            }
            .buttonStyle(GhostButtonStyle())

            Button {
                pdf.printDoc()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "printer").font(.system(size: 12, weight: .medium))
                    Text("打印")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(store.phase != .ready)
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    // MARK: content states

    @ViewBuilder
    private var content: some View {
        switch store.phase {
        case .empty:
            emptyState
        case .loading:
            loadingState
        case .failed(let msg):
            failedState(msg)
        case .ready:
            if let url = store.pdfURL {
                readyView(url: url)
            } else {
                emptyState
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 0) {
            Spacer()
            Button {
                app.chooseOFD()
            } label: {
                VStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Theme.blueSoft)
                            .frame(width: 72, height: 72)
                        Image(systemName: "doc.text")
                            .font(.system(size: 30, weight: .regular))
                            .foregroundColor(Theme.accent)
                    }
                    Text("把 .ofd 文件拖到这里，或点击打开")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Theme.text)
                    Text("支持电子发票 / OFD 版式文档 · 本地解析，不上传")
                        .font(.system(size: 11.5))
                        .foregroundColor(Theme.faint)
                }
                .padding(.horizontal, 46)
                .padding(.vertical, 34)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color(hex: 0xD7E2F3), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white)
    }

    private var loadingState: some View {
        VStack(spacing: 12) {
            ProgressView().controlSize(.regular)
            Text("正在解析 OFD 文档…").font(.system(size: 13, weight: .medium))
            if let f = store.fileURL {
                Text(f.lastPathComponent).font(.system(size: 11.5)).foregroundColor(Theme.faint)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white)
    }

    private func failedState(_ msg: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 28))
                .foregroundColor(Color(hex: 0xD9822B))
            Text("OFD 解析失败").font(.system(size: 14, weight: .semibold))
            Text(msg)
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
                .multilineTextAlignment(.center)
                .lineLimit(6)
                .frame(maxWidth: 520)
            HStack(spacing: 10) {
                Button("重新打开") {
                    if let u = store.fileURL { app.openOFD(u) }
                }
                .buttonStyle(GhostButtonStyle())
                Button("选择其他文件") { app.chooseOFD() }
                    .buttonStyle(PrimaryButtonStyle())
            }
            .padding(.top, 4)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white)
    }

    // MARK: ready

    private func readyView(url: URL) -> some View {
        HStack(spacing: 0) {
            // thumbnails
            VStack(spacing: 0) {
                HStack {
                    Text("页面")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Color(hex: 0x86868B))
                        .tracking(0.3)
                    Spacer()
                    Text(LF("%@ 页", String(store.pageCount)))
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: 0xA0A0A6))
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 8)

                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(0..<store.pageCount, id: \.self) { i in
                            Button {
                                pdf.goToPage(i)
                            } label: {
                                VStack(spacing: 5) {
                                    Group {
                                        if i < thumbs.count {
                                            Image(nsImage: thumbs[i])
                                                .resizable()
                                                .aspectRatio(contentMode: .fit)
                                        } else {
                                            Rectangle().fill(Color(hex: 0xF2F2F5))
                                        }
                                    }
                                    .frame(width: 94, height: 122)
                                    .background(Color.white)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                                            .stroke(pdf.pageIndex == i ? Theme.accent : Color(hex: 0xE2E2E7),
                                                    lineWidth: pdf.pageIndex == i ? 2 : 1)
                                    )
                                    .shadow(color: .black.opacity(0.06), radius: 2, x: 0, y: 1)
                                    Text("\(i + 1)")
                                        .font(.system(size: 11, weight: pdf.pageIndex == i ? .semibold : .regular))
                                        .foregroundColor(pdf.pageIndex == i ? Theme.accent : Theme.faint)
                                }
                                .padding(.vertical, 3)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.top, 2)
                    .padding(.bottom, 12)
                }
            }
            .frame(width: 152)
            .background(Color(hex: 0xFAFAFB))
            .overlay(Rectangle().fill(Color(hex: 0xEDEDF0)).frame(width: 1), alignment: .trailing)

            // PDF canvas + floating toolbar
            ZStack(alignment: .bottom) {
                PDFKitView(url: url, controller: pdf)
                floatingToolbar.padding(.bottom, 12)
            }
        }
    }

    private var floatingToolbar: some View {
        HStack(spacing: 2) {
            IconButton(systemName: "minus", size: 12) { pdf.zoomOut() }
            Text("\(pdf.zoomPercent)%")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(Color(hex: 0x2C2C2E))
                .frame(minWidth: 42)
                .monospacedDigit()
            IconButton(systemName: "plus", size: 12) { pdf.zoomIn() }
            tbSep
            Button {
                pdf.fitWidth()
            } label: {
                Text("适应宽度")
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.text)
                    .padding(.horizontal, 9)
                    .frame(height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            tbSep
            IconButton(systemName: "rotate.right", size: 13) { pdf.rotate() }
            tbSep
            IconButton(systemName: "chevron.left", size: 12) { pdf.prev() }
                .disabled(pdf.pageIndex <= 0)
            Text("\(pdf.pageIndex + 1) / \(max(1, pdf.pageCount))")
                .font(.system(size: 11.5))
                .foregroundColor(Color(hex: 0x3A3A3E))
                .monospacedDigit()
                .padding(.horizontal, 6)
            IconButton(systemName: "chevron.right", size: 12) { pdf.next() }
                .disabled(pdf.pageIndex >= max(0, pdf.pageCount - 1))
        }
        .padding(.horizontal, 7)
        .frame(height: 38)
        .background(Color.white.opacity(0.93), in: Capsule())
        .overlay(Capsule().stroke(Color.black.opacity(0.08), lineWidth: 1))
        .shadow(color: .black.opacity(0.14), radius: 10, x: 0, y: 5)
    }

    private var tbSep: some View {
        Rectangle().fill(Color(hex: 0xE3E3E7)).frame(width: 1, height: 16).padding(.horizontal, 4)
    }

    private func generateThumbs(for url: URL?) {
        guard let url, let doc = PDFDocument(url: url) else {
            thumbs = []
            return
        }
        let n = doc.pageCount
        var imgs: [NSImage] = []
        for i in 0..<n {
            if let page = doc.page(at: i) {
                imgs.append(page.thumbnail(of: NSSize(width: 190, height: 246), for: .mediaBox))
            }
        }
        thumbs = imgs
    }
}
