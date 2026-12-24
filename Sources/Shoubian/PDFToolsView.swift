import SwiftUI
import AppKit
import PDFKit
import UniformTypeIdentifiers

struct PDFToolsView: View {
    @ObservedObject var store: PDFToolsStore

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
    }

    private var topbar: some View {
        HStack(spacing: 12) {
            Text("PDF 工具").font(.system(size: 19, weight: .semibold))
            Picker("", selection: $store.tab) {
                ForEach(PDFToolsStore.Tab.allCases) { tab in
                    Text(LocalizedStringKey(tab.title)).tag(tab)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 344)
            Text(store.tab == .merge ? "多个 PDF 合并 · 可调整顺序" : (store.fileURL?.lastPathComponent ?? "编辑页面 · 合并 PDF · 转 Word · 保持版式翻译"))
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
                .lineLimit(1)
            Spacer()
            ChipView(icon: store.tab == .translate ? "network" : "lock.fill",
                     text: store.tab == .translate ? "翻译需联网" : "全部本机处理")
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    // MARK: left

    @ViewBuilder
    private var leftArea: some View {
        if store.tab == .merge {
            mergeArea
        } else if store.document == nil || store.fileURL == nil {
            emptyState
        } else {
            switch store.tab {
            case .edit: editArea
            case .merge: mergeArea
            case .word: wordArea
            case .translate: translateArea
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 0) {
            Spacer()
            VStack(spacing: 14) {
                Image(systemName: "doc.richtext")
                    .font(.system(size: 34, weight: .regular))
                    .foregroundColor(Color(hex: 0x4F5BD5))
                    .frame(width: 72, height: 72)
                    .background(Color(hex: 0xEEF0FF), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                Text("打开一个 PDF 开始").font(.system(size: 16, weight: .semibold))
                Text("支持页面编辑（移动 / 旋转 / 删除 / 追加）、多个 PDF 合并、PDF 转 Word、多语言翻译并保持原版式生成译文 PDF。")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.sub)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 430)
                HStack(spacing: 10) {
                    Button("打开 PDF…") { chooseOpen() }.buttonStyle(PrimaryButtonStyle())
                    Text("也可以把 PDF 拖进窗口").font(.system(size: 11.5)).foregroundColor(Theme.faint)
                }
            }
            .padding(34)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color(hex: 0xD6D6DD), style: StrokeStyle(lineWidth: 1.4, dash: [7, 5])))
            .padding(.horizontal, 50)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var editArea: some View {
        let _ = store.revision
        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(store.fileURL?.lastPathComponent ?? "")
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
                Text(LF("%@ 页", String(store.pageCount)))
                    .font(.system(size: 11))
                    .foregroundColor(Theme.faint)
                if store.selectedPages.isEmpty == false {
                    Text(LF("已选 %@ 页", String(store.selectedPages.count)))
                        .font(.system(size: 11))
                        .foregroundColor(Theme.accent)
                }
                Spacer()
                Button("添加 PDF…") { chooseInsert() }
                    .buttonStyle(GhostButtonStyle(height: 28, fontSize: 11.5))
                Button("导出所选") { store.exportEdited(selectedOnly: true) }
                    .buttonStyle(GhostButtonStyle(height: 28, fontSize: 11.5))
                    .disabled(store.selectedPages.isEmpty)
                Button("导出 PDF") { store.exportEdited(selectedOnly: false) }
                    .buttonStyle(PrimaryButtonStyle(height: 28, horizontal: 10, fontSize: 11.5))
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            Rectangle().fill(Theme.hairline).frame(height: 1)
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 185), spacing: 14)], spacing: 14) {
                    ForEach(0..<store.pageCount, id: \.self) { idx in
                        pageCard(idx)
                    }
                }
                .padding(18)
            }
            .id(store.revision)
        }
    }

    private func pageCard(_ idx: Int) -> some View {
        let selected = store.selectedPages.contains(idx)
        let page = store.document?.page(at: idx)
        return VStack(spacing: 8) {
            ZStack(alignment: .topLeading) {
                if let page, let thumb = page.thumbnail(of: NSSize(width: 260, height: 340), for: .mediaBox) as NSImage? {
                    Image(nsImage: thumb)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: .infinity)
                        .frame(height: 180)
                        .background(Color(hex: 0xF7F7F9))
                        .clipped()
                } else {
                    RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0xF2F2F5)).frame(height: 180)
                }
                Button {
                    store.toggleSelect(idx)
                } label: {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(selected ? Theme.accent : Color.white)
                        .background(Circle().fill(selected ? Color.white : Color.black.opacity(0.28)).frame(width: 15, height: 15))
                        .padding(7)
                }
                .buttonStyle(.plain)
            }
            .frame(height: 180)
            .frame(maxWidth: .infinity)
            .background(Color.white)
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(selected ? Theme.accent : Color(hex: 0xE5E5EA), lineWidth: selected ? 2 : 1))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            HStack(spacing: 2) {
                Text(LF("第 %@ 页", String(idx + 1)))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(Color(hex: 0x4A4A50))
                Spacer(minLength: 0)
                IconButton(systemName: "arrow.left", size: 11.5, tint: idx == 0 ? Color(hex: 0xC8C8CE) : Color(hex: 0x6B6B72), help: L("左移")) {
                    store.movePage(idx, by: -1)
                }
                IconButton(systemName: "arrow.right", size: 11.5, tint: idx == store.pageCount - 1 ? Color(hex: 0xC8C8CE) : Color(hex: 0x6B6B72), help: L("右移")) {
                    store.movePage(idx, by: 1)
                }
                IconButton(systemName: "rotate.right", size: 11.5, help: L("旋转 90°")) {
                    store.rotatePage(idx)
                }
                IconButton(systemName: "trash", size: 11.5, tint: store.pageCount > 1 ? Color(hex: 0xD9534F) : Color(hex: 0xC8C8CE), help: L("删除页")) {
                    store.deletePage(idx)
                }
                .disabled(store.pageCount <= 1)
            }
        }
    }

    private var mergeArea: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("合并 PDF").font(.system(size: 13, weight: .semibold))
                if !store.mergeItems.isEmpty {
                    Text(LF("%@ 个文件 · %@ 页", String(store.mergeItems.count), String(store.mergeTotalPages)))
                        .font(.system(size: 11))
                        .foregroundColor(Theme.faint)
                }
                Spacer()
                Button("添加 PDF…") { chooseMergeFiles() }
                    .buttonStyle(GhostButtonStyle(height: 28, fontSize: 11.5))
                Button("清空") { store.clearMergeItems() }
                    .buttonStyle(GhostButtonStyle(height: 28, fontSize: 11.5))
                    .disabled(store.mergeItems.isEmpty)
                Button("合并并导出") { store.mergePDFs() }
                    .buttonStyle(PrimaryButtonStyle(height: 28, horizontal: 10, fontSize: 11.5))
                    .disabled(store.mergeItems.count < 2)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            Rectangle().fill(Theme.hairline).frame(height: 1)
            ScrollView {
                VStack(spacing: 12) {
                    if store.mergeItems.isEmpty {
                        mergeDropCard
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(store.mergeItems.enumerated()), id: \.element.id) { idx, item in
                                mergeRow(item, index: idx)
                                if idx < store.mergeItems.count - 1 {
                                    Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, 54)
                                }
                            }
                        }
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xE5E5EA), lineWidth: 1))
                        HStack(spacing: 6) {
                            Image(systemName: "plus.circle").font(.system(size: 11)).foregroundColor(Theme.faint)
                            Text("继续拖入 PDF 或点击「添加 PDF…」追加到列表末尾")
                                .font(.system(size: 11)).foregroundColor(Theme.faint)
                            Spacer()
                        }.padding(.horizontal, 2)
                        if let out = store.lastOutput, store.lastOutputLabel == L("合并后的 PDF") {
                            resultCard(out, label: store.lastOutputLabel)
                        }
                    }
                }
                .padding(18)
            }
        }
    }

    private var mergeDropCard: some View {
        Button {
            chooseMergeFiles()
        } label: {
            VStack(spacing: 12) {
                Image(systemName: "doc.on.doc.fill")
                    .font(.system(size: 28))
                    .foregroundColor(.white)
                    .frame(width: 62, height: 62)
                    .background(
                        LinearGradient(colors: [Color(hex: 0x98A7FF), Color(hex: 0x4051D6)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )
                Text("添加要合并的 PDF").font(.system(size: 15, weight: .semibold)).foregroundColor(Theme.text)
                Text("可一次选择多个 PDF，或把多个 PDF 拖进窗口；合并顺序与列表一致，可随时上移 / 下移调整。")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.sub)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .frame(maxWidth: 420)
                Text("合并在本机完成，不会上传文件")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.faint)
                HStack(spacing: 8) {
                    Image(systemName: "plus")
                    Text("选择 PDF 文件…")
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.white)
                .padding(.horizontal, 14)
                .frame(height: 32)
                .background(Theme.accent, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, minHeight: 280)
            .padding(26)
            .background(Color(hex: 0xFAFAFF), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color(hex: 0xB9C1F0), style: StrokeStyle(lineWidth: 1.4, dash: [7, 5]))
            )
        }
        .buttonStyle(.plain)
    }

    private func mergeRow(_ item: PDFToolsStore.MergeItem, index: Int) -> some View {
        HStack(spacing: 12) {
            Text(String(index + 1))
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundColor(Color(hex: 0x4F5BD5))
                .frame(width: 22, height: 22)
                .background(Color(hex: 0xEEF0FF), in: Circle())
            Image(systemName: "doc.fill")
                .font(.system(size: 18))
                .foregroundColor(Color(hex: 0x6C7AE0))
                .frame(width: 30, height: 36)
                .background(Color(hex: 0xF3F4FF), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(LF("%@ 页 · %@", String(item.pageCount), formatBytes(item.fileSize)))
                    .font(.system(size: 11))
                    .foregroundColor(Theme.sub)
            }
            Spacer(minLength: 8)
            HStack(spacing: 3) {
                IconButton(systemName: "arrow.up", size: 11.5, tint: index == 0 ? Color(hex: 0xC8C8CE) : Color(hex: 0x6B6B72), help: L("上移")) {
                    store.moveMergeItem(item.id, by: -1)
                }
                .disabled(index == 0)
                IconButton(systemName: "arrow.down", size: 11.5, tint: index == store.mergeItems.count - 1 ? Color(hex: 0xC8C8CE) : Color(hex: 0x6B6B72), help: L("下移")) {
                    store.moveMergeItem(item.id, by: 1)
                }
                .disabled(index == store.mergeItems.count - 1)
                IconButton(systemName: "trash", size: 11.5, tint: Color(hex: 0xD9534F), help: L("移除")) {
                    store.removeMergeItem(item.id)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private var wordArea: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    Image(systemName: "doc.text.fill")
                        .font(.system(size: 19))
                        .foregroundColor(.white)
                        .frame(width: 42, height: 42)
                        .background(LinearGradient(colors: [Color(hex: 0x6C8CFF), Color(hex: 0x3B5BDB)], startPoint: .topLeading, endPoint: .bottomTrailing),
                                    in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("PDF 转 Word").font(.system(size: 15, weight: .semibold))
                        Text("按原版式转换为 Word：保留标题、段落位置、表格与图片，生成 .docx 文档。")
                            .font(.system(size: 12)).foregroundColor(Theme.sub)
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    infoLine("文件", store.fileURL?.lastPathComponent ?? "—")
                    infoLine("页数", LF("%@ 页", String(store.pageCount)))
                    infoLine("可提取文字", LF("%@ 字", String(store.sourceText.filter { !$0.isWhitespace }.count)))
                    infoLine("输出位置", PDFToolsStore.outputDirectory.path)
                }
                .padding(16)
                .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xE8E8EC), lineWidth: 1))

                HStack(spacing: 10) {
                    Image(systemName: store.layoutEngineReady ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .foregroundColor(store.layoutEngineReady ? Color(hex: 0x1B9E5A) : Color(hex: 0xC27C0A))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("保留版式引擎").font(.system(size: 12, weight: .medium))
                        Text(LocalizedStringKey(store.layoutEngineReady ? "pdf2docx 已就绪：保留原版式、表格、图片和位置" : "未安装保留版式组件，将使用文字模式（不保留排版）"))
                            .font(.system(size: 11)).foregroundColor(Theme.sub)
                    }
                    Spacer()
                    if !store.layoutEngineReady {
                        Button(store.isInstallingLayout ? "安装中…" : "安装保留版式组件") { store.installLayoutEngine() }
                            .buttonStyle(GhostButtonStyle(height: 28, fontSize: 11))
                            .disabled(store.isInstallingLayout)
                    }
                }
                .padding(12)
                .background((store.layoutEngineReady ? Color(hex: 0xF0FBF4) : Color(hex: 0xFFF8E8)), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke((store.layoutEngineReady ? Color(hex: 0xC9EBD5) : Color(hex: 0xF0DDB0)), lineWidth: 1))
                if !store.layoutInstallMessage.isEmpty {
                    Text(store.layoutInstallMessage).font(.system(size: 11)).foregroundColor(Theme.sub)
                }

                HStack(spacing: 10) {
                    Button(store.layoutEngineReady ? "转换为 Word（保持版式）" : "转换为 Word（文字模式）") { store.exportWord() }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(store.isWorking || (store.layoutEngineReady ? false : store.sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
                    if store.isWorking { ProgressView().controlSize(.small) }
                }
                if !store.layoutEngineReady && store.sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("这个 PDF 没有可提取的文字（可能是扫描件），需要先做 OCR。")
                        .font(.system(size: 11.5))
                        .foregroundColor(Color(hex: 0xC27C0A))
                }
                if let out = store.lastOutput, out.pathExtension.lowercased() == "docx" {
                    resultCard(out, label: store.lastOutputLabel)
                }
                Text(store.layoutEngineReady
                     ? "说明：保留版式转换使用本机 pdf2docx 引擎，尽量保留字号、位置、表格、图片和分页；极复杂排版（多栏文字环绕、特殊字体）可能有少量差异。输出保存在 ~/Downloads/手边PDF/。"
                     : "提示：当前为文字模式，复杂排版、表格和图片不会保留；点击上方「安装保留版式组件」后可按原版式转换。")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.faint)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(24)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var translateArea: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(store.fileURL?.lastPathComponent ?? "")
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
                Text(LF("%@ 页 · %@ 字", String(store.pageCount), String(store.sourceText.filter { !$0.isWhitespace }.count)))
                    .font(.system(size: 11))
                    .foregroundColor(Theme.faint)
                Spacer()
                if store.isWorking {
                    ProgressView(value: store.progress, total: 1).frame(width: 120)
                }
                Button("翻译并保持版式生成 PDF") { store.startTranslate() }
                    .buttonStyle(PrimaryButtonStyle(height: 28, horizontal: 11, fontSize: 11.5))
                    .disabled(store.isWorking || store.sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            Rectangle().fill(Theme.hairline).frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if !store.translatedText.isEmpty {
                        Text("译文预览").font(.system(size: 12.5, weight: .semibold))
                        Text(store.translatedText)
                            .font(.system(size: 12.5))
                            .foregroundColor(Color(hex: 0x2C2C2E))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xE8E8EC), lineWidth: 1))
                    } else {
                        Text("原文预览").font(.system(size: 12.5, weight: .semibold))
                        Text(store.sourceText.isEmpty ? L("没有可提取的文字") : store.sourceText)
                            .font(.system(size: 12))
                            .foregroundColor(Color(hex: 0x4A4A50))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xE8E8EC), lineWidth: 1))
                    }
                    if let out = store.lastOutput, store.lastOutputLabel == L("译文 PDF") {
                        resultCard(out, label: L("译文 PDF"))
                    }
                }
                .padding(20)
            }
        }
    }

    private func infoLine(_ k: String, _ v: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(LocalizedStringKey(k)).font(.system(size: 11.5)).foregroundColor(Color(hex: 0x8A8A90)).frame(width: 74, alignment: .leading)
            Text(v).font(.system(size: 12)).foregroundColor(Color(hex: 0x2C2C2E)).textSelection(.enabled).lineLimit(2)
            Spacer(minLength: 0)
        }
    }

    private func resultCard(_ url: URL, label: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill").foregroundColor(Color(hex: 0x1B9E5A))
            VStack(alignment: .leading, spacing: 2) {
                Text(LF("%@ 已生成", label)).font(.system(size: 12, weight: .medium))
                Text(url.path).font(.system(size: 10.5)).foregroundColor(Theme.faint).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            Button("在访达中显示") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                .buttonStyle(GhostButtonStyle(height: 26, fontSize: 11))
        }
        .padding(12)
        .background(Color(hex: 0xF0FBF4), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color(hex: 0xC9EBD5), lineWidth: 1))
    }

    // MARK: right rail

    private var rightRail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if store.tab == .merge {
                    Button("添加 PDF…") { chooseMergeFiles() }
                        .buttonStyle(PrimaryButtonStyle())
                        .frame(maxWidth: .infinity)
                    if !store.mergeItems.isEmpty {
                        Button("清空列表") { store.clearMergeItems() }
                            .buttonStyle(GhostButtonStyle())
                            .frame(maxWidth: .infinity)
                    }
                } else {
                    Button("打开 PDF…") { chooseOpen() }
                        .buttonStyle(PrimaryButtonStyle())
                        .frame(maxWidth: .infinity)
                    if store.fileURL != nil {
                        Button("关闭当前文件") { store.reset() }
                            .buttonStyle(GhostButtonStyle())
                            .frame(maxWidth: .infinity)
                    }
                }
                if let msg = store.errorMessage {
                    Text(msg)
                        .font(.system(size: 11.5))
                        .foregroundColor(Color(hex: 0xC0392B))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !store.statusText.isEmpty {
                    Text(store.statusText)
                        .font(.system(size: 11.5))
                        .foregroundColor(Color(hex: 0x55555A))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Rectangle().fill(Color(hex: 0xEBEBEF)).frame(height: 1)

                switch store.tab {
                case .edit:
                    railSection("页面编辑", [
                        "勾选多个页面后可「导出所选」，导出为新 PDF。",
                        "每页支持左移、右移、旋转 90°、删除；「添加 PDF…」可把其他 PDF 的页面追加到末尾。",
                        "所有操作只在本机处理，不会上传文件。"
                    ])
                    railSection("输出位置", ["~/Downloads/手边PDF/"])
                case .merge:
                    VStack(alignment: .leading, spacing: 8) {
                        Text("输出文件名").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                        HStack(spacing: 6) {
                            TextField("合并文档", text: $store.mergeOutputName)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12))
                                .padding(.horizontal, 9)
                                .frame(height: 30)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Color(hex: 0xE1E1E5), lineWidth: 1))
                            Text(".pdf").font(.system(size: 11.5)).foregroundColor(Theme.sub)
                        }
                    }
                    railSection("合并说明", [
                        "支持一次添加多个 PDF，按列表顺序从上到下合并。",
                        "可用上下箭头调整顺序，移除不需要的文件；合并前请确认已解锁、未加密。",
                        "页面尺寸、文字与图片保持原样，输出为新 PDF。",
                        "所有操作只在本机处理，不会上传文件。"
                    ])
                    railSection("输出位置", ["~/Downloads/手边PDF/"])
                case .word:
                    railSection("转换说明", [
                        "保留版式引擎（pdf2docx）会尽量保留原 PDF 的标题、字号、段落位置、表格和图片。",
                        "没有安装引擎时回退到文字模式：只提取文字，不保留复杂排版。",
                        "极复杂排版（多栏文字环绕、特殊字体）可能有少量差异。"
                    ])
                    railSection("输出位置", ["~/Downloads/手边PDF/"])
                case .translate:
                    VStack(alignment: .leading, spacing: 8) {
                        Text("目标语言").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                        Picker("", selection: $store.targetID) {
                            ForEach(MeetingTarget.all.filter { !$0.isNone }) { t in
                                Text(t.displayName).tag(t.id)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                        if store.isWorking {
                            ProgressView(value: store.progress, total: 1).frame(maxWidth: .infinity)
                            Text(LF("正在翻译 %@", "\(Int(store.progress * 100))%"))
                                .font(.system(size: 11)).foregroundColor(Theme.sub)
                        }
                    }
                    railSection("翻译说明", [
                        "保持原 PDF 的页面尺寸、位置、图片和线条不变，只在原文字位置覆盖译文。",
                        "翻译需要联网；PDF 本身不会上传，只发送提取出的文字。",
                        "译文会自动缩小字号以适配原行宽；结果保存到 ~/Downloads/手边PDF/。"
                    ])
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 24)
        }
        .frame(width: 278)
        .background(Color(hex: 0xFAFAFB))
    }

    private func railSection(_ title: String, _ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(LocalizedStringKey(title))
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Color(hex: 0x55555A))
            ForEach(lines, id: \.self) { line in
                HStack(alignment: .top, spacing: 6) {
                    Circle().fill(Color(hex: 0xB3B3BA)).frame(width: 3.5, height: 3.5).padding(.top, 5)
                    Text(LocalizedStringKey(line))
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: 0x7C7C84))
                        .lineSpacing(2.5)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: panels

    private func chooseOpen() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.pdf]
        p.allowsOtherFileTypes = false
        p.allowsMultipleSelection = false
        p.title = L("选择 PDF 文件")
        if p.runModal() == .OK, let u = p.url { store.open(u) }
    }

    private func chooseInsert() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.pdf]
        p.allowsOtherFileTypes = false
        p.allowsMultipleSelection = false
        p.title = L("选择要追加的 PDF")
        if p.runModal() == .OK, let u = p.url { store.insertPDF(u) }
    }

    private func chooseMergeFiles() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.pdf]
        p.allowsOtherFileTypes = false
        p.allowsMultipleSelection = true
        p.title = L("选择要合并的 PDF（可多选）")
        if p.runModal() == .OK { store.addMergeFiles(p.urls) }
    }
}
