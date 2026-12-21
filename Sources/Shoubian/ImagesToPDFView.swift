import SwiftUI
import AppKit

struct ImagesToPDFView: View {
    @EnvironmentObject var app: AppState
    @ObservedObject var store: ImagesStore
    @State private var dragOver = false
    @State private var draggingID: UUID?
    @State private var showSuccess = false
    @State private var successURL: URL?

    var body: some View {
        VStack(spacing: 0) {
            topbar
            Rectangle().fill(Theme.hairline).frame(height: 1)
            HStack(spacing: 0) {
                leftArea
                Rectangle().fill(Color(hex: 0xEDEDF0)).frame(width: 1)
                rightRail
            }
        }
        .background(Color.white)
        .onChange(of: store.lastOutput) { _, url in
            guard let url else { return }
            successURL = url
            showSuccess = true
            app.addRecent(path: url.path, name: url.lastPathComponent, tool: "pdf", detail: LF("%@ 页", String(store.pageCount)))
            if store.revealAfter {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
        }
        .alert("已生成 PDF", isPresented: $showSuccess) {
            Button("在访达中显示") {
                if let u = successURL { NSWorkspace.shared.activateFileViewerSelecting([u]) }
            }
            Button("好", role: .cancel) { }
        } message: {
            Text(successURL?.lastPathComponent ?? "")
        }
        .alert("生成失败", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("好", role: .cancel) { }
        } message: {
            Text(LocalizedStringKey(store.errorMessage ?? ""))
        }
    }

    // MARK: top bar

    private var topbar: some View {
        HStack(spacing: 10) {
            Text("图片转 PDF").font(.system(size: 19, weight: .semibold))
            if !store.items.isEmpty {
                Text(LF("%@ images · %@", String(store.items.count), formatBytes(store.totalBytes())))
                    .font(.system(size: 12))
                    .foregroundColor(Theme.sub)
            }
            Spacer()
            Button("清空列表") { store.clear() }
                .buttonStyle(PlainLinkButtonStyle(fontSize: 12))
                .disabled(store.items.isEmpty)
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    // MARK: left area

    private var leftArea: some View {
        VStack(spacing: 0) {
            dropzone
            HStack(spacing: 4) {
                Text("按顺序合成（第 1 张 = 第 1 页）")
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: 0x86868B))
                Spacer()
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 10, weight: .medium))
                Text("拖动左侧手柄调整顺序")
                    .font(.system(size: 10.5))
            }
            .foregroundColor(Color(hex: 0x9A9AA0))
            .padding(.top, 12)
            .padding(.bottom, 8)
            .padding(.horizontal, 4)

            if store.items.isEmpty {
                emptyList
            } else {
                list
            }

            HStack(spacing: 8) {
                Button {
                    app.chooseImages()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus").font(.system(size: 10, weight: .semibold))
                        Text("添加图片")
                    }
                }
                .buttonStyle(GhostButtonStyle(height: 28, horizontal: 10, fontSize: 12))
                Spacer()
                Text(summaryText)
                    .font(.system(size: 11.5))
                    .foregroundColor(Color(hex: 0x8C8C92))
            }
            .padding(.top, 10)
        }
        .padding(.leading, 26)
        .padding(.trailing, 22)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var dropzone: some View {
        Button {
            app.chooseImages()
        } label: {
            HStack(spacing: 9) {
                Image(systemName: "arrow.up.to.line.compact")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Theme.accent)
                Text("拖入图片或文件夹到这里，或 ")
                    .font(.system(size: 12.5))
                    .foregroundColor(Color(hex: 0x4A4A50))
                + Text("点击选择图片")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(Theme.accent)
                Text("支持 JPG / PNG / HEIC / TIFF")
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: 0x93939A))
                    .padding(.leading, 3)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 60)
            .background(
                LinearGradient(colors: [Color(hex: 0xF7FAFF), Color(hex: 0xF3F8FF)],
                               startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(dragOver ? Theme.accent : Color(hex: 0xC3D5F2),
                                  style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onDrop(of: [.fileURL], isTargeted: $dragOver) { providers in
            app.handleDropProviders(providers)
        }
    }

    private var emptyList: some View {
        VStack(spacing: 10) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 30, weight: .light))
                .foregroundColor(Color(hex: 0xB9BEC9))
            Text("还没有添加图片")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(Color(hex: 0x6E6E73))
            Text("点击上方区域或「＋ 添加图片」，也可以用拖的；支持一次选多张或整个文件夹。")
                .font(.system(size: 11.5))
                .foregroundColor(Theme.faint)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color(hex: 0xE6E6EA), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
    }

    private var list: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(Array(store.items.enumerated()), id: \.element.id) { idx, item in
                    ImageRow(item: item, index: idx, store: store, dragging: $draggingID)
                    if idx < store.items.count - 1 {
                        Rectangle().fill(Color(hex: 0xF1F1F4)).frame(height: 1)
                    }
                }
            }
        }
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xEBEBEF), lineWidth: 1))
        .frame(maxHeight: .infinity)
    }

    private var summaryText: String {
        if store.items.isEmpty { return L("还没有添加图片") }
        return LF("共 %@ 张 · 约 %@", String(store.items.count), formatBytes(store.totalBytes()))
    }

    // MARK: right rail

    private var rightRail: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("输出设置")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(Color(hex: 0x2C2C2E))
                .padding(.bottom, 14)

            field("页面尺寸") {
                Picker("", selection: $store.pageSize) {
                    ForEach(PageSizeMode.allCases) { mode in
                        Text(LocalizedStringKey(mode.rawValue)).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 242, alignment: .leading)
            }

            field("方向") {
                Picker("", selection: $store.orientation) {
                    ForEach(PageOrientation.allCases) { o in
                        Text(LocalizedStringKey(o.rawValue)).tag(o)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 242)
            }

            field("图片适配") {
                Picker("", selection: $store.fitMode) {
                    ForEach(ImageFitMode.allCases) { m in
                        Text(LocalizedStringKey(m.rawValue)).tag(m)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 242, alignment: .leading)
            }

            field("页边距") {
                Picker("", selection: $store.margin) {
                    ForEach(PageMargin.allCases) { m in
                        Text(LocalizedStringKey(m.rawValue)).tag(m)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 242)
            }

            field("每页图片") {
                Picker("", selection: $store.perPage) {
                    Text(LocalizedStringKey("1 张 / 页")).tag(1)
                    Text(LocalizedStringKey("2 张 / 页")).tag(2)
                    Text(LocalizedStringKey("3 张 / 页")).tag(3)
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 242, alignment: .leading)
            }

            Rectangle().fill(Color(hex: 0xEAEAEE)).frame(height: 1).padding(.vertical, 2)

            field("文件名") {
                TextField("", text: $store.outputName)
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

            Toggle("生成后在访达中显示", isOn: $store.revealAfter)
                .toggleStyle(.checkbox)
                .font(.system(size: 11.5))
                .foregroundColor(Color(hex: 0x4A4A50))
                .padding(.top, 4)

            Spacer(minLength: 8)

            if store.isGenerating {
                ProgressView(value: store.progress)
                    .progressViewStyle(.linear)
                    .frame(width: 242)
                    .padding(.bottom, 8)
            }

            Button {
                store.generate()
            } label: {
                HStack(spacing: 7) {
                    if store.isGenerating {
                        ProgressView().controlSize(.small).tint(.white)
                    }
                    Text(store.isGenerating ? L("正在生成…") : LF("生成 PDF（%@ 页）", String(store.pageCount)))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryButtonStyle(height: 38, horizontal: 12, fontSize: 13))
            .disabled(store.items.isEmpty || store.isGenerating)
            .frame(width: 242)

            HStack(spacing: 5) {
                Image(systemName: "lock.fill").font(.system(size: 9.5))
                Text("不改动原图 · 全部在本机完成")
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

struct ImageRow: View {
    let item: ImageItem
    let index: Int
    @ObservedObject var store: ImagesStore
    @Binding var dragging: UUID?
    @State private var hover = false

    private var isActive: Bool { dragging == item.id }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Color(hex: 0xC0C0C6))
                .frame(width: 14)
            Text("\(index + 1)")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(isActive ? .white : Color(hex: 0x7A7A82))
                .frame(width: 21, height: 21)
                .background(Circle().fill(isActive ? Theme.accent : Color(hex: 0xF0F0F3)))
            thumbnail
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(Color(hex: 0x2C2C2E))
                    .lineLimit(1)
                Text(item.metaText)
                    .font(.system(size: 10.5))
                    .foregroundColor(Color(hex: 0x8C8C92))
                    .monospacedDigit()
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            HStack(spacing: 1) {
                IconButton(systemName: "rotate.left", help: "向左旋转") { store.rotate(item.id, by: 90) }
                IconButton(systemName: "rotate.right", help: "向右旋转") { store.rotate(item.id, by: -90) }
                Rectangle().fill(Color(hex: 0xECECF0)).frame(width: 1, height: 16).padding(.horizontal, 5)
                IconButton(systemName: "trash", tint: Color(hex: 0x7C7C84), help: "移除") { store.remove(item.id) }
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 14)
        .frame(height: 65)
        .background(isActive ? Color(hex: 0xF4F9FF) : (hover ? Color(hex: 0xFAFAFB) : Color.white))
        .onHover { hover = $0 }
        .onDrag {
            dragging = item.id
            return NSItemProvider(object: item.id.uuidString as NSString)
        } preview: {
            Text(item.name)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
        }
        .onDrop(of: [.text], delegate: ImageRowDropDelegate(target: item, store: store, dragging: $dragging))
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let t = item.thumbnail {
            Image(nsImage: t)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 72, height: 46)
                .background(Color(hex: 0xF0F0F3))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .shadow(color: .black.opacity(0.12), radius: 1, x: 0, y: 1)
        } else {
            Image(systemName: "photo")
                .font(.system(size: 16))
                .foregroundColor(Color(hex: 0xB9BEC9))
                .frame(width: 72, height: 46)
                .background(Color(hex: 0xF0F0F3), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
    }
}

struct ImageRowDropDelegate: DropDelegate {
    let target: ImageItem
    let store: ImagesStore
    @Binding var dragging: UUID?

    func dropEntered(info: DropInfo) {
        guard let dragging, dragging != target.id else { return }
        store.move(id: dragging, to: target.id)
    }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }
}
