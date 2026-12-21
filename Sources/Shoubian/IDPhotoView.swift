import SwiftUI
import AppKit

struct IDPhotoView: View {
    @EnvironmentObject var app: AppState
    @ObservedObject var store: IDPhotoStore
    @State private var dragOver = false
    @State private var showSuccess = false
    @State private var successURL: URL?
    @State private var showSheet = false

    private let railWidth: CGFloat = 278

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
            let ps = store.spec.pixelSize
            app.addRecent(path: url.path, name: url.lastPathComponent, tool: "idphoto",
                          detail: "\(L(store.spec.shortName)) · \(Int(ps.width))×\(Int(ps.height))")
            if store.revealAfter {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
        }
        .sheet(isPresented: $showSheet) {
            IDPhotoSheetView(store: store)
                .environmentObject(app)
        }
        .onReceive(NotificationCenter.default.publisher(for: .shoubianIDPhotoSheet)) { note in
            if let specID = note.object as? String, let s = IDPhotoSpec.all.first(where: { $0.id == specID }) {
                store.spec = s
            }
            showSheet = true
        }
        .alert("已保存证件照", isPresented: $showSuccess) {
            Button("在访达中显示") {
                if let u = successURL { NSWorkspace.shared.activateFileViewerSelecting([u]) }
            }
            Button("好", role: .cancel) { }
        } message: {
            Text(successURL?.lastPathComponent ?? "")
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

    // MARK: top bar

    private var topbar: some View {
        HStack(spacing: 10) {
            Text("证件照").font(.system(size: 19, weight: .semibold))
            if store.sourceImage != nil {
                let ps = store.spec.pixelSize
                Text("\(L(store.spec.shortName)) · \(Int(ps.width)) × \(Int(ps.height)) px · 300 DPI")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.sub)
                    .monospacedDigit()
            }
            Spacer()
            Button {
                showSheet = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "square.grid.2x2").font(.system(size: 11.5))
                    Text("排版打印…")
                }
            }
            .buttonStyle(GhostButtonStyle())
            .disabled(store.sourceImage == nil)
            .help("在 6 寸相纸上排 8 张一寸 / 4 张二寸，带裁切线，可导出 JPG / PDF 或直接打印")
            Button("打开照片…") { app.chooseIDPhoto() }
                .buttonStyle(GhostButtonStyle())
            ChipView(icon: "lock.fill", text: "本地处理 · 照片不上传")
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    // MARK: left canvas

