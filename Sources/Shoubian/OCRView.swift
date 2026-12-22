import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct OCRView: View {
    @EnvironmentObject var app: AppState
    @ObservedObject var store: OCRStore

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
        HStack(spacing: 10) {
            Text("截图识字").font(.system(size: 19, weight: .semibold))
            Text("框选屏幕或拖入图片，提取中文 / 英文文字，可复制或发送到 MD 编辑器")
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
            Spacer()
            ChipView(icon: "lock.fill", text: "本机 OCR · 不联网")
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    private var leftArea: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    store.captureScreen()
                } label: {
                    Label("截屏识字", systemImage: "viewfinder")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(store.isWorking)
                Button("选择图片…") { chooseImage() }
                    .buttonStyle(GhostButtonStyle())
                Button("粘贴图片") { store.pasteImage() }
                    .buttonStyle(GhostButtonStyle())
                Spacer()
                if store.isWorking {
                    ProgressView().controlSize(.small)
                    Text("识别中…").font(.system(size: 11.5)).foregroundColor(Theme.sub)
                } else if !store.statusText.isEmpty {
                    Text(store.statusText).font(.system(size: 11.5)).foregroundColor(Theme.sub)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            Rectangle().fill(Theme.hairline).frame(height: 1)

            if let err = store.errorMessage {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundColor(Color(hex: 0xC0392B))
                    Text(err)
                        .font(.system(size: 11.5))
                        .foregroundColor(Color(hex: 0x8A2C22))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    if err.contains("屏幕录制") {
                        Button("打开设置") {
                            if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                                NSWorkspace.shared.open(u)
                            }
                        }
                        .buttonStyle(GhostButtonStyle(height: 26, fontSize: 11))
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color(hex: 0xFFF4F2), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Color(hex: 0xF3C8C2), lineWidth: 1))
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                Rectangle().fill(Theme.hairline).frame(height: 1)
            }

            if let img = store.preview {
                HStack(spacing: 12) {
                    Image(nsImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: 150, maxHeight: 84)
                        .background(Color(hex: 0xF2F2F5), in: RoundedRectangle(cornerRadius: 8))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(store.imageURL?.lastPathComponent ?? "")
                            .font(.system(size: 12, weight: .medium))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text("识别结果可在下方直接编辑")
                            .font(.system(size: 11)).foregroundColor(Theme.faint)
                    }
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                Rectangle().fill(Theme.hairline).frame(height: 1)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("识别文字").font(.system(size: 12.5, weight: .semibold))
                        Spacer()
                        Text(LF("%@ 字", String(store.text.count))).font(.system(size: 11)).foregroundColor(Theme.faint)
                    }
                    ZStack(alignment: .topLeading) {
                        if store.text.isEmpty {
                            Text("点击「截屏识字」框选屏幕区域，或选择 / 拖入一张包含文字的图片。")
                                .font(.system(size: 12))
                                .foregroundColor(Color(hex: 0xA0A0A8))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                        }
                        TextEditor(text: $store.text)
                            .font(.system(size: 13))
                            .scrollContentBackground(.hidden)
                            .background(Color.clear)
                            .opacity(store.text.isEmpty ? 0.02 : 1)
                            .padding(6)
                    }
                    .frame(maxWidth: .infinity, minHeight: 260, maxHeight: .infinity)
                    .background(Color(hex: 0xFAFAFB), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xE4E4E9), lineWidth: 1))
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 10)
            }

            HStack(spacing: 10) {
                Button("复制文字") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(store.text, forType: .string)
                    store.statusText = L("已复制到剪贴板")
                }
                .buttonStyle(GhostButtonStyle())
                .disabled(store.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("发送到 MD 编辑器") {
                    app.markdown.newDocument()
                    app.markdown.text = store.text
                    app.tool = .markdown
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(store.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Spacer()
                Button("清空") {
                    store.text = ""
                    store.errorMessage = nil
                    store.statusText = ""
                }
                .buttonStyle(GhostButtonStyle())
                .disabled(store.text.isEmpty)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(Color.white)
        }
    }

    private var rightRail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("使用说明").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                    note("点击「截屏识字」后，在屏幕上拖动框选区域；按 Esc 取消。")
                    note("也支持选择图片、直接拖入图片，或把截图复制到剪贴板后点「粘贴图片」。")
                    note("识别语言：简体中文、繁體中文、English；文字全部在本机用 Vision 识别，不联网。")
                    note("识别结果可直接编辑，支持复制或一键发送到 MD 编辑器。")
                }
                Rectangle().fill(Color(hex: 0xEBEBEF)).frame(height: 1)
                VStack(alignment: .leading, spacing: 8) {
                    Text("输出").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                    note("识别文字不会保存到磁盘；发送到 MD 编辑器后可自行导出 PDF / Word。")
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 24)
        }
        .frame(width: 278)
        .background(Color(hex: 0xFAFAFB))
    }

    private func note(_ s: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Circle().fill(Color(hex: 0xB3B3BA)).frame(width: 3.5, height: 3.5).padding(.top, 5)
            Text(LocalizedStringKey(s))
                .font(.system(size: 11))
                .foregroundColor(Color(hex: 0x7C7C84))
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func chooseImage() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.image]
        p.allowsOtherFileTypes = true
        p.allowsMultipleSelection = false
        p.title = L("选择图片")
        if p.runModal() == .OK, let u = p.url { store.load(u) }
    }
}
