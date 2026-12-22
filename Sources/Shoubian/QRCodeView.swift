import SwiftUI
import AppKit

struct QRCodeView: View {
    @ObservedObject var store: QRCodeStore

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
        .onAppear { if store.image == nil { store.generate() } }
        .onChange(of: store.text) { _ in store.generate() }
        .onChange(of: store.correction) { _ in store.generate() }
        .onChange(of: store.pixelSize) { _ in store.generate() }
    }

    private var topbar: some View {
        HStack(spacing: 12) {
            Text("二维码工具").font(.system(size: 19, weight: .semibold))
            Picker("", selection: $store.mode) {
                ForEach(QRCodeStore.Mode.allCases) { m in
                    Text(LocalizedStringKey(m.title)).tag(m)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 240)
            Spacer()
            ChipView(icon: "lock.fill", text: "本机生成 / 识别 · 不联网")
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    @ViewBuilder
    private var leftArea: some View {
        if store.mode == .generate {
            generateArea
        } else {
            scanArea
        }
    }

    private var generateArea: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("内容").font(.system(size: 12.5, weight: .semibold))
                        Text("输入文字、链接、Wi-Fi 配置等任意文本，二维码会实时更新。")
                            .font(.system(size: 11.5)).foregroundColor(Theme.faint)
                        TextEditor(text: $store.text)
                            .font(.system(size: 13))
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .frame(minHeight: 190)
                            .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color(hex: 0xE4E4E9), lineWidth: 1))
                        Text(LF("%@ 字", String(store.text.count))).font(.system(size: 10.5)).foregroundColor(Theme.faint)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(spacing: 12) {
                        Text("预览").font(.system(size: 12.5, weight: .semibold)).frame(maxWidth: .infinity, alignment: .leading)
                        ZStack {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color.white)
                                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color(hex: 0xE5E5EA), lineWidth: 1))
                            if let img = store.image {
                                Image(nsImage: img)
                                    .interpolation(.none)
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .padding(18)
                            } else {
                                Text("输入内容后生成二维码")
                                    .font(.system(size: 12)).foregroundColor(Theme.faint)
                            }
                        }
                        .frame(width: 290, height: 290)
                        HStack(spacing: 8) {
                            Button("保存 PNG") { store.savePNG() }
                                .buttonStyle(PrimaryButtonStyle(height: 30, horizontal: 11, fontSize: 11.5))
                                .disabled(store.image == nil)
                            Button("复制二维码") { store.copyImage() }
                                .buttonStyle(GhostButtonStyle(height: 30, fontSize: 11.5))
                                .disabled(store.image == nil)
                        }
                        if !store.generateStatus.isEmpty {
                            Text(store.generateStatus).font(.system(size: 11)).foregroundColor(Theme.sub)
                        }
                        if let e = store.errorMessage {
                            Text(e).font(.system(size: 11)).foregroundColor(Color(hex: 0xC0392B))
                        }
                    }
                    .frame(width: 310)
                }
                .padding(20)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color(hex: 0xE8E8EC), lineWidth: 1))
                .shadow(color: Color.black.opacity(0.03), radius: 8, x: 0, y: 3)
            }
            .padding(24)
        }
    }

    private var scanArea: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    store.captureScreen()
                } label: {
                    Label("截屏识别", systemImage: "viewfinder")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(store.isScanning)
                Button("选择图片…") { chooseImage() }
                    .buttonStyle(GhostButtonStyle())
                Button("粘贴图片") { store.pasteImage() }
                    .buttonStyle(GhostButtonStyle())
                Spacer()
                if store.isScanning {
                    ProgressView().controlSize(.small)
                }
                if !store.scanStatus.isEmpty {
                    Text(store.scanStatus).font(.system(size: 11.5)).foregroundColor(Theme.sub)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            Rectangle().fill(Theme.hairline).frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let img = store.preview {
                        HStack(spacing: 14) {
                            Image(nsImage: img)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(maxWidth: 120, maxHeight: 120)
                                .background(Color(hex: 0xF2F2F5), in: RoundedRectangle(cornerRadius: 10))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            VStack(alignment: .leading, spacing: 4) {
                                Text("已载入图片").font(.system(size: 12.5, weight: .medium))
                                Text(store.previewURL?.lastPathComponent ?? "").font(.system(size: 11)).foregroundColor(Theme.faint).lineLimit(1).truncationMode(.middle)
                            }
                            Spacer()
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("识别结果").font(.system(size: 12.5, weight: .semibold))
                        ZStack(alignment: .topLeading) {
                            if store.scannedText.isEmpty {
                                Text("点击「截屏识别」框选二维码，或选择 / 拖入包含二维码的图片。")
                                    .font(.system(size: 12)).foregroundColor(Color(hex: 0xA0A0A8))
                                    .padding(14)
                            }
                            TextEditor(text: $store.scannedText)
                                .font(.system(size: 13))
                                .scrollContentBackground(.hidden)
                                .background(Color.clear)
                                .opacity(store.scannedText.isEmpty ? 0.02 : 1)
                                .padding(6)
                        }
                        .frame(minHeight: 150)
                        .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xE4E4E9), lineWidth: 1))
                        HStack(spacing: 10) {
                            Button("复制结果") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(store.scannedText, forType: .string)
                                store.scanStatus = L("已复制到剪贴板")
                            }
                            .buttonStyle(GhostButtonStyle())
                            .disabled(store.scannedText.isEmpty)
                            if let link = store.scannedLink {
                                Button("打开链接") { NSWorkspace.shared.open(link) }
                                    .buttonStyle(PrimaryButtonStyle())
                            }
                            Spacer()
                        }
                    }
                    if let e = store.scanError {
                        Text(e).font(.system(size: 11.5)).foregroundColor(Color(hex: 0xC0392B))
                    }
                }
                .padding(20)
            }
        }
    }

    private var rightRail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if store.mode == .generate {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("生成设置").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                        Text("纠错级别").font(.system(size: 11)).foregroundColor(Color(hex: 0x8A8A90))
                        Picker("", selection: $store.correction) {
                            Text("L · 7%").tag("L")
                            Text("M · 15%").tag("M")
                            Text("Q · 25%").tag("Q")
                            Text("H · 30%").tag("H")
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        Text("尺寸").font(.system(size: 11)).foregroundColor(Color(hex: 0x8A8A90))
                        Picker("", selection: $store.pixelSize) {
                            Text("256 px").tag(256)
                            Text("512 px").tag(512)
                            Text("1024 px").tag(1024)
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                    }
                    Rectangle().fill(Color(hex: 0xEBEBEF)).frame(height: 1)
                    noteSection("说明", [
                        "输入文字或链接后自动生成二维码；支持中文和任意 UTF-8 文本。",
                        "纠错级别越高，二维码越密但被遮挡后越容易识别。",
                        "「保存 PNG」保存到 ~/Downloads/手边二维码/；「复制二维码」可直接粘贴到聊天或文档。"
                    ])
                } else {
                    noteSection("使用说明", [
                        "点击「截屏识别」后在屏幕上框选二维码区域；按 Esc 取消。",
                        "也可选择图片、拖入图片或粘贴剪贴板中的截图。",
                        "识别在本机使用 Vision 完成，不联网；结果可直接复制，链接可一键打开。"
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

    private func noteSection(_ title: String, _ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(LocalizedStringKey(title)).font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
            ForEach(lines, id: \.self) { s in
                HStack(alignment: .top, spacing: 6) {
                    Circle().fill(Color(hex: 0xB3B3BA)).frame(width: 3.5, height: 3.5).padding(.top, 5)
                    Text(LocalizedStringKey(s))
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: 0x7C7C84))
                        .lineSpacing(2.5)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func chooseImage() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.image]
        p.allowsOtherFileTypes = true
        p.allowsMultipleSelection = false
        p.title = L("选择包含二维码的图片")
        if p.runModal() == .OK, let u = p.url { store.scan(u) }
    }
}