    private var leftArea: some View {
        ZStack {
            Theme.canvas
            if store.sourceImage == nil {
                emptyState
            } else {
                previewArea
            }
            if store.isProcessing {
                VStack(spacing: 10) {
                    ProgressView().controlSize(.regular)
                    Text("正在分析照片…")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Theme.sub)
                }
                .padding(.horizontal, 26)
                .padding(.vertical, 18)
                .background(Color.white.opacity(0.96), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Button {
                app.chooseIDPhoto()
            } label: {
                VStack(spacing: 12) {
                    Image(systemName: "person.crop.rectangle")
                        .font(.system(size: 34, weight: .light))
                        .foregroundColor(Color(hex: 0x7C5CFF))
                    Text("把正面照片拖到这里，或 ")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundColor(Color(hex: 0x3C3C40))
                    + Text("点击选择照片")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(Color(hex: 0x6B4CE6))
                    Text("自动抠图换底 · 人脸识别自动构图 · 一寸 / 二寸等标准规格")
                        .font(.system(size: 11.5))
                        .foregroundColor(Color(hex: 0x8C8C92))
                        .padding(.top, 2)
                    Text("支持 JPG / PNG / HEIC / TIFF")
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: 0xA0A0A6))
                }
                .frame(width: 460, height: 260)
                .background(
                    LinearGradient(colors: [Color(hex: 0xFAF8FF), Color(hex: 0xF5F2FF)],
                                   startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(dragOver ? Color(hex: 0x7C5CFF) : Color(hex: 0xD5C9F5),
                                      style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onDrop(of: [.fileURL], isTargeted: $dragOver) { providers in
                app.handleDropProviders(providers)
            }
            Text("建议使用光线均匀、正面免冠、背景简洁的照片")
                .font(.system(size: 11))
                .foregroundColor(Color(hex: 0x9A9AA0))
        }
        .padding(24)
    }

    private var previewArea: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 6)
            if let cg = store.renderPhoto() {
                let ps = store.spec.pixelSize
                let ratio = ps.width / max(ps.height, 1)
                let maxH: CGFloat = 450
                let h = min(maxH, max(220, 420))
                let w = h * ratio
                ZStack {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.white)
                        .frame(width: w, height: h)
                        .shadow(color: .black.opacity(0.16), radius: 16, x: 0, y: 8)
                    Image(nsImage: NSImage(cgImage: cg, size: .zero))
                        .resizable()
                        .interpolation(.high)
                        .frame(width: w, height: h)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(Color.black.opacity(0.10), lineWidth: 1)
                        .frame(width: w, height: h)
                }
                .overlay(alignment: .bottom) {
                    Text("\(L(store.spec.shortName))　\(store.spec.name.components(separatedBy: "　").last ?? "")")
                        .font(.system(size: 10.5))
                        .foregroundColor(Color(hex: 0x77777E))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.white.opacity(0.92), in: Capsule())
                        .offset(y: 20)
                }
            }
            Spacer(minLength: 14)
            HStack(spacing: 8) {
                Image(systemName: store.faceBox != nil ? "checkmark.circle.fill" : "info.circle.fill")
                    .font(.system(size: 11.5))
                    .foregroundColor(store.faceBox != nil ? Color(hex: 0x1E9E62) : Color(hex: 0xC58B1A))
                Text(LocalizedStringKey(store.infoText))
                    .font(.system(size: 11.5))
                    .foregroundColor(Color(hex: 0x6E6E73))
                if store.removeBackground && store.cutoutFailed {
                    Text("· 未识别到可抠图主体，保留原背景")
                        .font(.system(size: 11.5))
                        .foregroundColor(Color(hex: 0xC58B1A))
                }
                Spacer()
                Button("自动对准") { store.resetFraming() }
                    .buttonStyle(GhostButtonStyle(height: 28, horizontal: 10, fontSize: 11.5))
                Button("更换照片…") { app.chooseIDPhoto() }
                    .buttonStyle(GhostButtonStyle(height: 28, horizontal: 10, fontSize: 11.5))
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: right rail

    private var rightRail: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("规格设置")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(Color(hex: 0x86868B))
                .padding(.bottom, 12)

            field("照片规格") {
                Picker("", selection: $store.spec) {
                    ForEach(IDPhotoSpec.regions, id: \.self) { region in
                        Section(header: Text(LocalizedStringKey(region))) {
                            ForEach(IDPhotoSpec.all.filter { $0.region == region }) { s in
                                Text(s.name).tag(s)
                            }
                        }
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 242, alignment: .leading)
                let ps = store.spec.pixelSize
                Text(L(store.spec.note) + "\n" + "\(Int(ps.width)) × \(Int(ps.height)) px · 300 DPI")
                    .font(.system(size: 10))
                    .foregroundColor(Color(hex: 0x8C8C92))
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(1)
                    .padding(.top, 3)
            }

            field("背景颜色") {
                HStack(spacing: 6) {
                    ForEach(IDBackground.allCases) { bg in
                        bgButton(bg)
                    }
                }
                .frame(width: 242)
            }

            Rectangle().fill(Color(hex: 0xEAEAEE)).frame(height: 1).padding(.bottom, 12)

            field("人物位置") {
                VStack(spacing: 9) {
                    sliderRow("缩放", value: $store.zoom, range: 0.7...1.6,
                              display: "\(Int((store.zoom * 100).rounded()))%")
                    sliderRow("左右", value: $store.offsetX, range: -0.5...0.5,
                              display: signedPercent(store.offsetX))
                    sliderRow("上下", value: $store.offsetY, range: -0.5...0.5,
                              display: signedPercent(store.offsetY))
                }
                .frame(width: 242)
            }

            Toggle(isOn: Binding(
                get: { store.removeBackground },
                set: { newValue in
                    store.removeBackground = newValue
                    if newValue { store.prepareCutoutIfNeeded() }
                }
            )) {
                Text("自动去除原背景（AI 抠图）")
                    .font(.system(size: 11.5))
                    .foregroundColor(Color(hex: 0x4A4A50))
            }
            .toggleStyle(.checkbox)
            .padding(.bottom, 10)

            Rectangle().fill(Color(hex: 0xEAEAEE)).frame(height: 1).padding(.bottom, 12)

            field("输出格式") {
                Picker("", selection: $store.format) {
                    ForEach(IDOutputFormat.allCases) { f in
                        Text(LocalizedStringKey(f.rawValue)).tag(f)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 242)
            }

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

            Toggle("保存后在访达中显示", isOn: $store.revealAfter)
                .toggleStyle(.checkbox)
                .font(.system(size: 11.5))
                .foregroundColor(Color(hex: 0x4A4A50))
                .padding(.top, 2)

            Spacer(minLength: 8)

            let ps = store.spec.pixelSize
            Button {
                store.export()
            } label: {
                Text(LF("保存证件照（%@ × %@）", String(Int(ps.width)), String(Int(ps.height))))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryButtonStyle(height: 38, horizontal: 12, fontSize: 13))
            .disabled(store.sourceImage == nil || store.isProcessing)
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
        .frame(width: railWidth)
        .background(Color(hex: 0xFAFAFB))
    }

    private func bgButton(_ bg: IDBackground) -> some View {
        let selected = store.background == bg
        return Button {
            store.background = bg
        } label: {
            VStack(spacing: 4) {
                Circle()
                    .fill(Color(nsColor: bg.nsColor))
                    .frame(width: 22, height: 22)
                    .overlay(Circle().stroke(Color(hex: 0xD5D5DA), lineWidth: 0.5))
                    .overlay(Circle().stroke(selected ? Color(hex: 0x7C5CFF) : Color.clear, lineWidth: 2).padding(-3))
                Text(LocalizedStringKey(bg.rawValue))
                    .font(.system(size: 10.5, weight: selected ? .semibold : .regular))
                    .foregroundColor(selected ? Color(hex: 0x6B4CE6) : Theme.sub)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(selected ? Color(hex: 0xF1ECFF) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func signedPercent(_ v: CGFloat) -> String {
        let n = Int((v * 100).rounded())
        if n > 0 { return "+\(n)%" }
        return "\(n)%"
    }

    private func sliderRow(_ label: String, value: Binding<CGFloat>, range: ClosedRange<CGFloat>, display: String) -> some View {
        HStack(spacing: 8) {
            Text(LocalizedStringKey(label))
                .font(.system(size: 10.5))
                .foregroundColor(Color(hex: 0x86868B))
                .frame(width: 26, alignment: .leading)
            Slider(value: value, in: range)
                .tint(Color(hex: 0x7C5CFF))
                .controlSize(.small)
            Text(display)
                .font(.system(size: 10.5))
                .foregroundColor(Color(hex: 0x6E6E73))
                .monospacedDigit()
                .frame(width: 36, alignment: .trailing)
        }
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
