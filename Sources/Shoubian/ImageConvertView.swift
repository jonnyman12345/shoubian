import SwiftUI
import AppKit

struct ImageConvertView: View {
    @ObservedObject var store: ImageConvertStore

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
            Text("图片压缩转换").font(.system(size: 19, weight: .semibold))
            Text("HEIC / PNG / WebP / JPG 批量互转，可调整尺寸与质量")
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
            Spacer()
            ChipView(icon: "lock.fill", text: "全部本机处理")
        }
        .padding(.horizontal, 26)
        .frame(height: 58)
    }

    private var leftArea: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button("添加图片…") { store.chooseImages() }
                    .buttonStyle(PrimaryButtonStyle(height: 28, horizontal: 11, fontSize: 11.5))
                Button("清空") { store.clear() }
                    .buttonStyle(GhostButtonStyle(height: 28, horizontal: 10, fontSize: 11.5))
                    .disabled(store.items.isEmpty || store.isConverting)
                Spacer()
                if !store.statusText.isEmpty {
                    Text(store.statusText).font(.system(size: 11.5)).foregroundColor(Theme.sub)
                }
                Text(LF("%@ 张", String(store.items.count)))
                    .font(.system(size: 11)).foregroundColor(Theme.faint)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            Rectangle().fill(Theme.hairline).frame(height: 1)

            if store.items.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "photo.stack")
                        .font(.system(size: 32))
                        .foregroundColor(Color(hex: 0x159957))
                        .frame(width: 68, height: 68)
                        .background(Color(hex: 0xE9F7EF), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    Text("把图片拖到这里，或点击「添加图片…」")
                        .font(.system(size: 14, weight: .medium))
                    Text("支持 HEIC、PNG、WebP、JPG、TIFF、GIF；可一次批量转换")
                        .font(.system(size: 11.5)).foregroundColor(Theme.faint)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(store.items) { item in
                            itemRow(item)
                        }
                    }
                    .padding(16)
                }
                if store.isConverting {
                    VStack(spacing: 6) {
                        ProgressView(value: store.progress, total: 1).progressViewStyle(.linear)
                        Text(store.statusText).font(.system(size: 11)).foregroundColor(Theme.sub)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(Color(hex: 0xFAFAFB))
                }
                if !store.outputs.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill").foregroundColor(Color(hex: 0x1B9E5A))
                        Text(LF("已生成 %@ 张图片", String(store.outputs.count))).font(.system(size: 12))
                        Spacer()
                        Button("在访达中显示") { store.revealOutputs() }
                            .buttonStyle(GhostButtonStyle(height: 26, fontSize: 11))
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(Color(hex: 0xF0FBF4))
                }
            }
        }
    }

    private func itemRow(_ item: ImageConvertItem) -> some View {
        HStack(spacing: 12) {
            if let img = NSImage(contentsOf: item.url) {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 42, height: 42)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: 7).fill(Color(hex: 0xF0F0F3)).frame(width: 42, height: 42)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.system(size: 12.5, weight: .medium)).lineLimit(1).truncationMode(.middle)
                Text("\(item.width) × \(item.height) · \(formatBytes(item.bytes))")
                    .font(.system(size: 11)).foregroundColor(Color(hex: 0x8A8A90))
            }
            Spacer()
            IconButton(systemName: "xmark.circle.fill", size: 15, tint: Color(hex: 0xB8B8BF), help: L("移除")) {
                store.remove(item)
            }
            .disabled(store.isConverting)
        }
        .padding(.horizontal, 12)
        .frame(height: 58)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color(hex: 0xEBEBEF), lineWidth: 1))
    }

    private var rightRail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("输出格式").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                    Picker("", selection: $store.format) {
                        ForEach(ImageOutputFormat.allCases) { f in
                            Text(f.title).tag(f)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }

                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("质量").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                        Spacer()
                        Text("\(Int(store.quality * 100))%").font(.system(size: 11)).foregroundColor(Theme.sub).monospacedDigit()
                    }
                    Slider(value: $store.quality, in: 0.4...1.0)
                        .disabled(store.format == .png)
                    if store.format == .png {
                        Text("PNG 为无损格式，忽略质量设置").font(.system(size: 10.5)).foregroundColor(Theme.faint)
                    } else {
                        Text("JPG / HEIC / WebP 使用有损压缩，数值越低文件越小").font(.system(size: 10.5)).foregroundColor(Theme.faint)
                    }
                }

                VStack(alignment: .leading, spacing: 7) {
                    Text("调整尺寸").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                    HStack(spacing: 6) {
                        ForEach([0, 1920, 1280, 1024], id: \.self) { v in
                            Button(v == 0 ? "原始" : "\(v)") {
                                store.maxEdge = v
                            }
                            .buttonStyle(GhostButtonStyle(height: 26, horizontal: 8, fontSize: 11))
                            .background(store.maxEdge == v ? Color(hex: 0xE3F6EC) : Color.clear, in: RoundedRectangle(cornerRadius: 7))
                        }
                    }
                    HStack(spacing: 6) {
                        TextField("0 = 不调整", value: $store.maxEdge, format: .number)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 92)
                        Text("最长边（像素）").font(.system(size: 11)).foregroundColor(Theme.sub)
                    }
                    Text("0 表示保持原尺寸；只缩小不放大，按比例缩放并应用图片方向。")
                        .font(.system(size: 10.5)).foregroundColor(Theme.faint)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 7) {
                    Text("输出文件夹").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                    Text(store.outputDir.path)
                        .font(.system(size: 10.5))
                        .foregroundColor(Color(hex: 0x7C7C84))
                        .lineLimit(2)
                        .truncationMode(.middle)
                    Button("选择输出文件夹…") { store.chooseOutputDir() }
                        .buttonStyle(GhostButtonStyle(height: 28, fontSize: 11.5))
                        .disabled(store.isConverting)
                }

                Button(store.items.isEmpty ? "开始转换" : LF("开始转换（%@ 张）", String(store.items.count))) {
                    store.start()
                }
                .buttonStyle(PrimaryButtonStyle())
                .frame(maxWidth: .infinity)
                .disabled(store.items.isEmpty || store.isConverting)

                if store.isConverting {
                    ProgressView(value: store.progress, total: 1).frame(maxWidth: .infinity)
                    Text(LF("正在转换 %@", "\(Int(store.progress * 100))%"))
                        .font(.system(size: 11)).foregroundColor(Theme.sub)
                }

                if let err = store.errorMessage {
                    Text(err)
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: 0xC0392B))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Rectangle().fill(Color(hex: 0xEBEBEF)).frame(height: 1)
                Text("说明")
                    .font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x55555A))
                Text("WebP 输出优先使用本机 cwebp，其次使用带 libwebp 的 ffmpeg；JPG / PNG / HEIC 使用 macOS 系统图像编码，全部在本机完成。")
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: 0x7C7C84))
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 24)
        }
        .frame(width: 278)
        .background(Color(hex: 0xFAFAFB))
    }
}
