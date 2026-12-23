import SwiftUI
import AppKit

struct IDPhotoSheetView: View {
    @EnvironmentObject var app: AppState
    @ObservedObject var store: IDPhotoStore
    @Environment(\.dismiss) private var dismiss

    @State private var layout: IDPhotoSheetLayout = .oneInch8
    @State private var cutLines = true
    @State private var format: IDPhotoSheetFormat = .jpg
    @State private var fileName: String = "证件照排版_一寸8张.jpg"
    @State private var revealAfter = true
    @State private var savedURL: URL?
    @State private var showSaved = false

    init(store: IDPhotoStore) {
        self.store = store
        let def: IDPhotoSheetLayout
        if store.spec.id == "one" {
            def = .oneInch8
        } else if store.spec.id == "two" {
            def = .twoInch4
        } else {
            def = .autoCurrent
        }
        _layout = State(initialValue: def)
        _fileName = State(initialValue: store.sheetDefaultName(layout: def, format: .jpg))
    }

    private var plan: IDPhotoSheetPlan { layout.plan(for: store.spec) }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(Theme.hairline).frame(height: 1)
            HStack(spacing: 0) {
                previewArea
                Rectangle().fill(Color(hex: 0xEDEDF0)).frame(width: 1)
                rail
            }
        }
        .frame(width: 940, height: 640)
        .background(Color.white)
        .onChange(of: layout) { _, _ in syncName() }
        .onChange(of: format) { _, _ in syncName() }
        .alert("已保存排版", isPresented: $showSaved) {
            Button("在访达中显示") {
                if let u = savedURL { NSWorkspace.shared.activateFileViewerSelecting([u]) }
            }
            Button("好", role: .cancel) { }
        } message: {
            Text(savedURL?.lastPathComponent ?? "")
        }
        .alert("保存失败", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("好", role: .cancel) { }
        } message: {
            Text(LocalizedStringKey(store.errorMessage ?? ""))
        }
    }

    // MARK: header

    private var header: some View {
        HStack(spacing: 10) {
            Text("证件照排版打印")
                .font(.system(size: 19, weight: .semibold))
            Text("6 寸相纸 · 102 × 152 mm · 300 DPI")
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
            Spacer()
            IconButton(systemName: "xmark", size: 13, help: L("关闭")) { dismiss() }
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    // MARK: preview

    private var previewArea: some View {
        ZStack {
            Theme.canvas
            VStack(spacing: 12) {
                Spacer(minLength: 8)
                let p = plan
                let fit = min(430 / p.pageWidthMM, 470 / p.pageHeightMM)
                let pw = p.pageWidthMM * fit
                let ph = p.pageHeightMM * fit
                if let cg = store.renderSheet(layout: layout, cutLines: cutLines) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(Color.white)
                            .frame(width: pw, height: ph)
                            .shadow(color: .black.opacity(0.16), radius: 16, x: 0, y: 8)
                        Image(nsImage: NSImage(cgImage: cg, size: .zero))
                            .resizable()
                            .interpolation(.high)
                            .frame(width: pw, height: ph)
                            .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .stroke(Color.black.opacity(0.10), lineWidth: 1)
                            .frame(width: pw, height: ph)
                    }
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 30, weight: .light))
                            .foregroundColor(Color(hex: 0xB0B0B8))
                        Text("还没有可排版的照片")
                            .font(.system(size: 12.5))
                            .foregroundColor(Theme.sub)
                    }
                    .frame(width: pw, height: ph)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 3))
                }
                Text(LF("%@ · 每张 %@ · %@ · 间距 %@ mm · %@", layout.title(for: store.spec), sizeLabel(p.spec), p.landscape ? "相纸横向" : "相纸纵向", String(Int(IDPhotoStore.sheetGapMM.rounded())), cutLines ? "含裁切线" : "无裁切线"))
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: 0x86868B))
                Spacer(minLength: 8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: right rail

    private var rail: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("排版设置")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(Color(hex: 0x86868B))
                .padding(.bottom, 12)

            field("排版方案") {
                Picker("", selection: $layout) {
                    ForEach(IDPhotoSheetLayout.allCases) { l in
                        Text(LocalizedStringKey(l.title(for: store.spec))).tag(l)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 242, alignment: .leading)
                Text(LF("6 寸相纸（4R）%@ × %@ mm（%@）\n共 %@ 张 · 每张 %@ · 300 DPI", String(Int(plan.pageWidthMM)), String(Int(plan.pageHeightMM)), L(plan.landscape ? "横向" : "纵向"), String(plan.count), sizeLabel(plan.spec)))
                    .font(.system(size: 10))
                    .foregroundColor(Color(hex: 0x8C8C92))
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(1)
                    .padding(.top, 3)
            }

            field("裁切线") {
                Toggle("导出 / 打印时包含裁切线", isOn: $cutLines)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11.5))
                    .foregroundColor(Color(hex: 0x4A4A50))
                    .frame(width: 242, alignment: .leading)
                Text("沿照片边缘的细灰线，方便裁剪")
                    .font(.system(size: 10))
                    .foregroundColor(Color(hex: 0x8C8C92))
                    .padding(.top, 2)
            }

            Rectangle().fill(Color(hex: 0xEAEAEE)).frame(height: 1).padding(.bottom, 12)

            field("输出格式") {
                Picker("", selection: $format) {
                    ForEach(IDPhotoSheetFormat.allCases) { f in
                        Text(LocalizedStringKey(f.rawValue)).tag(f)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 242)
            }

            field("文件名") {
                TextField("", text: $fileName)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: 0xE1E1E6), lineWidth: 1))
                    .frame(width: 242)
            }

            field("保存到") {
                HStack(spacing: 7) {
                    Image(systemName: "folder").font(.system(size: 12.5)).foregroundColor(Theme.sub)
                    Text(store.outputDir.lastPathComponent)
                        .font(.system(size: 12))
                        .foregroundColor(Color(hex: 0x2C2C2E))
                        .lineLimit(1)
                    Spacer()
                    Button("更改…") { store.chooseOutputDir() }
                        .buttonStyle(PlainLinkButtonStyle(fontSize: 11.5))
                }
                .frame(width: 242)
            }

            Toggle("保存后在访达中显示", isOn: $revealAfter)
                .toggleStyle(.checkbox)
                .font(.system(size: 11.5))
                .foregroundColor(Color(hex: 0x4A4A50))
                .padding(.top, 2)

            Spacer(minLength: 8)

            Button {
                save()
            } label: {
                Text(LF("保存排版（%@）", format.rawValue))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryButtonStyle(height: 38, horizontal: 12, fontSize: 13))
            .disabled(store.sourceImage == nil)
            .frame(width: 242)

            Button {
                printSheet()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "printer").font(.system(size: 12))
                    Text("打印…")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(GhostButtonStyle(height: 34, horizontal: 12, fontSize: 12.5))
            .disabled(store.sourceImage == nil)
            .frame(width: 242)
            .padding(.top, 8)

            HStack(spacing: 5) {
                Image(systemName: "lock.fill").font(.system(size: 9.5))
                Text("打印请选 6 寸相纸 · 100% 比例 · 本机处理")
                    .font(.system(size: 10.5))
            }
            .foregroundColor(Color(hex: 0x9A9AA0))
            .frame(width: 242, alignment: .center)
            .padding(.top, 9)
        }
        .padding(.horizontal, 18)
        .padding(.top, 18)
        .padding(.bottom, 14)
        .frame(width: 278)
        .background(Color(hex: 0xFAFAFB))
    }

    private func sizeLabel(_ s: IDPhotoSpec) -> String {
        if abs(s.widthMM - 50.8) < 0.01 && abs(s.heightMM - 50.8) < 0.01 { return "2 × 2 in" }
        return "\(Int(s.widthMM.rounded())) × \(Int(s.heightMM.rounded())) mm"
    }

    private func syncName() {
        let t = fileName.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty || t.hasPrefix("证件照排版") || t.hasPrefix("ID_photo_sheet") {
            fileName = store.sheetDefaultName(layout: layout, format: format)
        }
    }

    private func save() {
        var n = fileName.trimmingCharacters(in: .whitespacesAndNewlines)
        if n.isEmpty { n = store.sheetDefaultName(layout: layout, format: format) }
        let suffix = "." + format.ext
        if !n.lowercased().hasSuffix(suffix) { n += suffix }
        if let u = store.exportSheet(layout: layout, cutLines: cutLines, format: format,
                                     dir: store.outputDir, baseName: n) {
            savedURL = u
            showSaved = true
            let p = plan
            app.addRecent(path: u.path, name: u.lastPathComponent, tool: "idphoto",
                          detail: LF("排版 · %@ %@×%@", L(p.spec.shortName), String(p.cols), String(p.rows)))
            if revealAfter {
                NSWorkspace.shared.activateFileViewerSelecting([u])
            }
        }
    }

    private func printSheet() {
        guard let cg = store.renderSheet(layout: layout, cutLines: cutLines) else { return }
        let p = plan
        let ptW = p.pageWidthMM / 25.4 * 72
        let ptH = p.pageHeightMM / 25.4 * 72
        let img = NSImage(cgImage: cg, size: NSSize(width: ptW, height: ptH))
        let printView = ImagePrintView(frame: NSRect(x: 0, y: 0, width: ptW, height: ptH))
        printView.image = img
        let info = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        info.paperSize = NSSize(width: ptW, height: ptH)
        info.orientation = .portrait
        info.leftMargin = 0
        info.rightMargin = 0
        info.topMargin = 0
        info.bottomMargin = 0
        info.horizontalPagination = .fit
        info.verticalPagination = .fit
        info.isHorizontallyCentered = true
        info.isVerticallyCentered = true
        let op = NSPrintOperation(view: printView, printInfo: info)
        op.showsPrintPanel = true
        op.showsProgressPanel = true
        op.run()
    }

    private func field<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(LocalizedStringKey(label))
                .font(.system(size: 11))
                .foregroundColor(Color(hex: 0x86868B))
                .padding(.leading, 1)
            content()
        }
        .padding(.bottom, 13)
    }
}

/// Printable view: draws a single image filling the paper.
final class ImagePrintView: NSView {
    var image: NSImage?

    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.setFill()
        bounds.fill()
        image?.draw(in: bounds, from: .zero, operation: .copy, fraction: 1)
    }
}
